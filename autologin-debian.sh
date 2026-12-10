#!/usr/bin/env bash
# Este script ahora vive en https://github.com/Richiestone18/autologin-debian
# Este archivo solo redirige, para que los comandos viejos sigan funcionando.
set -o pipefail
if ! curl -fsSL --retry 3 https://raw.githubusercontent.com/Richiestone18/autologin-debian/main/autologin-debian.sh | bash -s -- "$@"; then
  echo "No pude descargar el script desde su repo nuevo (autologin-debian)." >&2
  exit 1
fi
