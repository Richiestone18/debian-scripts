#!/usr/bin/env bash
# Instala autologin-debian en /usr/local/sbin y deja el comando disponible.
set -euo pipefail

URL="${AUTOLOGIN_URL:-https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh}"
DESTINO="/usr/local/sbin/autologin-debian"

if [ "$(id -u)" -ne 0 ]; then
  echo "Esto necesita root. Ejecútalo así:"
  echo "  curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/install-autologin.sh | sudo bash"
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
echo "  sudo autologin-debian --probar    # simular, sin cambios"
echo "  sudo autologin-debian             # aplicar"
echo "  sudo autologin-debian --estado    # ver configuración actual"
echo "  sudo autologin-debian --quitar    # revertir"
