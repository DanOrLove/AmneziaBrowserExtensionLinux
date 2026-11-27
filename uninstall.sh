#!/usr/bin/env bash
# Удаление Amnezia Browser VPN для Linux.
#
# Останавливает туннель, снимает регистрацию Native Messaging, удаляет
# компонент, скачанный Go и рабочие данные.
#
#   ./uninstall.sh              удалить всё (с подтверждением)
#   ./uninstall.sh --force      без подтверждения
#   ./uninstall.sh --keep-data  оставить журнал и рабочие данные
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/native/common.sh"
NATIVE_DIR="$SCRIPT_DIR/native"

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

Использование: ./uninstall.sh [параметры]

  --force, -y    не спрашивать подтверждение
  --keep-data    оставить журнал и рабочие данные
  -h, --help     эта справка
USAGE
      exit 0
      ;;
    *) die "Неизвестный параметр: $1" ;;
  esac
  shift
done

echo
echo "${C_BOLD}Amnezia Browser VPN · удаление${C_RESET}"

if (( ! FORCE )); then
  printf 'Удалить компонент, регистрацию и рабочие данные (журнал, скачанный Go)? [y/N] '
  read -r answer || answer=""
  case "${answer:-}" in
    y|Y|yes|д|Д|да) ;;
    *) info "Удаление отменено."; exit 0 ;;
  esac
fi

# 1. Туннель.
stop_tunnel silent

# 2. Регистрация Native Messaging: сначала через сам host, затем вручную по путям.
REMOVED=0
INSTALLED_HOST="$APP_DIR/native/$HOST_NAME"
if [[ -x "$INSTALLED_HOST" ]] && "$INSTALLED_HOST" uninstall >/dev/null 2>&1; then
  ok "Регистрация Native Messaging удалена (host uninstall)."
  REMOVED=1
else
  while IFS= read -r manifest; do
    if [[ -f "$manifest" ]]; then
      rm -f "$manifest" && REMOVED=1
    fi
  done < <(native_manifest_paths)
  if (( REMOVED )); then
    ok "Регистрация Native Messaging удалена (файлы манифестов)."
  else
    info "Манифесты Native Messaging не найдены — регистрация уже удалена."
  fi
fi

# 3. Собранный бинарник в проекте.
if [[ -f "$NATIVE_DIR/$HOST_NAME" ]]; then
  rm -f "$NATIVE_DIR/$HOST_NAME" && ok "Удалён собранный $NATIVE_DIR/$HOST_NAME."
fi

# 4. Данные и скачанные инструменты.
if (( KEEP_DATA )); then
  info "Рабочие данные сохранены: $APP_DIR"
else
  rm -rf "$APP_DIR"
  ok "Удалена папка $APP_DIR"
fi
rm -rf "$APP_CONFIG_DIR"
ok "Удалена папка $APP_CONFIG_DIR"

echo
echo "  ${C_BOLD}Готово.${C_RESET}"
echo "  Если расширение было подключено через «Загрузить распакованное»,"
echo "  удалите его на странице chrome://extensions (или edge://extensions)."
echo
