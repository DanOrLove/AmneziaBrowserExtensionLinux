#!/usr/bin/env bash
# Общие функции установщика Amnezia Browser VPN для Linux.
# Подключается через: . "$SCRIPT_DIR/native/common.sh"
# Требует, чтобы APP_DIR уже был определён вызывающим скриптом.

APP_DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/AmneziaBrowserVPN"
APP_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/AmneziaBrowserVPN"
HOST_BINARY_NAME="AmneziaBrowserVpnHost"

# Читает proxy.pid: новый формат "PID PORT", старый — просто "PID".
read_proxy_pidfile() {
  local pid_file="$APP_CONFIG_DIR/proxy.pid"
  [[ -f "$pid_file" ]] || pid_file="$APP_DATA_DIR/proxy.pid"
  [[ -f "$pid_file" ]] || return 1
  read -r PROXY_PID PROXY_PORT _ <"$pid_file" 2>/dev/null || true
  [[ "${PROXY_PID:-}" =~ ^[0-9]+$ ]] || return 1
  [[ "${PROXY_PORT:-}" =~ ^[0-9]+$ ]] || PROXY_PORT=""
  return 0
}

# Проверяет, что процесс $pid — именно наш host (а не чужой процесс с тем же PID).
is_our_host() {
  local pid="$1" exe="" args=""
  if [[ -r "/proc/$pid/exe" ]]; then
    exe="$(readlink -f "/proc/$pid/exe" 2>/dev/null || true)"
    case "$exe" in
      *"$HOST_BINARY_NAME"*) return 0 ;;
      *) return 1 ;;
    esac
  fi
  # Запасной путь: /proc недоступен (контейнер без proc) — смотрим командную строку.
  if command -v ps >/dev/null 2>&1; then
    args="$(ps -p "$pid" -o args= 2>/dev/null || true)"
    case "$args" in
      *"$HOST_BINARY_NAME proxy"*) return 0 ;;
      *) return 1 ;;
    esac
  fi
  return 1
}

# Останавливает туннель, если он запущен. Возвращает 0 всегда.
stop_tunnel() {
  local pid="${PROXY_PID:-}" waited=0
  if read_proxy_pidfile; then
    pid="$PROXY_PID"
    if is_our_host "$pid"; then
      kill "$pid" 2>/dev/null || true
      while (( waited < 30 )) && kill -0 "$pid" 2>/dev/null; do
        sleep 0.1
        waited=$((waited + 1))
      done
      kill -0 "$pid" 2>/dev/null && kill -9 "$pid" 2>/dev/null || true
      echo "  Остановлен туннель (PID $pid${PROXY_PORT:+, порт $PROXY_PORT})." >&2
    else
      echo "  PID $pid из proxy.pid не принадлежит $HOST_BINARY_NAME — процесс не тронут." >&2
    fi
  fi

  # Подчищаем осиротевшие процессы: host мог остаться без pid-файла.
  if command -v pgrep >/dev/null 2>&1; then
    while read -r orphan; do
      [[ -n "$orphan" ]] || continue
      is_our_host "$orphan" || continue
      kill "$orphan" 2>/dev/null || true
    done < <(pgrep -f "$APP_DATA_DIR/native/$HOST_BINARY_NAME proxy" 2>/dev/null || true)
  fi

  rm -f "$APP_CONFIG_DIR/proxy.pid" "$APP_DATA_DIR/proxy.pid" 2>/dev/null || true
  rm -f "$APP_CONFIG_DIR/active.conf" "$APP_DATA_DIR/active.conf" 2>/dev/null || true
  return 0
}

# Проверяет, слушает ли кто-то localhost:$port (чистый bash, без ss/netstat).
port_is_open() {
  local port="$1"
  [[ "$port" =~ ^[0-9]+$ ]] || return 1
  (exec 3<>"/dev/tcp/127.0.0.1/$port") >/dev/null 2>&1 || return 1
  exec 3<&- 2>/dev/null || true
  return 0
}
