#!/usr/bin/env bash
# Удаление Amnezia Browser VPN для Linux.
#
# Останавливает туннель, удаляет регистрацию Native Messaging, системную
# регистрацию расширения, скачанный Go и рабочие данные.
#
#   ./uninstall.sh              удалить всё (с подтверждением)
#   ./uninstall.sh --force      без подтверждения
#   ./uninstall.sh --keep-data  оставить журнал и рабочие данные
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/native/common.sh"
APP_DIR="$APP_DATA_DIR"

FORCE=0
KEEP_DATA=0

if [[ -t 1 ]]; then
  C_RESET="$(printf '\033[0m')"; C_BOLD="$(printf '\033[1m')"
  C_GREEN="$(printf '\033[32m')"; C_YELLOW="$(printf '\033[33m')"
  C_RED="$(printf '\033[31m')"
else
  C_RESET=''; C_BOLD=''; C_GREEN=''; C_YELLOW=''; C_RED=''
fi

info() { echo "      $*"; }
ok()   { echo "  ${C_GREEN}OK${C_RESET}  $*"; }
warn() { echo "  ${C_YELLOW}!!${C_RESET}  $*"; }
die()  { echo "  ${C_RED}Ошибка:${C_RESET} $*" >&2; exit 1; }

while (( $# > 0 )); do
  case "$1" in
    --force|-y) FORCE=1 ;;
    --keep-data) KEEP_DATA=1 ;;
    -h|--help)
      cat <<'USAGE'
Удаление Amnezia Browser VPN для Linux

  ./uninstall.sh              удалить всё (с подтверждением)
  ./uninstall.sh --force      без подтверждения
  ./uninstall.sh --keep-data  оставить журнал и рабочие данные
USAGE
      exit 0
      ;;
    *) die "Неизвестный параметр: $1" ;;
  esac
  shift
done

echo
echo "${C_BOLD}Amnezia Browser VPN · удаление${C_RESET}"
echo

if (( ! FORCE )); then
  printf 'Удалить компонент, регистрацию и рабочие данные (журнал, скачанный Go)? [y/N] '
  read -r answer || answer=""
  case "$answer" in
    y|Y|yes|д|Д|да) ;;
    *) info "Удаление отменено."; exit 0 ;;
  esac
fi

# 1. Туннель.
stop_tunnel

# 2. Регистрация Native Messaging: сначала пробуем сам host, потом файлы руками.
MANIFESTS_REMOVED=0
HOST_BINARY="$APP_DIR/native/AmneziaBrowserVpnHost"
if [[ -x "$HOST_BINARY" ]] && "$HOST_BINARY" uninstall >/dev/null 2>&1; then
  ok "Регистрация Native Messaging удалена (через host uninstall)."
  MANIFESTS_REMOVED=1
else
  CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
  for browser_dir in google-chrome google-chrome-for-testing chromium microsoft-edge BraveSoftware/Brave-Browser vivaldi; do
    manifest="$CONFIG_HOME/$browser_dir/NativeMessagingHosts/com.amnezia.browser_vpn.json"
    if [[ -f "$manifest" ]]; then
      rm -f "$manifest" && MANIFESTS_REMOVED=1
    fi
  done
  if (( MANIFESTS_REMOVED )); then
    ok "Регистрация Native Messaging удалена (файлы манифестов)."
  else
    info "Манифесты Native Messaging не найдены — регистрация уже удалена."
  fi
fi

# 3. Системная регистрация расширения (файлы, которые записал install.sh).
EXTENSION_FILES="$APP_DIR/system-extensions.list"
if [[ -s "$EXTENSION_FILES" ]]; then
  pending=()
  while IFS= read -r path; do
    [[ -n "$path" ]] && [[ -f "$path" ]] && pending+=("$path")
  done <"$EXTENSION_FILES"
  if (( ${#pending[@]} > 0 )); then
    if command -v sudo >/dev/null 2>&1 && sudo -v; then
      for path in "${pending[@]}"; do
        sudo rm -f "$path" || warn "Не удалось удалить $path"
      done
      ok "Системная регистрация расширения удалена."
    else
      warn "Без пароля администратора не удалить системные файлы расширения:"
      printf '      sudo rm -f %s
' "${pending[@]}"
    fi
  fi
  rm -f "$EXTENSION_FILES"
fi

# 4. Рабочие данные.
if (( KEEP_DATA )); then
  info "Рабочие данные сохранены: $APP_DIR"
else
  rm -rf "$APP_DIR"
  ok "Удалена папка $APP_DIR"
  rm -rf "$APP_CONFIG_DIR"
  ok "Удалена папка $APP_CONFIG_DIR"
fi

echo
echo "  ${C_BOLD}Готово.${C_RESET}"
echo "  Если расширение было подключено через «Загрузить распакованное»,"
echo "  удалите его на странице chrome://extensions (или edge://extensions)."
echo
