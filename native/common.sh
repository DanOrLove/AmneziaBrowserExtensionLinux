#!/usr/bin/env bash
# Общие функции установщика Amnezia Browser VPN для Linux.
# Подключается через точку: . "$SCRIPT_DIR/native/common.sh"
# Требует, чтобы вызывающий скрипт уже задал SCRIPT_DIR.

APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/AmneziaBrowserVPN"
APP_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/AmneziaBrowserVPN"
HOST_NAME="AmneziaBrowserVpnHost"

# PID-файл имеет формат "PID PORT"; старый формат (только PID) тоже читается.
read_proxy_pidfile() {
  local pid_file="$APP_CONFIG_DIR/proxy.pid"
  [[ -f "$pid_file" ]] || return 1
  read -r PROXY_PID PROXY_PORT _ <"$pid_file" 2>/dev/null || true
  [[ "${PROXY_PID:-}" =~ ^[0-9]+$ ]] || return 1
  [[ "${PROXY_PORT:-}" =~ ^[0-9]+$ ]] || PROXY_PORT=""
  return 0
}

# Проверяет, что процесс принадлежит нашему host, а не посторонней программе.
is_our_host() {
  local pid="$1" exe="" args=""
  if [[ -r "/proc/$pid/exe" ]]; then
    exe="$(readlink -f "/proc/$pid/exe" 2>/dev/null || true)"
    case "$exe" in
      *"$HOST_NAME"*) return 0 ;;
      *) return 1 ;;
    esac
  fi
  if command -v ps >/dev/null 2>&1; then
    args="$(ps -p "$pid" -o args= 2>/dev/null || true)"
    case "$args" in
      *"$HOST_NAME proxy"*) return 0 ;;
      *) return 1 ;;
    esac
  fi
  return 1
}

# Останавливает запущенный туннель и убирает рабочие файлы. Возвращает 0 всегда.
stop_tunnel() {
  local silent="${1:-}" pid="" port="" waited=0
  if read_proxy_pidfile; then
    pid="$PROXY_PID"
    port="${PROXY_PORT:-}"
    if is_our_host "$pid"; then
      kill "$pid" 2>/dev/null || true
      while (( waited < 30 )) && kill -0 "$pid" 2>/dev/null; do
        sleep 0.1
        waited=$((waited + 1))
      done
      kill -0 "$pid" 2>/dev/null && kill -9 "$pid" 2>/dev/null || true
      [[ -n "$silent" ]] || echo "      Остановлен туннель (PID $pid${port:+, порт $port})."
    else
      [[ -n "$silent" ]] || echo "      PID $pid из proxy.pid не принадлежит $HOST_NAME — процесс не тронут."
    fi
  fi

  # Осиротевшие процессы: host мог остаться без pid-файла.
  if command -v pgrep >/dev/null 2>&1; then
    while read -r orphan; do
      [[ -n "$orphan" ]] || continue
      is_our_host "$orphan" || continue
      kill "$orphan" 2>/dev/null || true
    done < <(pgrep -f "$APP_DIR/native/$HOST_NAME proxy" 2>/dev/null || true)
  fi

  rm -f "$APP_CONFIG_DIR/proxy.pid" "$APP_CONFIG_DIR/active.conf" 2>/dev/null || true
  return 0
}

# Каталоги манифестов Native Messaging для браузеров на Chromium (совпадают с registration.go).
native_manifest_paths() {
  local config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
  local browser
  for browser in google-chrome google-chrome-for-testing google-chrome-beta google-chrome-dev google-chrome-unstable chromium microsoft-edge BraveSoftware/Brave-Browser vivaldi; do
    echo "$config_home/$browser/NativeMessagingHosts/com.amnezia.browser_vpn.json"
  done
}

find_browser() {
  local candidate
  for candidate in google-chrome google-chrome-stable chromium chromium-browser microsoft-edge microsoft-edge-stable brave-browser brave-browser-stable vivaldi vivaldi-stable; do
    if command -v "$candidate" >/dev/null 2>&1; then
      command -v "$candidate"
      return 0
    fi
  done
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
