#!/usr/bin/env bash
# Установщик Amnezia Browser VPN для Linux.
#
# Один запуск делает всё: проверяет систему, при необходимости сам скачивает
# официальный Go, собирает Native Messaging host, регистрирует его в браузерах
# на Chromium и подсказывает, как подключить расширение.
#
#   ./install.sh                    обычная установка
#   ./install.sh --auto-load        открыть браузер сразу с расширением
#   ./install.sh --uninstall        удаление
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/native/common.sh"

NATIVE_DIR="$SCRIPT_DIR/native"
EXTENSION_SRC="$SCRIPT_DIR/extension"
LOG_FILE="$APP_DIR/install.log"
MIN_GO_MAJOR=1
MIN_GO_MINOR=25
TOTAL_STEPS=7

GO_PATH=""
GOPROXY_FLAG=""
OFFLINE=0
SKIP_BROWSER=0
AUTO_LOAD=0
FRESH_GO=0
SKIP_BUILD=0
TIMER_START="$(date +%s)"

usage() {
  cat <<'USAGE'
Установщик Amnezia Browser VPN для Linux

Использование: ./install.sh [параметры]

  --go ПУТЬ         использовать указанный go (по умолчанию ищется сам и скачивается)
  --goproxy АДРЕС   свой GOPROXY, например https://goproxy.io,direct
  --offline         не обращаться к интернету (нужны заранее скачанные Go и модули)
  --skip-browser    не открывать браузер после установки
  --auto-load       открыть браузер сразу с подключённым расширением (--load-extension)
  --fresh-go        скачать Go заново, даже если подходящая версия уже есть
  --skip-build      не собирать (использовать существующий native/AmneziaBrowserVpnHost;
                    режим для отладки и тестов на не-Linux машинах)
  --uninstall       удалить установку
  -h, --help        эта справка
USAGE
}

while (( $# > 0 )); do
  case "$1" in
    --go) shift; [[ $# -gt 0 ]] || { echo "--go требует путь" >&2; exit 2; }; GO_PATH="$1" ;;
    --goproxy) shift; [[ $# -gt 0 ]] || { echo "--goproxy требует значение" >&2; exit 2; }; GOPROXY_FLAG="$1" ;;
    --offline) OFFLINE=1 ;;
    --skip-browser) SKIP_BROWSER=1 ;;
    --auto-load) AUTO_LOAD=1 ;;
    --fresh-go) FRESH_GO=1 ;;
    --skip-build) SKIP_BUILD=1 ;;
    --uninstall) exec bash "$SCRIPT_DIR/uninstall.sh" "${@:2}" ;;
    -h|--help) usage; exit 0 ;;
    *) usage; echo "Неизвестный параметр: $1" >&2; exit 2 ;;
  esac
  shift
done

# --- вывод ---------------------------------------------------------------------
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
head_line() { echo; echo "${C_DIM}====================================================${C_RESET}"; echo " ${C_BOLD}$*${C_RESET}"; echo "${C_DIM}====================================================${C_RESET}"; }
step() { echo; echo "${C_CYAN}[$1/$TOTAL_STEPS]${C_RESET} $2"; log "INFO" "--- шаг $1: $2"; }
info() { echo "      $*"; log "INFO" "$*"; }
ok()   { echo "  ${C_GREEN}OK${C_RESET}  $*"; log "OK" "$*"; }
warn() { echo "  ${C_YELLOW}!!${C_RESET}  $*"; log "WARN" "$*"; }
die() {
  echo >&2
  echo "  ${C_RED}Ошибка:${C_RESET} $*" >&2
  echo "  Журнал: $LOG_FILE" >&2
  echo >&2
  log "ERROR" "$*"
  exit 1
}

# --- утилиты --------------------------------------------------------------------
http_get() {
  local url="$1"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --retry 2 --max-time 120 "$url"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- --timeout=120 "$url"
  else
    return 1
  fi
}

http_download() {
  local url="$1" out="$2"
  if command -v curl >/dev/null 2>&1; then
    curl -fL --retry 3 --max-time 900 --silent --show-error -o "$out" "$url"
  elif command -v wget >/dev/null 2>&1; then
    wget -q --tries=3 --timeout=60 -O "$out" "$url"
  else
    die "Нужен curl или wget."
  fi
}

check_endpoint() {
  local host="$1" port="${2:-443}"
  if command -v nc >/dev/null 2>&1; then
    nc -z -w 3 "$host" "$port" >/dev/null 2>&1 && return 0
    return 1
  fi
  (exec 3<>"/dev/tcp/$host/$port") >/dev/null 2>&1 && return 0
  return 1
}

sha256_of() {
  local file="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$file" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$file" | awk '{print $1}'
  else
    echo ""
  fi
}

go_version_pair() {
  # Возвращает "1 25" для go1.25.x. Регулярки не используем — только разбор строки.
  local go_bin="$1" raw version major minor
  raw="$("$go_bin" env GOVERSION 2>/dev/null || true)"
  [[ -n "$raw" ]] || raw="$("$go_bin" version 2>/dev/null | awk '{print $3}' || true)"
  version="${raw#go}"
  [[ "$version" != "$raw" ]] || return 1
  major="${version%%.*}"
  version="${version#*.}"
  minor="${version%%.*}"
  [[ -n "$major" && -n "$minor" ]] || return 1
  echo "$major $minor"
}

go_is_new_enough() {
  local go_bin="$1" pair major minor
  [[ -n "$go_bin" && -x "$go_bin" ]] || return 1
  pair="$(go_version_pair "$go_bin")" || return 1
  major="$(echo "$pair" | cut -d' ' -f1)"
  minor="$(echo "$pair" | cut -d' ' -f2)"
  [[ -n "$major" && -n "$minor" ]] || return 1
  (( major > MIN_GO_MAJOR || (major == MIN_GO_MAJOR && minor >= MIN_GO_MINOR) ))
}

go_display_version() {
  local raw
  raw="$("$1" env GOVERSION 2>/dev/null || true)"
  [[ -n "$raw" ]] || raw="$("$1" version 2>/dev/null | awk '{print $3}' || true)"
  echo "$raw"
}

detect_arch() {
  case "$(uname -m)" in
    x86_64|amd64) echo "amd64" ;;
    aarch64|arm64) echo "arm64" ;;
    *) echo "" ;;
  esac
}

# --- 1. Система ------------------------------------------------------------------
head_line "Amnezia Browser VPN · установка для Linux"
info "Папка проекта: $SCRIPT_DIR"
info "Каталог данных: $APP_DIR"
log "INFO" "старт установки; ОС $(uname -s) $(uname -m); --skip-build=$SKIP_BUILD"

step 1 "Проверка системы"
if [[ "$(uname -s)" != "Linux" ]]; then
  if (( SKIP_BUILD )); then
    warn "Это не Linux ($(uname -s)): режим --skip-build, проверка ОС только предупреждает."
  else
    die "Этот установщик предназначен для Linux. Найдено: $(uname -s)."
  fi
fi
ARCH="$(detect_arch)"
if [[ -z "$ARCH" ]]; then
  if (( SKIP_BUILD )); then
    ARCH="amd64"
    warn "Архитектура $(uname -m) не поддерживается установщиком; для --skip-build предполагаю amd64."
  else
    die "Неподдерживаемая архитектура: $(uname -m). Нужны x86_64/amd64 или aarch64/arm64."
  fi
fi
[[ -f "$EXTENSION_SRC/manifest.json" ]] || die "В проекте нет extension/manifest.json. Распакуйте репозиторий целиком."
for tool in tar uname awk; do
  command -v "$tool" >/dev/null 2>&1 || die "Не найдена команда $tool."
done
mkdir -p "$APP_DIR"
ok "Linux, архитектура: $ARCH"

# --- 2. Сеть ---------------------------------------------------------------------
step 2 "Проверка доступа в интернет"
if (( OFFLINE )); then
  warn "Режим --offline: сеть не проверяется, всё должно быть уже скачано."
else
  GO_DEV_OK=0
  GOPROXY_NET_OK=0
  check_endpoint go.dev 443 && GO_DEV_OK=1
  check_endpoint proxy.golang.org 443 && GOPROXY_NET_OK=1
  if (( GO_DEV_OK && GOPROXY_NET_OK )); then
    ok "Интернет доступен (go.dev, proxy.golang.org)."
  elif (( GO_DEV_OK )); then
    warn "proxy.golang.org недоступен: установщик попробует зеркала Go-модулей."
  elif (( GOPROXY_NET_OK )); then
    warn "go.dev недоступен: если Go не установлен, скачивание может не удаться."
  else
    warn "Нет доступа к go.dev и proxy.golang.org. Если Go и модули уже скачаны, установка продолжится."
  fi
fi

# --- 3. Go -----------------------------------------------------------------------
step 3 "Подготовка Go"
CACHED_GO="$APP_DIR/tools/go/bin/go"
GO_BIN=""
if [[ -n "$GO_PATH" ]]; then
  [[ -x "$GO_PATH" ]] || die "Не найден исполняемый файл Go: $GO_PATH"
  go_is_new_enough "$GO_PATH" || die "Go по пути $GO_PATH старше $MIN_GO_MAJOR.$MIN_GO_MINOR."
  GO_BIN="$GO_PATH"
  ok "Использую указанный Go: $GO_BIN ($(go_display_version "$GO_BIN"))"
elif (( ! FRESH_GO )) && go_is_new_enough "$CACHED_GO"; then
  GO_BIN="$CACHED_GO"
  ok "Использую ранее скачанный Go ($(go_display_version "$GO_BIN"))"
elif (( ! FRESH_GO )) && command -v go >/dev/null 2>&1 && go_is_new_enough "$(command -v go)"; then
  GO_BIN="$(command -v go)"
  ok "Использую Go из системы ($(go_display_version "$GO_BIN"))"
else
  (( OFFLINE )) && die "Go $MIN_GO_MAJOR.$MIN_GO_MINOR+ не найден, а включён режим --offline. Скачайте Go с https://go.dev/dl/ и запустите с --go ПУТЬ."
  info "Подходящий Go не найден — скачиваю официальную сборку."
  GO_JSON="$(http_get 'https://go.dev/dl/?mode=json' || http_get 'https://golang.google.cn/dl/?mode=json' || true)"
  [[ -n "$GO_JSON" ]] || die "Не удалось получить список версий Go с go.dev. Скачайте Go вручную: https://go.dev/dl/"
  GO_VERSION="$(printf '%s' "$GO_JSON" | grep -m1 -o '"version": *"[^"]*"' | cut -d'"' -f4 || true)"
  [[ -n "$GO_VERSION" ]] || die "Не удалось определить последнюю версию Go."
  GO_FILE="$GO_VERSION.linux-$ARCH.tar.gz"
  GO_SHA="$(printf '%s' "$GO_JSON" | grep -A6 -F "\"filename\": \"$GO_FILE\"" | grep -m1 -o '"sha256": *"[a-f0-9]*"' | cut -d'"' -f4 || true)"
  info "Версия $GO_VERSION (linux/$ARCH)"

  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  info "Скачиваю $GO_FILE..."
  http_download "https://go.dev/dl/$GO_FILE" "$TMP_DIR/go.tar.gz" || die "Не удалось скачать $GO_FILE."
  if command -v du >/dev/null 2>&1; then
    info "Загрузка завершена ($(du -h "$TMP_DIR/go.tar.gz" | awk '{print $1}'))."
  fi
  if [[ -n "$GO_SHA" ]]; then
    ACTUAL_SHA="$(sha256_of "$TMP_DIR/go.tar.gz")"
    if [[ -z "$ACTUAL_SHA" ]]; then
      warn "Нет sha256sum/shasum: проверка контрольной суммы пропущена."
    elif [[ "$ACTUAL_SHA" != "$GO_SHA" ]]; then
      die "Контрольная сумма SHA-256 не совпала с официальной. Загрузка отменена."
    else
      ok "Контрольная сумма SHA-256 совпала."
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

export GOROOT="$("$GO_BIN" env GOROOT 2>/dev/null || dirname "$(dirname "$GO_BIN")")"
export GOPATH="$APP_DIR/gopath"
export GOCACHE="$APP_DIR/gocache"
export CGO_ENABLED=0
mkdir -p "$GOPATH" "$GOCACHE"
info "GOROOT=$GOROOT"
info "GOPATH=$GOPATH"

# --- 4. Сборка -------------------------------------------------------------------
step 4 "Сборка локального компонента"
stop_tunnel
if (( SKIP_BUILD )); then
  warn "Режим --skip-build: сборка и загрузка модулей пропущены."
else
  MODULE_OK=0
  if (( OFFLINE )); then
    info "Режим --offline: загрузка модулей пропущена."
    MODULE_OK=1
  else
    for proxy in "$GOPROXY_FLAG" "" "https://proxy.golang.org,direct" "https://goproxy.io,direct" "https://goproxy.cn,direct"; do
      if [[ -n "$proxy" ]]; then
        export GOPROXY="$proxy"
        label="$proxy"
      else
        unset GOPROXY
        label="по умолчанию"
      fi
      info "Модули Go ($label)..."
      if (cd "$NATIVE_DIR" && "$GO_BIN" mod download >>"$LOG_FILE" 2>&1); then
        MODULE_OK=1
        break
      fi
      warn "Не удалось скачать модули через $label."
    done
  fi
  (( MODULE_OK )) || die "Не удалось скачать Go-модули. Проверьте интернет или укажите --goproxy."
  ok "Зависимости загружены."

  GO_BIN="$GO_BIN" GOARCH="$ARCH" bash "$NATIVE_DIR/build.sh" || die "Сборка завершилась ошибкой."
fi

HOST_BIN="$NATIVE_DIR/$HOST_NAME"
if [[ ! -x "$HOST_BIN" ]]; then
  if (( SKIP_BUILD )); then
    die "Нет собранного $HOST_BIN. Соберите его (./install.sh без --skip-build) или скопируйте бинарь вручную."
  fi
  die "Сборка не создала $HOST_BIN."
fi
if (( ! SKIP_BUILD )); then
  VERSION_OUTPUT="$("$HOST_BIN" --version 2>/dev/null || true)"
  if [[ "$VERSION_OUTPUT" != amnezia-browser-vpn-host* ]]; then
    die "Собранный компонент не запускается (--version не отвечает)."
  fi
  ok "Проверка запуска пройдена: $VERSION_OUTPUT"
fi

# --- 5. Установка файлов и регистрация --------------------------------------------
step 5 "Установка файлов и Native Messaging"
mkdir -p "$APP_DIR/native"
rm -rf "$APP_DIR/extension"
cp -a "$EXTENSION_SRC" "$APP_DIR/extension"
install -m 700 "$HOST_BIN" "$APP_DIR/native/$HOST_NAME"
install -m 755 "$NATIVE_DIR/install.sh" "$APP_DIR/native/install.sh"
ok "Компоненты установлены в $APP_DIR"

REGISTER_OUTPUT="$(bash "$APP_DIR/native/install.sh" 2>&1)" || {
  printf '%s
' "$REGISTER_OUTPUT" >>"$LOG_FILE" 2>/dev/null || true
  die "Не удалось зарегистрировать Native Messaging host: $REGISTER_OUTPUT"
}
printf '%s
' "$REGISTER_OUTPUT" >>"$LOG_FILE" 2>/dev/null || true
EXTENSION_ID="$(printf '%s
' "$REGISTER_OUTPUT" | sed -n 's/^Extension ID: *//p' | head -n1)"
if [[ -n "$EXTENSION_ID" ]]; then
  ok "Native Messaging зарегистрирован, ID расширения: $EXTENSION_ID"
else
  ok "Native Messaging зарегистрирован."
fi

# --- 6. Расширение ----------------------------------------------------------------
step 6 "Подключение расширения"
EXTENSION_DIR="$APP_DIR/extension"
if copy_to_clipboard "$EXTENSION_DIR"; then
  ok "Путь к папке extension скопирован в буфер обмена."
else
  info "Буфер обмена недоступен (нет wl-copy/xclip/xsel) — путь указан ниже."
fi

BROWSER=""
if (( SKIP_BROWSER )); then
  info "Режим --skip-browser: браузер не открывается."
elif BROWSER="$(find_browser)"; then
  info "Браузер: $BROWSER"
  BROWSER_RUNNING=0
  if command -v pgrep >/dev/null 2>&1 && pgrep -f "$(basename "$BROWSER")" >/dev/null 2>&1; then
    BROWSER_RUNNING=1
  fi
  if (( AUTO_LOAD )); then
    if (( BROWSER_RUNNING )); then
      warn "Браузер уже запущен: --load-extension не сработает, загрузите расширение вручную."
    else
      "$BROWSER" --load-extension="$EXTENSION_DIR" >/dev/null 2>&1 &
      ok "Браузер запущен с расширением (--load-extension)."
    fi
  else
    "$BROWSER" "$(browser_url "$BROWSER")" >/dev/null 2>&1 &
    ok "Открыл $(browser_url "$BROWSER")."
  fi
else
  warn "Браузер на Chromium не найден. Установите Chrome/Chromium и откройте chrome://extensions вручную."
fi

# --- 7. Итог ----------------------------------------------------------------------
step 7 "Готово"
ELAPSED=$(( $(date +%s) - TIMER_START ))
echo
echo "  ${C_BOLD}Установка завершена за ${ELAPSED} с${C_RESET}"
echo
echo "  Компонент:     $APP_DIR/native/$HOST_NAME"
[[ -n "$EXTENSION_ID" ]] && echo "  ID расширения: $EXTENSION_ID"
echo "  Папка:         $EXTENSION_DIR"
echo "  Журнал:        $LOG_FILE"
echo "  Удаление:      ./uninstall.sh"
echo
echo "  Последний шаг — подключить расширение в браузере:"
echo "    1. Откройте chrome://extensions (или edge://extensions)."
echo "    2. Включите «Режим разработчика»."
echo "    3. «Загрузить распакованное расширение» → $EXTENSION_DIR"
echo "       (путь уже в буфере обмена: вставьте Ctrl+V)"
echo "    4. Подтвердите разрешения (прокси, приватность, native messaging)."
echo
log "OK" "установка завершена за ${ELAPSED} с; id=${EXTENSION_ID:-unknown}"
exit 0
