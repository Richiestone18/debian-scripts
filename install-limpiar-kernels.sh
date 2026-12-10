#!/usr/bin/env bash
# Instala limpiar-kernels en /usr/local/sbin y deja el comando disponible.
set -euo pipefail

URL="${KERNELS_URL:-https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh}"
DESTINO="/usr/local/sbin/limpiar-kernels"

if [ "$(id -u)" -ne 0 ]; then
  echo "Esto necesita root. Ejecútalo así:"
  echo "  curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/install-limpiar-kernels.sh | sudo bash"
  exit 1
fi

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

echo "Descargando $URL ..."
curl -fsSL --retry 3 "$URL" -o "$tmp"
if ! bash -n "$tmp"; then
  echo "El archivo descargado no es un script de bash válido; no instalo nada." >&2
  exit 1
fi
install -m 0755 "$tmp" "$DESTINO"

echo "Instalado en $DESTINO"
echo
echo "Úsalo así:"
echo "  sudo limpiar-kernels --lista            # ver cuántos kernels hay"
echo "  sudo limpiar-kernels --probar           # simular la limpieza"
echo "  sudo limpiar-kernels --si               # limpiar conservando 2"
echo "  sudo limpiar-kernels --conservar 3 --si # conservar 3"
