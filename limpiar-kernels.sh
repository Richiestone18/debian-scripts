#!/usr/bin/env bash
# ============================================================================
#  limpiar-kernels.sh  v1.0
#  Revisa cuántos kernels hay instalados en Debian y quita los que ya no se
#  necesitan junto con sus headers y dependencias, conservando siempre el
#  kernel en uso y al menos uno anterior de respaldo.
#
#  Uso:
#     sudo ./limpiar-kernels.sh                # interactivo, conserva 2
#     sudo ./limpiar-kernels.sh --probar       # solo muestra qué haría
#              ./limpiar-kernels.sh --lista     # solo lista los kernels
#     sudo ./limpiar-kernels.sh --conservar 3  # conservar 3 (incluye el actual)
#     sudo ./limpiar-kernels.sh --si           # sin preguntar confirmación
# ============================================================================
set -euo pipefail
trap 'rc=$?; echo "[ERROR] falló la línea $LINENO (código $rc)" >&2' ERR

VERSION="1.0"
ARGS_ORIG=("$@")

URL_CRUDA="${KERNELS_URL:-https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh}"
BASENAME="${0##*/}"
if [ -f "$0" ] && [ -r "$0" ] && [ "$BASENAME" != "bash" ] && [ "$BASENAME" != "sh" ]; then
  CMD_BASE="sudo $0"
else
  CMD_BASE="curl -fsSL $URL_CRUDA | sudo bash -s --"
fi

if [ -t 1 ]; then
  C_AZUL=$'\033[1;34m'; C_VERDE=$'\033[1;32m'; C_AMA=$'\033[1;33m'
  C_ROJO=$'\033[1;31m'; C_FIN=$'\033[0m'
else
  C_AZUL=""; C_VERDE=""; C_AMA=""; C_ROJO=""; C_FIN=""
fi
info()  { echo "${C_AZUL}==>${C_FIN} $*"; }
ok()    { echo "${C_VERDE}  ✓${C_FIN} $*"; }
aviso() { echo "${C_AMA}  !${C_FIN} $*" >&2; }
error() { echo "${C_ROJO}[ERROR]${C_FIN} $*" >&2; }
morir() { error "$*"; trap - ERR; exit 1; }

DRY=0
SOLO_LISTA=0
SI=0
CONSERVAR=2

ayuda() {
  cat <<'EOF'
limpiar-kernels.sh — quita kernels viejos de Debian con sus dependencias

  sudo ./limpiar-kernels.sh [opciones]

Opciones:
  -n, --probar           muestra qué haría, sin borrar nada
  -l, --lista            solo lista los kernels instalados y cuántos son
  -c, --conservar N      cuántos kernels dejar (incluye el que está en uso)
                         por defecto 2: el actual y uno anterior de respaldo
  -s, --si               no pedir confirmación (para uso por SSH o scripts)
  -h, --help             esta ayuda
  -V, --version          versión

Nunca quita el kernel que está corriendo. Después del purge corre
apt-get autoremove --purge para llevarse headers comunes y kbuild huérfanos.
EOF
}

while (($#)); do
  case "$1" in
    -h|--help)      ayuda; exit 0 ;;
    -V|--version)   echo "$VERSION"; exit 0 ;;
    -n|--probar|--dry-run) DRY=1 ;;
    -l|--lista|--listar)   SOLO_LISTA=1 ;;
    -s|--si|--yes)  SI=1 ;;
    -c|--conservar) CONSERVAR="${2:?falta el número}"; shift ;;
    --conservar=*)  CONSERVAR="${1#*=}" ;;
    -*)             morir "opción desconocida: $1 (usa --help)" ;;
    *)              morir "argumento no esperado: $1 (usa --help)" ;;
  esac
  shift
done

if ! [[ "$CONSERVAR" =~ ^[0-9]+$ ]] || ((CONSERVAR < 1)); then
  morir "--conservar necesita un número entero de 1 o más"
fi

# Argumentos sin las opciones de solo lectura, para el mensaje "para aplicarlo"
ARGS_LIMPIOS=()
for a in "${ARGS_ORIG[@]}"; do
  case "$a" in
    -n|--probar|--dry-run|-l|--lista|--listar) ;;
    *) ARGS_LIMPIOS+=("$a") ;;
  esac
done
mostrar_comando_aplicar() {
  echo -n "  Para aplicarlo: $CMD_BASE"
  if ((${#ARGS_LIMPIOS[@]})); then printf ' %q' "${ARGS_LIMPIOS[@]}"; fi
  echo
}

if ((EUID != 0)) && ((DRY == 0)) && ((SOLO_LISTA == 0)); then
  error "Esto necesita permisos de root. Ejecútalo así:"
  printf '    %s' "$CMD_BASE"
  if ((${#ARGS_ORIG[@]})); then
    printf ' %q' "${ARGS_ORIG[@]}"
  fi
  printf '\n'
  trap - ERR
  exit 1
fi

ARCH=$(dpkg --print-architecture)
RUNNING=$(uname -r)

# Paquetes instalados que empiezan con un patrón (solo estado instalado)
instalados() { # $1 patrón
  dpkg-query -W -f='${Package}\t${Status}\n' "$1" 2>/dev/null \
    | awk -F'\t' '$2 ~ /installed$/ {print $1}'
}

# Kernels de paquete: versiones ABI (6.1.0-13-amd64, 6.12.30-amd64...)
kernels_instalados() {
  instalados 'linux-image-*' \
    | sed -n 's/^linux-image-//p' \
    | grep -E '^[0-9]' \
    | grep -vE -- '-dbg$' \
    | sort -u
}

# Paquetes que pertenecen a un ABI: imagen, headers propios y common
paquetes_de_abi() { # $1 abi
  local abi="$1" base p
  case "$abi" in
    *-"$ARCH") base="${abi%-"$ARCH"}" ;;
    *)         base="${abi%-*}" ;;
  esac
  for p in "linux-image-$abi" "linux-image-$abi-dbg" "linux-headers-$abi" \
           "linux-modules-$abi" "linux-modules-extra-$abi" \
           "linux-headers-$base-common"; do
    if dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'install ok installed'; then
      printf '%s\n' "$p"
    fi
  done
}

# Tamaño aproximado de un kernel en /boot
tamano_boot() { # $1 abi
  local total=0 f sz
  for f in /boot/vmlinuz-"$1" /boot/initrd.img-"$1"; do
    if [ -r "$f" ]; then
      sz=$(stat -c %s "$f" 2>/dev/null || echo 0)
      total=$((total + sz))
    fi
  done
  echo "$total"
}

formato_mb() { awk -v b="${1:-0}" 'BEGIN { printf "%.1f MB", b/1048576 }'; }

# ---------------------------------------------------------------------------
info "Kernel en ejecución: ${C_VERDE}${RUNNING}${C_FIN}"
info "Arquitectura: ${ARCH}"

mapfile -t KERNELS < <(kernels_instalados)

if ((${#KERNELS[@]} == 0)); then
  echo
  OTROS=$(instalados 'linux-image-*' || true)
  if [ -n "$OTROS" ]; then
    aviso "No hay kernels versionados (linux-image-<versión>-<arch>) instalados."
    echo "  Paquetes de kernel que sí están:"
    printf '%s\n' "$OTROS" | sed 's/^/    /'
    echo "  Son kernels propios de la imagen o del fabricante; no hay versiones"
    echo "  viejas que este script pueda limpiar."
  else
    aviso "No hay kernels instalados como paquete Debian (linux-image-*)."
    echo "  Este equipo usa un kernel que no viene de apt (imagen propia, ARM,"
    echo "  kernel compilado a mano). No hay nada que limpiar con este script."
  fi
  echo
  echo "  Kernel corriendo: $RUNNING"
  echo "  Archivos en /boot:"
  archivos_boot=()
  shopt -s nullglob
  archivos_boot=(/boot/vmlinuz-* /boot/Image* /boot/uImage*)
  shopt -u nullglob
  if ((${#archivos_boot[@]})); then
    printf '    %s\n' "${archivos_boot[@]}"
  else
    echo "    (sin vmlinuz, Image ni uImage en /boot)"
  fi
  trap - ERR
  exit 0
fi

mapfile -t ORDENADOS < <(printf '%s\n' "${KERNELS[@]}" | sort -V)
TOTAL=${#ORDENADOS[@]}

echo
info "Kernels instalados: ${TOTAL}"
for k in "${ORDENADOS[@]}"; do
  marca=""
  if [ "$k" = "$RUNNING" ]; then marca="  ${C_VERDE}(en uso)${C_FIN}"; fi
  printf '    %-28s %s%s\n' "$k" "$(formato_mb "$(tamano_boot "$k")")" "$marca"
done

if ((SOLO_LISTA)); then
  echo
  info "Solo listado. Para limpiar:"
  mostrar_comando_aplicar
  trap - ERR
  exit 0
fi

# Qué se conserva: el running + los N más nuevos
declare -A CONSERVAR_SET=()
CONSERVAR_SET["$RUNNING"]=1
restantes=$((CONSERVAR - 1))
((restantes < 0)) && restantes=0
for ((i = TOTAL - 1; i >= 0 && restantes > 0; i--)); do
  k="${ORDENADOS[i]}"
  if [ -z "${CONSERVAR_SET[$k]:-}" ]; then
    CONSERVAR_SET["$k"]=1
    restantes=$((restantes - 1))
  fi
done

QUITAR=()
for k in "${ORDENADOS[@]}"; do
  if [ -z "${CONSERVAR_SET[$k]:-}" ]; then
    QUITAR+=("$k")
  fi
done

echo
info "Se conservan:"
for k in "${ORDENADOS[@]}"; do
  if [ -n "${CONSERVAR_SET[$k]:-}" ]; then
    if [ "$k" = "$RUNNING" ]; then
      printf '    %s (en uso)\n' "$k"
    else
      printf '    %s\n' "$k"
    fi
  fi
done

if ((${#QUITAR[@]} == 0)); then
  echo
  ok "No hay kernels viejos que quitar (hay $TOTAL y se conservan $CONSERVAR)."
  trap - ERR
  exit 0
fi

PAQUETES=()
for k in "${QUITAR[@]}"; do
  mapfile -t -O "${#PAQUETES[@]}" PAQUETES < <(paquetes_de_abi "$k")
done
mapfile -t PAQUETES < <(printf '%s\n' "${PAQUETES[@]}" | sort -u)

echo
info "Se quitarán ${#QUITAR[@]} kernel(s):"
for k in "${QUITAR[@]}"; do
  printf '    %s\n' "$k"
done
echo
info "Paquetes a purgar (${#PAQUETES[@]}):"
printf '    %s\n' "${PAQUETES[@]}"

# Simulación de apt para ver el espacio y lo que arrastra
echo
info "Simulación de apt:"
SIMULACION=$(LC_ALL=C DEBIAN_FRONTEND=noninteractive apt-get -s purge "${PAQUETES[@]}" 2>&1 || true)
printf '%s\n' "$SIMULACION" | grep -E '^(Remv|Purg|After this operation|The following packages will be REMOVED)' | sed 's/^/    /' || true
SIM_AUTOREMOVE=$(LC_ALL=C DEBIAN_FRONTEND=noninteractive apt-get -s autoremove --purge 2>&1 || true)
AUTOREMOVE_EXTRA=$(printf '%s\n' "$SIM_AUTOREMOVE" | sed -n '/will be REMOVED/,/^$/p' | grep -E '^  ' || true)
if [ -n "$AUTOREMOVE_EXTRA" ]; then
  echo
  info "Que además se llevaría autoremove --purge:"
  printf '%s\n' "$AUTOREMOVE_EXTRA" | sed 's/^/    /'
fi

echo
info "Espacio en /boot antes: $(df -h /boot 2>/dev/null | awk 'NR==2 {print $4" libres de "$2}')"

if ((DRY)); then
  echo
  info "Simulación: no se borró nada."
  mostrar_comando_aplicar
  trap - ERR
  exit 0
fi

if ((SI == 0)); then
  if [ ! -t 0 ]; then
    morir "sin terminal para confirmar; vuelve a correrlo con --si"
  fi
  echo
  echo -n "Escribe SI para continuar: "
  read -r respuesta
  if [ "${respuesta,,}" != "si" ]; then
    echo "Cancelado. No se borró nada."
    trap - ERR
    exit 0
  fi
fi

# El meta (linux-image-amd64) debe quedar manual para seguir recibiendo kernels
for p in "linux-image-$ARCH" "linux-headers-$ARCH"; do
  if dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'install ok installed'; then
    apt-mark manual "$p" >/dev/null 2>&1 || true
  fi
done

info "Purgando paquetes..."
DEBIAN_FRONTEND=noninteractive apt-get -y purge "${PAQUETES[@]}"

info "Quitando dependencias huérfanas..."
DEBIAN_FRONTEND=noninteractive apt-get -y autoremove --purge

if command -v update-grub >/dev/null 2>&1; then
  info "Actualizando GRUB..."
  update-grub >/dev/null 2>&1 || aviso "update-grub devolvió error; revisa /boot/grub/grub.cfg"
fi

echo
info "Resultado:"
mapfile -t QUEDAN < <(kernels_instalados | sort -V)
for k in "${QUEDAN[@]}"; do
  if [ "$k" = "$RUNNING" ]; then
    printf '    %s (en uso)\n' "$k"
  else
    printf '    %s\n' "$k"
  fi
done
info "Espacio en /boot ahora: $(df -h /boot 2>/dev/null | awk 'NR==2 {print $4" libres de "$2}')"
info "Espacio en /: $(df -h / | awk 'NR==2 {print $4" libres de "$2}')"
echo
ok "Listo. El kernel en uso ($RUNNING) sigue intacto."
echo "  Ver de nuevo:  $CMD_BASE --lista"
