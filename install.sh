#!/usr/bin/env bash
# Установщик Amnezia Browser VPN для Linux.
#
# Один запуск делает всё: проверяет систему, при необходимости сам скачивает
# официальный Go, собирает Native Messaging host, регистрирует его в браузерах
# на Chromium и подсказывает, как подключить расширение.
#
#   ./install.sh                       обычная установка
#   ./install.sh --load-extension      сразу открыть браузер с расширением
#   ./install.sh --check-config a.conf проверить профиль после установки
#   ./install.sh --uninstall           удаление
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/native/common.sh"
APP_DIR="$APP_DATA_DIR"
LOG_FILE="$APP_DIR/install.log"
MIN_GO_MINOR=25

OFFLINE=0
NO_EXTENSION=0
LOAD_EXTENSION=0
GO_PATH=""
GOPROXY_OVERRIDE=""
FRESH_GO=0
CHECK_CONFIG=""

usage() {
  cat <<'USAGE'
Установщик Amnezia Browser VPN для Linux

Использование: ./install.sh [параметры]

  --load-extension     открыть браузер с уже подключённым расширением (--load-extension)
  --no-extension       установить только Native Messaging host
  --check-config ФАЙЛ  разобрать профиль .conf после установки (host check)
  --go ПУТЬ            использовать указанный go (по умолчанию ищется сам и скачивается)
  --goproxy АДРЕС      свой GOPROXY, например https://goproxy.io,direct
  --fresh-go           скачать Go заново, даже если подходящая версия уже есть
  --offline            не обращаться к интернету (нужны заранее скачанные Go и модули)
  --uninstall          удалить установку
  -h, --help           эта справка
USAGE
}

# --- вывод -------------------------------------------------------------------
if [[ -t 1 ]]; then
  C_RESET="$(printf '\033[0m')"; C_BOLD="$(printf '\033[1m')"
  C_DIM="$(printf '\033[2m')"; C_GREEN="$(printf '\033[32m')"
  C_YELLOW="$(printf '\033[33m')"; C_RED="$(printf '\033[31m')"
  C_CYAN="$(printf '\033[36m')"
else
  C_RESET=''; C_BOLD=''; C_DIM=''; C_GREEN=''; C_YELLOW=''; C_RED=''; C_CYAN=''
fi

log() {
  local level="$1" message="$2"
  mkdir -p "$APP_DIR" 2>/dev/null || true
  echo "$(date '+%Y-%m-%d %H:%M:%S') [$level] $message" >>"$LOG_FILE" 2>/dev/null || true
}
step()  { echo; echo "${C_CYAN}[$1]${C_RESET} $2"; log "INFO" "--- $1: $2"; }
info()  { echo "      $*"; log "INFO" "$*"; }
ok()    { echo "  ${C_GREEN}OK${C_RESET}  $*"; log "OK" "$*"; }
warn()  { echo "  ${C_YELLOW}!!${C_RESET}  $*"; log "WARN" "$*"; }
die() {
  echo >&2
  echo "  ${C_RED}Ошибка:${C_RESET} $*" >&2
  echo >&2
  log "ERROR" "$*"
  exit 1
}

# --- параметры ----------------------------------------------------------------
while (( $# > 0 )); do
  case "$1" in
    --load-extension) LOAD_EXTENSION=1 ;;
    --no-extension) NO_EXTENSION=1 ;;
    --check-config) shift; [[ $# -gt 0 ]] || die "--check-config требует путь к .conf"; CHECK_CONFIG="$1" ;;
    --go) shift; [[ $# -gt 0 ]] || die "--go требует путь"; GO_PATH="$1" ;;
    --goproxy) shift; [[ $# -gt 0 ]] || die "--goproxy требует значение"; GOPROXY_OVERRIDE="$1" ;;
    --fresh-go) FRESH_GO=1 ;;
    --offline) OFFLINE=1 ;;
    --uninstall) exec bash "$SCRIPT_DIR/uninstall.sh" ;;
    -h|--help) usage; exit 0 ;;
    *) usage; die "Неизвестный параметр: $1" ;;
  esac
  shift
done

fetch() {
  local url="$1"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --retry 2 --max-time 120 "$url"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- --timeout=120 "$url"
  else
    return 1
  fi
}

download() {
  local url="$1" out="$2"
  if command -v curl >/dev/null 2>&1; then
    curl -fL --retry 3 --max-time 900 -o "$out" "$url"
  elif command -v wget >/dev/null 2>&1; then
    wget -q --tries=3 --timeout=60 -O "$out" "$url"
  else
    die "Нужен curl или wget."
  fi
}

detect_arch() {
  case "$(uname -m)" in
    x86_64|amd64) echo "amd64" ;;
    aarch64|arm64) echo "arm64" ;;
    armv7l|armv7*) echo "armv6l" ;;
    i386|i686) echo "386" ;;
    *) echo "" ;;
  esac
}

go_parts() {
  local raw
  raw="$("$1" version 2>/dev/null | awk '{print $2}')" || return 1
  [[ "$raw" =~ go([0-9]+)\.([0-9]+) ]] || return 1
  echo "${BASH_REMATCH[1]} ${BASH_REMATCH[2]}"
}

go_is_new_enough() {
  local go_bin="$1" parts major minor
  parts="$(go_parts "$go_bin")" || return 1
  major="$(echo "$parts" | cut -d' ' -f1)"
  minor="$(echo "$parts" | cut -d' ' -f2)"
  [[ -n "$major" && -n "$minor" ]] || return 1
  (( major > 1 || (major == 1 && minor >= MIN_GO_MINOR) ))
}

# ID расширения = SHA-256 от base64-ключа, первые 16 байт, 0..f -> a..p.
extension_id_from_manifest() {
  local manifest="$1" key hex
  [[ -f "$manifest" ]] || return 1
  key="$(tr -d '\r\n\t ' <"$manifest" \
    | grep -o '"key"[[:space:]]*:[[:space:]]*"[^"]*"' \
    | head -n1 \
    | sed -e 's/.*:[[:space:]]*"//' -e 's/"$//')"
  [[ -n "$key" ]] || return 1
  if command -v sha256sum >/dev/null 2>&1; then
    hex="$(printf '%s' "$key" | base64 -d 2>/dev/null | sha256sum | awk '{print $1}')"
  elif command -v shasum >/dev/null 2>&1; then
    hex="$(printf '%s' "$key" | base64 -d 2>/dev/null | shasum -a 256 | awk '{print $1}')"
  else
    return 1
  fi
  [[ "$hex" =~ ^[0-9a-f]{32,} ]] || return 1
  printf '%s' "${hex:0:32}" | tr '0-9a-f' 'a-p'
}

copy_to_clipboard() {
  local text="$1"
  if command -v wl-copy >/dev/null 2>&1; then
    printf '%s' "$text" | wl-copy 2>/dev/null && return 0
  fi
  if command -v xclip >/dev/null 2>&1; then
    printf '%s' "$text" | xclip -selection clipboard 2>/dev/null && return 0
  fi
  if command -v xsel >/dev/null 2>&1; then
    printf '%s' "$text" | xsel --clipboard --input 2>/dev/null && return 0
  fi
  return 1
}

browser_url() {
  case "$(basename "$1")" in
    microsoft-edge*) echo "edge://extensions" ;;
    brave-browser*) echo "brave://extensions" ;;
    vivaldi*) echo "vivaldi://extensions" ;;
    *) echo "chrome://extensions" ;;
  esac
}

# --- 1. Проверки ---------------------------------------------------------------
[[ "$(uname -s)" == "Linux" ]] || die "Этот установщик предназначен для Linux."
(( BASH_VERSINFO[0] >= 4 )) || die "Нужен bash 4 или новее."

DOWNLOAD_ARCH="$(detect_arch)"
[[ -n "$DOWNLOAD_ARCH" ]] || die "Неподдерживаемая архитектура: $(uname -m). Нужны x86_64, aarch64, armv7 или i386."
for tool in tar uname; do
  command -v "$tool" >/dev/null 2>&1 || die "Не найдена команда $tool."
done

echo
echo "${C_DIM}====================================================${C_RESET}"
echo " ${C_BOLD}Amnezia Browser VPN · установка для Linux${C_RESET}"
echo "${C_DIM}====================================================${C_RESET}"
info "Папка проекта: $SCRIPT_DIR"
log "INFO" "старт установки, архитектура $DOWNLOAD_ARCH"

[[ -f "$SCRIPT_DIR/extension/manifest.json" ]] || die "В проекте нет extension/manifest.json. Распакуйте архив репозитория целиком."

step "1/6" "Проверка доступа в интернет"
if (( OFFLINE )); then
  warn "Режим --offline: сеть не проверяется."
elif command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1; then
  if fetch "https://go.dev/dl/?mode=json" >/dev/null 2>&1; then
    ok "go.dev доступен."
  elif fetch "https://proxy.golang.org" >/dev/null 2>&1; then
    warn "go.dev недоступен, но модули Go могут скачаться."
  else
    warn "Интернет недоступен. Если Go и модули уже скачаны, установка продолжится."
  fi
else
  warn "Нет curl и wget: скачивание зависимостей недоступно."
fi

# --- Go -----------------------------------------------------------------------
step "2/6" "Подготовка Go"
CACHED_GO="$APP_DIR/tools/go/bin/go"
GO_BIN=""
if [[ -n "$GO_PATH" ]]; then
  [[ -x "$GO_PATH" ]] || die "Не найден исполняемый файл Go: $GO_PATH"
  GO_BIN="$GO_PATH"
  ok "Использую указанный Go: $GO_BIN"
elif (( ! FRESH_GO )) && [[ -x "$CACHED_GO" ]] && go_is_new_enough "$CACHED_GO"; then
  GO_BIN="$CACHED_GO"
  ok "Использую ранее скачанный Go ($("$GO_BIN" version | awk '{print $3}'))."
elif (( ! FRESH_GO )) && command -v go >/dev/null 2>&1 && go_is_new_enough "$(command -v go)"; then
  GO_BIN="$(command -v go)"
  ok "Использую Go из системы ($("$GO_BIN" version | awk '{print $3}'))."
else
  (( OFFLINE )) && die "Go 1.25+ не найден, а установлен режим --offline. Скачайте Go: https://go.dev/dl/"
  info "Подходящий Go не найден — скачиваю официальную сборку."
  GO_JSON="$(fetch "https://go.dev/dl/?mode=json" || fetch "https://golang.google.cn/dl/?mode=json" || true)"
  [[ -n "$GO_JSON" ]] || die "Не удалось получить список версий Go с go.dev."
  GO_VERSION="$(echo "$GO_JSON" | grep -m1 -o '"version": *"[^"]*"' | sed -e 's/.*"\(go[0-9.]*\)".*/\1/' || true)"
  [[ -n "$GO_VERSION" ]] || die "Не удалось определить последнюю версию Go."
  GO_FILE="$GO_VERSION.linux-$DOWNLOAD_ARCH.tar.gz"
  GO_SHA="$(echo "$GO_JSON" | grep -A6 -F "\"filename\": \"$GO_FILE\"" | grep -m1 -o '"sha256": *"[a-f0-9]*"' | sed -e 's/.*"\([a-f0-9]*\)".*/\1/' || true)"
  info "Версия $GO_VERSION (linux/$DOWNLOAD_ARCH)"

  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  download "https://go.dev/dl/$GO_FILE" "$TMP_DIR/go.tar.gz" || die "Не удалось скачать $GO_FILE."
  if [[ -n "$GO_SHA" ]]; then
    if command -v sha256sum >/dev/null 2>&1; then
      ACTUAL_SHA="$(sha256sum "$TMP_DIR/go.tar.gz" | awk '{print $1}')"
      [[ "$ACTUAL_SHA" == "$GO_SHA" ]] || die "Контрольная сумма SHA-256 не совпала. Загрузка отменена."
      ok "Контрольная сумма SHA-256 совпала."
    else
      warn "sha256sum не найден: пропускаю проверку контрольной суммы."
    fi
  else
    warn "Не удалось получить SHA-256 из API: проверка пропущена."
  fi

  tar -C "$TMP_DIR" -xzf "$TMP_DIR/go.tar.gz" || die "Не удалось распаковать архив Go."
  [[ -x "$TMP_DIR/go/bin/go" ]] || die "В архиве нет go/bin/go."
  mkdir -p "$APP_DIR/tools"
  rm -rf "$APP_DIR/tools/go"
  mv "$TMP_DIR/go" "$APP_DIR/tools/go"
  GO_BIN="$APP_DIR/tools/go/bin/go"
  chmod +x "$GO_BIN"
  ok "Go установлен в $APP_DIR/tools/go"
fi

export GOPATH="$APP_DIR/go"
export GOCACHE="$APP_DIR/go-cache"
export CGO_ENABLED=0
mkdir -p "$GOPATH" "$GOCACHE"

# --- Сборка -------------------------------------------------------------------
step "3/6" "Сборка локального компонента"
info "Проверяю запущенный туннель..."
stop_tunnel
if (( OFFLINE )); then
  info "Режим --offline: пропускаю загрузку модулей."
else
  MODULE_OK=0
  for proxy in "$GOPROXY_OVERRIDE" "" "https://proxy.golang.org,direct" "https://goproxy.io,direct" "https://goproxy.cn,direct"; do
    if [[ -n "$proxy" ]]; then
      export GOPROXY="$proxy"
      label="$proxy"
    else
      unset GOPROXY
      label="по умолчанию"
    fi
    info "Модули Go ($label)..."
    if (cd "$SCRIPT_DIR/native" && "$GO_BIN" mod download >>"$LOG_FILE" 2>&1); then
      MODULE_OK=1
      break
    fi
    warn "Не удалось скачать модули через $label."
  done
  (( MODULE_OK )) || die "Не удалось скачать Go-модули. Проверьте интернет или укажите --goproxy."
  ok "Зависимости загружены."
fi

GO_BIN="$GO_BIN" bash "$SCRIPT_DIR/native/build.sh" || die "Сборка завершилась ошибкой."
BUILT_HOST="$SCRIPT_DIR/native/AmneziaBrowserVpnHost"
[[ -x "$BUILT_HOST" ]] || die "Сборка не создала исполняемый файл."

# --- Установка файлов -----------------------------------------------------------
step "4/6" "Установка файлов"
stop_tunnel
mkdir -p "$APP_DIR/native"
rm -rf "$APP_DIR/extension"
cp -a "$SCRIPT_DIR/extension" "$APP_DIR/extension"
install -m 700 "$BUILT_HOST" "$APP_DIR/native/AmneziaBrowserVpnHost"
install -m 700 "$SCRIPT_DIR/native/install.sh" "$APP_DIR/native/install.sh"
chmod +x "$APP_DIR/native/install.sh"
ok "Компоненты установлены в $APP_DIR"

# --- Регистрация ----------------------------------------------------------------
step "5/6" "Регистрация Native Messaging"
"$APP_DIR/native/AmneziaBrowserVpnHost" install || die "Не удалось зарегистрировать Native Messaging host."

EXTENSION_ID="$(extension_id_from_manifest "$APP_DIR/extension/manifest.json" || true)"
if [[ -n "$EXTENSION_ID" ]]; then
  ok "ID расширения: $EXTENSION_ID"
else
  warn "Не удалось вычислить ID расширения (нужны base64 и sha256sum/shasum)."
fi

# --- Расширение ------------------------------------------------------------------
step "6/6" "Подключение расширения"
if (( NO_EXTENSION )); then
  info "Режим --no-extension: останавливаюсь на Native Messaging."
else
  BROWSER=""
  for candidate in google-chrome google-chrome-stable chromium chromium-browser microsoft-edge microsoft-edge-stable brave-browser brave-browser-stable vivaldi vivaldi-stable; do
    if command -v "$candidate" >/dev/null 2>&1; then
      BROWSER="$(command -v "$candidate")"
      break
    fi
  done

  if copy_to_clipboard "$APP_DIR/extension"; then
    ok "Путь к папке extension скопирован в буфер обмена."
  else
    info "Буфер обмена недоступен (нет wl-copy/xclip/xsel) — путь ниже."
  fi

  if [[ -z "$BROWSER" ]]; then
    warn "Браузер на Chromium не найден. Установите Chrome/Chromium и запустите установщик снова."
  else
    info "Браузер: $BROWSER"
    BROWSER_RUNNING=0
    if command -v pgrep >/dev/null 2>&1 && pgrep -f "$(basename "$BROWSER")" >/dev/null 2>&1; then
      BROWSER_RUNNING=1
    fi
    if (( LOAD_EXTENSION )); then
      if (( BROWSER_RUNNING )); then
        warn "Браузер уже запущен: --load-extension не сработает, загрузите расширение вручную."
      else
        "$BROWSER" --load-extension="$APP_DIR/extension" >/dev/null 2>&1 &
        ok "Браузер запущен с расширением (--load-extension)."
      fi
    else
      "$BROWSER" "$(browser_url "$BROWSER")" >/dev/null 2>&1 &
      ok "Открыл $(browser_url "$BROWSER")."
    fi
  fi
fi

# --- Проверка конфига (необязательно) --------------------------------------------
if [[ -n "$CHECK_CONFIG" ]]; then
  echo
  info "Проверка профиля $CHECK_CONFIG:"
  if "$APP_DIR/native/AmneziaBrowserVpnHost" check "$CHECK_CONFIG"; then
    ok "Профиль разобран, host готов его использовать."
  else
    warn "Профиль не подходит: смотрите сообщение выше."
  fi
fi

# --- Итог ------------------------------------------------------------------------
echo
echo "  ${C_BOLD}Установка завершена.${C_RESET}"
echo
echo "  Компонент:     $APP_DIR/native/AmneziaBrowserVpnHost"
[[ -n "$EXTENSION_ID" ]] && echo "  ID расширения: $EXTENSION_ID"
echo "  Папка:         $APP_DIR/extension"
echo "  Журнал:        $LOG_FILE"
echo "  Удаление:      ./uninstall.sh"
echo
echo "  Последний шаг — подключить расширение в браузере:"
echo "    1. Откройте chrome://extensions (или edge://extensions)."
echo "    2. Включите «Режим разработчика»."
echo "    3. «Загрузить распакованное расширение» → $APP_DIR/extension"
echo "       (путь уже в буфере обмена: Ctrl+V)"
echo "    4. Подтвердите разрешения (прокси, приватность, native messaging)."
echo
log "OK" "установка завершена: id=${EXTENSION_ID:-unknown}"
