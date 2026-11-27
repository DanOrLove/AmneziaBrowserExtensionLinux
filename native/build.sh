#!/usr/bin/env bash
# Сборка Native Messaging host для Linux.
# Отдельный запуск: bash ./native/build.sh
# install.sh вызывает этот файл, уже подготовив Go и переменные окружения.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
HOST_PATH="$SCRIPT_DIR/AmneziaBrowserVpnHost"
APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/AmneziaBrowserVPN"
MIN_GO_MAJOR=1
MIN_GO_MINOR=25

die() { echo "Ошибка: $*" >&2; exit 1; }

resolve_go() {
  if [[ -n "${GO_BIN:-}" ]]; then
    echo "$GO_BIN"
    return
  fi
  if [[ -x "$APP_DIR/tools/go/bin/go" ]]; then
    echo "$APP_DIR/tools/go/bin/go"
    return
  fi
  if command -v go >/dev/null 2>&1; then
    command -v go
    return
  fi
  echo ""
}

GO_BIN="$(resolve_go)"
[[ -n "$GO_BIN" ]] || die "Go $MIN_GO_MAJOR.$MIN_GO_MINOR+ не найден. Запустите ./install.sh из корня проекта — он скачает Go автоматически."

# Версию разбираем без регулярок: только параметры оболочки.
raw_version="$("$GO_BIN" env GOVERSION 2>/dev/null || true)"
[[ -n "$raw_version" ]] || raw_version="$("$GO_BIN" version 2>/dev/null | awk '{print $3}' || true)"
go_version="${raw_version#go}"
[[ "$go_version" != "$raw_version" ]] || die "Не удалось определить версию Go ($GO_BIN)."
go_major="${go_version%%.*}"
go_rest="${go_version#*.}"
go_minor="${go_rest%%.*}"
[[ -n "$go_major" && -n "$go_minor" ]] || die "Не удалось разобрать версию Go: $raw_version"
if (( go_major < MIN_GO_MAJOR || (go_major == MIN_GO_MAJOR && go_minor < MIN_GO_MINOR) )); then
  die "Нужен Go $MIN_GO_MAJOR.$MIN_GO_MINOR или новее, найден $raw_version. Запустите ./install.sh — он обновит Go."
fi

case "$(uname -m)" in
  x86_64|amd64) detected_arch=amd64 ;;
  aarch64|arm64) detected_arch=arm64 ;;
  *) detected_arch="" ;;
esac
go_arch="${GOARCH:-$detected_arch}"
[[ -n "$go_arch" ]] || die "Неподдерживаемая архитектура: $(uname -m). Нужны x86_64 или aarch64."

export CGO_ENABLED=0
export GOOS=linux
export GOARCH="$go_arch"

cd "$SCRIPT_DIR"
"$GO_BIN" build -trimpath -buildvcs=false -ldflags "-s -w" -o "$HOST_PATH" .
chmod 700 "$HOST_PATH"

if [[ ! -s "$HOST_PATH" ]]; then
  die "Сборка не создала $HOST_PATH."
fi

if ! "$HOST_PATH" --version 2>/dev/null | grep -q "amnezia-browser-vpn-host"; then
  if [[ "$(uname -s)" == "Linux" ]]; then
    die "Собранный компонент не запускается (--version не отвечает)."
  fi
  echo "Предупреждение: бинарник собран для Linux, запуск проверяется только на Linux." >&2
fi

echo "Собрано: $HOST_PATH ($go_arch, $raw_version)"
