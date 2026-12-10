#!/usr/bin/env bash
# Este instalador ahora vive en https://github.com/Richiestone18/limpiar-kernels
# Este archivo solo redirige, para que los comandos viejos sigan funcionando.
set -o pipefail
if ! curl -fsSL --retry 3 https://raw.githubusercontent.com/Richiestone18/limpiar-kernels/main/install-limpiar-kernels.sh | bash -s -- "$@"; then
  echo "No pude descargar el instalador desde su repo nuevo (limpiar-kernels)." >&2
  exit 1
fi
