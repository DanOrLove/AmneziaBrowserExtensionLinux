#!/usr/bin/env bash
# Сборка Native Messaging host для Linux.
# Отдельный запуск: bash ./native/build.sh
# install.sh вызывает этот файл, передавая GO_BIN (уже подготовленный Go).
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
HOST_PATH="$SCRIPT_DIR/AmneziaBrowserVpnHost"
APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/AmneziaBrowserVPN"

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
[[ -n "$GO_BIN" ]] || die "Go 1.25+ не найден. Запустите ./install.sh из корня проекта — он скачает Go автоматически."

version_string="$("$GO_BIN" version 2>/dev/null | awk '{print $3}' || true)"
if [[ ! "$version_string" =~ go([0-9]+)\.([0-9]+) ]]; then
  die "Не удалось определить версию Go ($GO_BIN)."
fi
go_major="${BASH_REMATCH[1]}"
go_minor="${BASH_REMATCH[2]}"
if (( go_major < 1 || (go_major == 1 && go_minor < 25) )); then
  die "Нужен Go 1.25 или новее, найден $version_string. Запустите ./install.sh — он обновит Go."
fi

case "$(uname -m)" in
  x86_64|amd64) go_arch=amd64 ;;
  aarch64|arm64) go_arch=arm64 ;;
  armv7l|armv7*) go_arch=arm ;;
  i386|i686) go_arch=386 ;;
  *) die "Неподдерживаемая архитектура: $(uname -m)" ;;
esac

export CGO_ENABLED=0
export GOOS=linux
export GOARCH="$go_arch"

cd "$SCRIPT_DIR"
"$GO_BIN" build -trimpath -buildvcs=false -ldflags "-s -w" -o "$HOST_PATH" .
chmod 700 "$HOST_PATH"

if ! "$HOST_PATH" --version 2>/dev/null | grep -q "amnezia-browser-vpn-host"; then
  if [[ "$(uname -s)" == "Linux" ]]; then
    die "Собранный компонент не запускается."
  fi
  echo "Предупреждение: бинарник собран для Linux, запуск проверяется только на Linux." >&2
fi

echo "Собрано: $HOST_PATH ($go_arch, $version_string)"
