# debian-scripts

Scripts de mantenimiento para Debian (probados en Debian 13 trixie, incluidas
computadoras ARM64) del taller Richiestone.

## autologin-debian.sh

Deja al usuario entrando sin contraseña al iniciar. Detecta solo el gestor de
inicio de sesión, respalda lo que toca y se puede revertir.

| Gestor detectado | Dónde escribe |
|---|---|
| LightDM | `/etc/lightdm/lightdm.conf.d/50-autologin.conf` |
| GDM3 | `AutomaticLoginEnable` / `AutomaticLogin` en `/etc/gdm3/daemon.conf` |
| SDDM | `/etc/sddm.conf.d/autologin.conf` |
| LXDM | `autologin=` en `/etc/lxdm/lxdm.conf` |
| Ly | `auto_login_user` en `/etc/ly/config.ini` |
| greetd | `[initial_session]` en `/etc/greetd/config.toml` |
| Sin gestor gráfico | `getty@tty1` (autologin en consola) |

Respaldos en `/var/backups/autologin-debian/`, registro de cambios en
`/var/lib/autologin-debian/estado`.

### Uso con curl (un solo comando)

Simular primero, sin tocar nada:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash -s -- --probar
```

Aplicar con el usuario que ejecutó sudo:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash
```

Usuario o sesión explícitos:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash -s -- ricardo --sesion mate
```

Ver la configuración actual:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash -s -- --estado
```

Revertir lo aplicado:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash -s -- --quitar
```

### Instalar como comando

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/install-autologin.sh | sudo bash
sudo autologin-debian --probar
```

Después queda en `/usr/local/sbin/autologin-debian`.

### En otra computadora

Si no hay nadie con sesión abierta (o entras por SSH como root), el script usa al
único usuario humano del equipo. Si hay varios, indica cuál:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash -s -- juan --sesion mate
```

- Desde SSH con un sudo que pide contraseña, usa `ssh -t` o entra como root; un
  `ssh host 'curl ... | sudo bash'` sin TTY se queda esperando a sudo.
- Si la PC no tiene internet, copia el archivo y córrelo local:

```bash
scp autologin-debian.sh usuario@pc:/tmp/
ssh -t usuario@pc 'sudo bash /tmp/autologin-debian.sh --probar'
```

- Si no hay `curl` pero sí `wget`:

```bash
wget -qO- https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash -s -- --probar
```

### limpiar-kernels.sh

Cuenta los kernels instalados y quita los viejos con sus headers y dependencias,
sin tocar nunca el kernel en uso y dejando uno de respaldo.

```bash
# solo ver cuántos hay
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh | sudo bash -s -- --lista

# simular la limpieza (conserva 2: el actual y uno anterior)
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh | sudo bash -s -- --probar

# aplicar sin preguntar
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh | sudo bash -s -- --si

# conservar 3 kernels y preguntar antes
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh | sudo bash -s -- --conservar 3
```

Qué hace:

- Lista `linux-image-<versión>-<arch>` con su tamaño en `/boot` y marca el que está
  corriendo.
- Conserva el kernel en uso y los N más nuevos (`--conservar`, por defecto 2).
- Purga imagen, headers propios y headers comunes de cada versión que se va, y
  luego `apt-get autoremove --purge` para kbuild y compiladores huérfanos.
- Antes de borrar muestra la simulación de apt (paquetes y MB que se liberan) y
  pide confirmación salvo con `--si`.
- Marca manual el meta `linux-image-<arch>` para que sigan llegando kernels nuevos.
- En equipos con kernel propio de la imagen (ARM, kernel compilado a mano) avisa y
  no toca nada.

## Notas

- LightDM necesita `autologin-user-timeout=0` y conviene tener al usuario en el
  grupo `nopasswdlogin`; el script lo agrega si el grupo existe.
- El script no reinicia el gestor solo: usa `--reiniciar` si quieres probarlo de
  inmediato (cierra la sesión gráfica abierta).
- Con SDDM, si hay varias sesiones instaladas, indica `--sesion`.
- Sin entorno gráfico configura autologin en tty1; en un servidor eso baja la
  seguridad, úsalo solo en equipos de confianza.
