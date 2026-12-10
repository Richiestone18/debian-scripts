#!/usr/bin/env bash
# ============================================================================
#  autologin-debian.sh  v1.0
#  Detecta el gestor de inicio de sesión de Debian y deja al usuario
#  entrando automáticamente, sin pedir contraseña.
#
#  Uso:
#     sudo ./autologin-debian.sh              # detecta todo y lo aplica
#     sudo ./autologin-debian.sh ricardo      # usuario explícito
#     sudo ./autologin-debian.sh --probar     # solo muestra qué haría
#     sudo ./autologin-debian.sh --estado     # ver la configuración actual
#     sudo ./autologin-debian.sh --quitar     # revertir lo último aplicado
#     sudo ./autologin-debian.sh --sesion mate   # forzar sesión de escritorio
#
#  Gestores soportados: LightDM, GDM3, SDDM, LXDM, Ly, greetd y consola (tty1).
#  Respalda lo que toca en /var/backups/autologin-debian y registra cada
#  cambio en /var/lib/autologin-debian/estado para poder revertirlo.
# ============================================================================
set -euo pipefail
trap 'rc=$?; echo "[ERROR] falló la línea $LINENO (código $rc)" >&2' ERR

VERSION="1.0"
ARGS_ORIG=("$@")

# URL pública del script (se usa cuando se ejecuta por pipe: curl ... | sudo bash)
URL_CRUDA="${AUTOLOGIN_URL:-https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh}"
BASENAME="${0##*/}"
if [ -f "$0" ] && [ -r "$0" ] && [ "$BASENAME" != "bash" ] && [ "$BASENAME" != "sh" ]; then
  CMD_BASE="sudo $0"
else
  CMD_BASE="curl -fsSL $URL_CRUDA | sudo bash -s --"
fi

# --- Rutas (AUTOLOGIN_RAIZ permite probar contra un árbol falso) ------------
RAIZ="${AUTOLOGIN_RAIZ:-}"
FORZAR_DM="${AUTOLOGIN_DM:-}"
ES_PRUEBA=0
[ -n "$RAIZ" ] && ES_PRUEBA=1
ETC="${RAIZ}/etc"
BKPDIR="${RAIZ}/var/backups/autologin-debian"
ESTADODIR="${RAIZ}/var/lib/autologin-debian"
ESTADO="${ESTADODIR}/estado"
PASSWD_FILE="${AUTOLOGIN_PASSWD:-/etc/passwd}"

# --- Colores ----------------------------------------------------------------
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

# --- Opciones ---------------------------------------------------------------
DRY=0
ACCION="aplicar"          # aplicar | quitar | estado
USUARIO=""
SESION=""
REINICIAR=0

ayuda() {
  cat <<'EOF'
autologin-debian.sh — inicio de sesión automático en Debian

  sudo ./autologin-debian.sh [opciones] [usuario]

Opciones:
  -u, --usuario NOMBRE   usuario que entrará solo (por defecto: quien ejecuta sudo)
  -s, --sesion NOMBRE    sesión de escritorio (mate, xfce, plasma...); se detecta sola
  -n, --probar           simulación: detecta y muestra los cambios, sin escribir nada
  -e, --estado           muestra el gestor detectado y la configuración actual
  -q, --quitar           revierte los cambios de la última ejecución
  -r, --reiniciar        reinicia el gestor al terminar (cierra la sesión gráfica)
  -h, --help             esta ayuda
  -V, --version          versión

Gestores detectados automáticamente: lightdm, gdm3, sddm, lxdm, ly, greetd
y también el arranque en consola (autologin en tty1).

Ejemplos:
  sudo ./autologin-debian.sh                  # detecta y aplica
  sudo ./autologin-debian.sh --probar         # ver qué haría, sin cambios
  sudo ./autologin-debian.sh juan --probar    # simular con otro usuario
  sudo ./autologin-debian.sh --quitar         # regresar todo como estaba
EOF
}

while (($#)); do
  case "$1" in
    -h|--help)      ayuda; exit 0 ;;
    -V|--version)   echo "$VERSION"; exit 0 ;;
    -n|--probar|--dry-run) DRY=1 ;;
    -q|--quitar|--undo|--revertir) ACCION="quitar" ;;
    -e|--estado)    ACCION="estado" ;;
    -r|--reiniciar) REINICIAR=1 ;;
    -u|--usuario)   USUARIO="${2:?falta el nombre de usuario}"; shift ;;
    --usuario=*)    USUARIO="${1#*=}" ;;
    -s|--sesion)    SESION="${2:?falta el nombre de sesión}"; shift ;;
    --sesion=*)     SESION="${1#*=}" ;;
    -*)             morir "opción desconocida: $1 (usa --help)" ;;
    *)              USUARIO="$1" ;;
  esac
  shift
done

# --- Permisos ---------------------------------------------------------------
if ((EUID != 0)) && ((ES_PRUEBA == 0)) && [ "$ACCION" != "estado" ] && ((DRY == 0)); then
  error "Esto necesita permisos de root. Ejecútalo así:"
  printf '    %s' "$CMD_BASE"
  if ((${#ARGS_ORIG[@]})); then
    printf ' %q' "${ARGS_ORIG[@]}"
  fi
  printf '\n'
  exit 1
fi

# --- Utilidades de escritura ------------------------------------------------
respaldar() { # $1 archivo -> imprime la ruta del respaldo
  local f="$1" b
  mkdir -p "$BKPDIR"
  b="$BKPDIR/$(printf '%s' "$f" | sed 's|/|_|g')"
  cp -a "$f" "$b"
  printf '%s\n' "$b"
}

registrar() { # $* linea de acción (sin duplicados)
  if ((DRY)); then return 0; fi
  mkdir -p "$ESTADODIR"
  if [ -r "$ESTADO" ] && grep -qxF "$*" "$ESTADO"; then return 0; fi
  printf '%s\n' "$*" >> "$ESTADO"
}

escribir_archivo() { # $1=ruta destino; el contenido entra por stdin
  local f="$1" tmp existia=0 b
  tmp=$(mktemp)
  cat > "$tmp"
  if [ -e "$f" ]; then existia=1; fi
  if ((DRY)); then
    if ((existia)); then
      echo "${C_AMA}--- (simulación) se MODIFICARÍA $f ---${C_FIN}"
    else
      echo "${C_AMA}--- (simulación) se CREARÍA $f ---${C_FIN}"
    fi
    sed 's/^/    /' "$tmp"
    echo "${C_AMA}--- fin ---${C_FIN}"
  else
    if ((existia)); then
      # Si ya hay un respaldo guardado de este archivo, se conserva el original
      b=""
      if [ -r "$ESTADO" ]; then
        b=$(sed -n "s|^modificar RUTA=$f RESPALDO=||p" "$ESTADO" | head -n1 || true)
      fi
      if [ -z "$b" ] || [ ! -r "$b" ]; then
        b=$(respaldar "$f")
        registrar "modificar RUTA=$f RESPALDO=$b"
      fi
    else
      registrar "crear RUTA=$f"
    fi
    if ((ES_PRUEBA == 0)); then
      install -D -m 0644 -o root -g root "$tmp" "$f"
    else
      install -D -m 0644 "$tmp" "$f"
    fi
    ok "guardado $f"
  fi
  rm -f "$tmp"
}

# Separador usado al escribir claves (TOML y Ly quedan más legibles con " = ")
SEP_ACTUAL="="

# Escribe varias claves dentro de una sección INI, sin duplicarlas.
# ini_set_multi ARCHIVO SECCION "clave1=valor1" "clave2=valor2" ...
ini_set_multi() {
  local f="$1" sec="$2"; shift 2
  local pares tmp src sep="$SEP_ACTUAL"
  pares=$(printf '%s\n' "$@")
  src="$f"
  if [ ! -e "$f" ]; then src=/dev/null; fi
  tmp=$(mktemp)
  awk -v sec="$sec" -v pares="$pares" -v sep="$sep" '
    BEGIN {
      n = split(pares, arr, "\n")
      for (i = 1; i <= n; i++) {
        if (arr[i] == "") continue
        p = index(arr[i], "=")
        k = substr(arr[i], 1, p - 1)
        v = substr(arr[i], p + 1)
        vals[k] = v
        orden[++cnt] = k
      }
      insec = 0; existe = 0
    }
    function volcar(   i, k) {
      for (i = 1; i <= cnt; i++) {
        k = orden[i]
        if (!hecho[k]) { print k sep vals[k]; hecho[k] = 1 }
      }
    }
    /^[[:space:]]*\[/ {
      if (insec) volcar()
      linea = $0
      sub(/^[[:space:]]+/, "", linea)
      sub(/[[:space:]]+$/, "", linea)
      insec = (linea == ("[" sec "]"))
      if (insec) existe = 1
      print; next
    }
    {
      if (insec) {
        k = $0
        sub(/^[[:space:]]+/, "", k)
        if (k !~ /^[#;]/) {
          sub(/[[:space:]]*=.*$/, "", k)
          if (k in vals) {
            if (!hecho[k]) { print k sep vals[k]; hecho[k] = 1 }
            next
          }
        }
      }
      print
    }
    END {
      if (insec) volcar()
      if (!existe) { print ""; print "[" sec "]"; volcar() }
    }
  ' "$src" > "$tmp"
  escribir_archivo "$f" < "$tmp"
  rm -f "$tmp"
}

# Igual que ini_set_multi pero para archivos planos clave=valor (Ly).
kv_set() {
  local f="$1"; shift
  local pares tmp src sep="$SEP_ACTUAL"
  pares=$(printf '%s\n' "$@")
  src="$f"
  if [ ! -e "$f" ]; then src=/dev/null; fi
  tmp=$(mktemp)
  awk -v pares="$pares" -v sep="$sep" '
    BEGIN {
      n = split(pares, arr, "\n")
      for (i = 1; i <= n; i++) {
        if (arr[i] == "") continue
        p = index(arr[i], "=")
        k = substr(arr[i], 1, p - 1)
        v = substr(arr[i], p + 1)
        vals[k] = v
        orden[++cnt] = k
      }
    }
    {
      k = $0
      sub(/^[[:space:]]+/, "", k)
      if (k !~ /^[#;]/) {
        sub(/[[:space:]]*=.*$/, "", k)
        if (k in vals) {
          if (!hecho[k]) { print k sep vals[k]; hecho[k] = 1 }
          next
        }
      }
      print
    }
    END {
      for (i = 1; i <= cnt; i++) {
        k = orden[i]
        if (!hecho[k]) print k sep vals[k]
      }
    }
  ' "$src" > "$tmp"
  escribir_archivo "$f" < "$tmp"
  rm -f "$tmp"
}

# --- Detección --------------------------------------------------------------
normaliza_dm() {
  case "$1" in
    gdm) echo gdm3 ;;
    *)   echo "$1" ;;
  esac
}

detectar_dm() {
  local s=""
  if [ -n "$FORZAR_DM" ]; then normaliza_dm "$FORZAR_DM"; return; fi
  if ((ES_PRUEBA == 0)); then
    s=$(systemctl show -p Id --value display-manager.service 2>/dev/null || true)
    s="${s%.service}"
    case "$s" in
      lightdm|gdm3|gdm|sddm|lxdm|xdm|ly|greetd) normaliza_dm "$s"; return ;;
    esac
  fi
  if [ -r "${ETC}/X11/default-display-manager" ]; then
    s=$(basename "$(head -n1 "${ETC}/X11/default-display-manager" | tr -d '[:space:]')" 2>/dev/null || true)
    case "$s" in
      lightdm|gdm3|gdm|sddm|lxdm|xdm|ly|greetd) normaliza_dm "$s"; return ;;
    esac
  fi
  local p
  for p in lightdm gdm3 gdm sddm lxdm xdm greetd ly; do
    if pgrep -x "$p" >/dev/null 2>&1; then normaliza_dm "$p"; return; fi
  done
  echo "ninguno"
}

home_usuario() { getent passwd "$1" | cut -d: -f6; }

detectar_usuario() {
  local u=""
  if [ -n "$USUARIO" ]; then
    u="$USUARIO"
  elif [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ]; then
    u="$SUDO_USER"
  else
    u=$(loginctl list-users --no-legend 2>/dev/null | awk '$1 >= 1000 {print $2; exit}' || true)
    if [ -z "$u" ]; then
      u=$(who 2>/dev/null | awk 'NR == 1 {print $1}' || true)
    fi
    if [ -z "$u" ]; then
      # Sin sesión abierta (uso típico por SSH en otra computadora):
      # si hay un solo usuario humano, ese es.
      local candidatos=()
      while IFS=: read -r nombre _ uid _ _ home shell; do
        if [ "$uid" -ge 1000 ] && [ "$uid" -lt 65000 ] && [ -d "$home" ] \
           && [ "$shell" != "/usr/sbin/nologin" ] && [ "$shell" != "/bin/false" ]; then
          candidatos+=("$nombre")
        fi
      done < "$PASSWD_FILE"
      if ((${#candidatos[@]} == 1)); then
        u="${candidatos[0]}"
      elif ((${#candidatos[@]} > 1)); then
        morir "hay varios usuarios humanos ($(printf '%s ' "${candidatos[@]}")); indica cuál: $CMD_BASE <usuario>"
      fi
    fi
  fi
  [ -n "$u" ] || morir "no pude detectar el usuario; pásalo: $CMD_BASE <usuario>"
  id -u "$u" >/dev/null 2>&1 || morir "el usuario '$u' no existe en este equipo"
  printf '%s\n' "$u"
}

listar_sesiones() {
  ls -1 /usr/share/xsessions/*.desktop /usr/share/wayland-sessions/*.desktop 2>/dev/null \
    | xargs -r -n1 basename 2>/dev/null | sed 's/\.desktop$//' | sort -u
}

detectar_sesion() { # $1 = usuario
  local u="$1" s="" f arr=()
  if [ -n "$SESION" ]; then printf '%s\n' "$SESION"; return; fi
  local acs="${RAIZ}/var/lib/AccountsService/users/$u"
  if [ -r "$acs" ]; then
    s=$(sed -n 's/^XSession=//p' "$acs" | head -n1)
  fi
  if [ -z "$s" ]; then
    local dmrc; dmrc="$(home_usuario "$u")/.dmrc"
    if [ -r "$dmrc" ]; then
      s=$(sed -n 's/^Session=//p' "$dmrc" | head -n1)
    fi
  fi
  if [ -z "$s" ]; then
    while IFS= read -r f; do
      [ -n "$f" ] && arr+=("$(basename "$f" .desktop)")
    done < <(ls -1 /usr/share/xsessions/*.desktop /usr/share/wayland-sessions/*.desktop 2>/dev/null || true)
    if ((${#arr[@]} == 1)); then s="${arr[0]}"; fi
  fi
  printf '%s\n' "$s"
}

comando_sesion() { # $1 = nombre de sesión -> línea Exec
  local n="$1" d f
  for d in /usr/share/xsessions /usr/share/wayland-sessions; do
    f="$d/$n.desktop"
    if [ -r "$f" ]; then
      grep -m1 '^Exec=' "$f" | cut -d= -f2-
      return 0
    fi
  done
  return 1
}

# --- Configuradores ---------------------------------------------------------
configurar_lightdm() {
  local u="$1" s="$2" f="${ETC}/lightdm/lightdm.conf.d/50-autologin.conf" contenido
  contenido="[Seat:*]
autologin-user=$u
autologin-user-timeout=0"
  if [ -n "$s" ]; then
    contenido+="
autologin-session=$s"
  fi
  printf '%s\n' "$contenido" | escribir_archivo "$f"

  if getent group nopasswdlogin >/dev/null 2>&1; then
    if id -nG "$u" 2>/dev/null | tr ' ' '\n' | grep -qx nopasswdlogin; then
      ok "el usuario ya pertenece al grupo nopasswdlogin"
    elif ((DRY)) || ((ES_PRUEBA)); then
      echo "  ${C_AMA}[simulación]${C_FIN} agregaría a $u al grupo nopasswdlogin"
    else
      usermod -aG nopasswdlogin "$u"
      registrar "grupo USUARIO=$u GRUPO=nopasswdlogin"
      ok "agregado al grupo nopasswdlogin (lo recomienda Debian para LightDM)"
    fi
  fi

  if grep -qE '^[[:space:]]*autologin-user[[:space:]]*=' "${ETC}/lightdm/lightdm.conf" 2>/dev/null; then
    aviso "lightdm.conf también trae autologin-user: el archivo nuevo (50-autologin.conf) se lee al final y gana."
  fi
}

configurar_gdm3() {
  local u="$1" f="${ETC}/gdm3/daemon.conf"
  if [ ! -e "$f" ]; then
    f="${ETC}/gdm/custom.conf"
  fi
  [ -e "$f" ] || morir "no encuentro daemon.conf de GDM (¿está instalado gdm3?)"
  ini_set_multi "$f" daemon "AutomaticLoginEnable=true" "AutomaticLogin=$u"
}

configurar_sddm() {
  local u="$1" s="$2" f="${ETC}/sddm.conf.d/autologin.conf"
  local pares=("User=$u")
  if [ -n "$s" ]; then
    pares+=("Session=$s")
  else
    aviso "SDDM sin sesión definida: usará la última recordada. Si falla, repite con --sesion <nombre>."
  fi
  ini_set_multi "$f" Autologin "${pares[@]}"
}

configurar_lxdm() {
  local u="$1" f="${ETC}/lxdm/lxdm.conf"
  [ -e "$f" ] || morir "no existe $f (¿está instalado lxdm?)"
  ini_set_multi "$f" base "autologin=$u"
}

configurar_ly() {
  local u="$1" f="${ETC}/ly/config.ini"
  [ -e "$f" ] || morir "no existe $f (¿está instalado ly?)"
  SEP_ACTUAL=" = "
  kv_set "$f" "auto_login_user=$u"
  SEP_ACTUAL="="
}

configurar_greetd() {
  local u="$1" s="$2" f="${ETC}/greetd/config.toml" cmd
  [ -e "$f" ] || morir "no existe $f (¿está instalado greetd?)"
  [ -n "$s" ] || morir "greetd necesita saber la sesión; indícala con --sesion (disponibles: $(listar_sesiones | tr '\n' ' '))"
  cmd=$(comando_sesion "$s" || true)
  [ -n "$cmd" ] || morir "no encontré el archivo de la sesión '$s' en /usr/share/xsessions"
  SEP_ACTUAL=" = "
  ini_set_multi "$f" initial_session "command=\"$cmd\"" "user=\"$u\""
  SEP_ACTUAL="="
}

configurar_consola() {
  local u="$1" f="${ETC}/systemd/system/getty@tty1.service.d/autologin.conf" agetty
  agetty=$(command -v agetty || echo /sbin/agetty)
  aviso "No hay gestor gráfico: configuro autologin en la consola (tty1). En un servidor esto baja la seguridad."
  cat <<EOF | escribir_archivo "$f"
[Service]
ExecStart=
ExecStart=-$agetty --autologin $u --noclear %I \$TERM
EOF
  if ((DRY)) || ((ES_PRUEBA)); then
    echo "  ${C_AMA}[simulación]${C_FIN} systemctl daemon-reload"
  else
    systemctl daemon-reload
  fi
}

# --- Ver estado -------------------------------------------------------------
mostrar_estado() {
  local dm u s
  dm=$(detectar_dm)
  info "Gestor de inicio de sesión detectado: ${dm}"
  u=$(detectar_usuario || true)
  if [ -z "$u" ]; then
    error "no pude detectar un usuario con sesión"
    return 0
  fi
  s=$(detectar_sesion "$u")
  info "Usuario: $u   (home: $(home_usuario "$u"))"
  info "Sesión de escritorio: ${s:-no detectada}"
  echo
  case "$dm" in
    lightdm)  local f="${ETC}/lightdm/lightdm.conf.d/50-autologin.conf"
              if [ -e "$f" ]; then echo "Archivo: $f"; sed 's/^/    /' "$f"; else echo "Sin archivo de autologin propio."; fi ;;
    gdm3)     for f in "${ETC}/gdm3/daemon.conf" "${ETC}/gdm/custom.conf"; do
                if [ -e "$f" ]; then echo "Archivo: $f"; grep -E '^[[:space:]]*(AutomaticLogin|AutomaticLoginEnable)' "$f" | sed 's/^/    /' || true; break; fi
              done ;;
    sddm)     local f="${ETC}/sddm.conf.d/autologin.conf"
              if [ -e "$f" ]; then echo "Archivo: $f"; sed 's/^/    /' "$f"; else echo "Sin archivo de autologin propio."; fi ;;
    lxdm)     echo "Archivo: ${ETC}/lxdm/lxdm.conf"; grep -E '^[[:space:]]*autologin' "${ETC}/lxdm/lxdm.conf" | sed 's/^/    /' || true ;;
    ly)       echo "Archivo: ${ETC}/ly/config.ini"; grep -E '^[[:space:]]*auto_login_user' "${ETC}/ly/config.ini" | sed 's/^/    /' || true ;;
    greetd)   echo "Archivo: ${ETC}/greetd/config.toml"; sed 's/^/    /' "${ETC}/greetd/config.toml" ;;
    ninguno)  local f="${ETC}/systemd/system/getty@tty1.service.d/autologin.conf"
              if [ -e "$f" ]; then echo "Consola (tty1): $f"; sed 's/^/    /' "$f"; else echo "Consola sin autologin configurado."; fi ;;
    *)        aviso "Gestor '$dm' no soportado por este script." ;;
  esac
  echo
  if [ -r "$ESTADO" ]; then
    info "Última ejecución registrada en $ESTADO:"
    sed 's/^/    /' "$ESTADO"
  fi
}

# --- Revertir ---------------------------------------------------------------
quitar() {
  if [ ! -r "$ESTADO" ] || [ ! -s "$ESTADO" ]; then
    morir "no hay cambios registrados que revertir ($ESTADO no existe o está vacío)"
  fi
  info "Revirtiendo la última configuración aplicada..."
  local lineas=() i l resto ruta b u g
  mapfile -t lineas < "$ESTADO"
  for ((i = ${#lineas[@]} - 1; i >= 0; i--)); do
    l="${lineas[i]}"
    case "$l" in
      "crear RUTA="*)
        ruta="${l#crear RUTA=}"
        if ((DRY)); then
          echo "  ${C_AMA}[simulación]${C_FIN} borraría $ruta"
        else
          rm -f "$ruta"
          ok "borrado $ruta"
        fi
        ;;
      "modificar RUTA="*)
        resto="${l#modificar RUTA=}"
        ruta="${resto%% *}"
        b="${resto#*RESPALDO=}"
        if ((DRY)); then
          echo "  ${C_AMA}[simulación]${C_FIN} restauraría $ruta desde $b"
        elif [ -r "$b" ]; then
          cp -a "$b" "$ruta"
          ok "restaurado $ruta"
        else
          aviso "no encontré el respaldo $b; no toco $ruta"
        fi
        ;;
      "grupo USUARIO="*)
        resto="${l#grupo USUARIO=}"
        u="${resto%% *}"
        g="${resto#*GRUPO=}"
        if ((DRY)) || ((ES_PRUEBA)); then
          echo "  ${C_AMA}[simulación]${C_FIN} sacaría a $u del grupo $g"
        else
          gpasswd -d "$u" "$g" >/dev/null 2>&1 || true
          ok "saqué a $u del grupo $g"
        fi
        ;;
    esac
  done
  if ((DRY)) || ((ES_PRUEBA)); then
    echo "  ${C_AMA}[simulación]${C_FIN} systemctl daemon-reload"
  else
    systemctl daemon-reload || true
  fi
  if ((DRY)); then return 0; fi
  mv "$ESTADO" "${ESTADO}.revertido.$(date +%s)"
  ok "configuración revertida"
}

# ============================================================================
#  Principal
# ============================================================================
case "$ACCION" in
  estado) mostrar_estado; exit 0 ;;
  quitar) quitar; echo; info "Reinicia el equipo (o el gestor) para que tome efecto."; exit 0 ;;
esac

DM=$(detectar_dm)
if ! USUARIO_DETECTADO=$(detectar_usuario); then
  exit 1
fi
SESION_DETECTADA=$(detectar_sesion "$USUARIO_DETECTADO")

info "Gestor de inicio de sesión: ${C_VERDE}${DM}${C_FIN}"
info "Usuario: ${C_VERDE}${USUARIO_DETECTADO}${C_FIN}   Sesión: ${SESION_DETECTADA:-la que recuerde el gestor}"
echo

# Validaciones previas
if [ "$DM" != "lightdm" ] && [ "$DM" != "gdm3" ] && [ "$DM" != "sddm" ] \
   && [ "$DM" != "lxdm" ] && [ "$DM" != "ly" ] && [ "$DM" != "greetd" ] && [ "$DM" != "ninguno" ]; then
  morir "el gestor '$DM' no está soportado por este script"
fi

if [ "$DM" != "ninguno" ] && ((ES_PRUEBA == 0)) && ((DRY == 0)); then
  if ! systemctl is-enabled "${DM}.service" >/dev/null 2>&1; then
    aviso "${DM} no está habilitado al arranque; el autologin no se verá hasta habilitarlo."
  fi
fi

if ((DRY == 0)); then
  mkdir -p "$ESTADODIR"
fi

info "Aplicando configuración..."
case "$DM" in
  lightdm) configurar_lightdm "$USUARIO_DETECTADO" "$SESION_DETECTADA" ;;
  gdm3)    configurar_gdm3 "$USUARIO_DETECTADO" ;;
  sddm)    configurar_sddm "$USUARIO_DETECTADO" "$SESION_DETECTADA" ;;
  lxdm)    configurar_lxdm "$USUARIO_DETECTADO" ;;
  ly)      configurar_ly "$USUARIO_DETECTADO" ;;
  greetd)  configurar_greetd "$USUARIO_DETECTADO" "$SESION_DETECTADA" ;;
  ninguno) configurar_consola "$USUARIO_DETECTADO" ;;
esac

echo
if ((DRY)); then
  info "Simulación terminada: no se escribió nada."
  local_args=()
  for a in "${ARGS_ORIG[@]}"; do
    case "$a" in
      -n|--probar|--dry-run) ;;
      *) local_args+=("$a") ;;
    esac
  done
  echo -n "  Para aplicarlo:   $CMD_BASE"
  if ((${#local_args[@]})); then
    printf ' %q' "${local_args[@]}"
  fi
  printf '\n'
  exit 0
fi

info "Listo. ${USUARIO_DETECTADO} entrará solo desde el próximo arranque."
if [ "$DM" = "ninguno" ]; then
  echo "  Probar ahora: sudo systemctl restart getty@tty1"
else
  echo "  Probar ahora: sudo systemctl restart ${DM}.service   (cerrará la sesión gráfica actual)"
  if ((REINICIAR)); then
    info "Reiniciando ${DM}..."
    systemctl restart "${DM}.service"
    ok "${DM} reiniciado"
  fi
fi
echo "  Revertir:     $CMD_BASE --quitar"
echo "  Ver estado:   $CMD_BASE --estado"
