# debian-scripts

Scripts de mantenimiento para Debian del taller **Richiestone**.
Probados en Debian 13 (trixie), x86_64 y ARM64.

Cada script se ejecuta con `curl` y `sudo` en un solo comando, sin descargar nada a mano.

## Scripts

| Script | Para qué sirve |
|---|---|
| [autologin-debian.sh](#user-content-autologin-debiansh) | que la computadora entre sola, sin pedir contraseña |
| [limpiar-kernels.sh](#user-content-limpiar-kernelssh) | borrar kernels viejos y sus dependencias |

---

## Cómo usar estos scripts

Reglas que aplican a todos los comandos del README:

- Cada bloque es un comando completo: se copia y se pega tal cual.
- `--probar` simula y no cambia nada. Córrelo primero.
- `--si` aplica sin preguntar. Es necesario cuando el script va por `curl`, porque
  ahí no hay terminal para escribir la confirmación.
- Hace falta `curl` e internet. Si no hay `curl`, cambia `curl -fsSL` por
  `wget -qO-` en el mismo comando y funciona igual.
- Por SSH, si `sudo` te pide contraseña, entra con `ssh -t usuario@equipo`; sin
  terminal, `sudo` se queda esperando.
- Para saber tu usuario: `whoami`.

---

## autologin-debian.sh

Deja al usuario entrando sin contraseña al iniciar. Detecta solo el gestor de
inicio de sesión, respalda lo que toca y se puede revertir.

### Ver el gestor y la configuración actual

Muestra el gestor detectado, el usuario, la sesión de escritorio y los archivos
de autologin que existan. No cambia nada.

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash -s -- --estado
```

### Simular el cambio

Enseña el archivo que crearía o modificaría, sin escribirlo.

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash -s -- --probar
```

### Aplicar con el usuario que ejecutó sudo

Es el caso normal cuando entras a la PC con tu propio usuario.

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash
```

### Aplicar con un usuario específico

Cambia `NOMBRE_USUARIO` por el usuario real, por ejemplo `ricardo`.

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash -s -- NOMBRE_USUARIO
```

### Aplicar con usuario y sesión específicos

Úsalo cuando hay varias sesiones instaladas (MATE, XFCE, Plasma...).
Puedes ver las disponibles con `ls /usr/share/xsessions`.

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash -s -- NOMBRE_USUARIO --sesion mate
```

### Aplicar y reiniciar el gestor de una vez

Hace efecto inmediato, sin reiniciar la computadora. Cierra la sesión gráfica que
esté abierta en ese momento.

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash -s -- NOMBRE_USUARIO --reiniciar
```

### Revertir todo lo aplicado

Restaura los archivos originales desde el respaldo y borra lo que el script creó.

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash -s -- --quitar
```

### Instalar como comando

Baja el script una sola vez y lo deja en `/usr/local/sbin/autologin-debian`.

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/install-autologin.sh | sudo bash
```

Ya instalado, estos son los comandos:

```bash
sudo autologin-debian --probar
```

```bash
sudo autologin-debian
```

```bash
sudo autologin-debian --estado
```

```bash
sudo autologin-debian --quitar
```

### Qué gestores detecta y dónde escribe

| Gestor | Archivo que toca |
|---|---|
| LightDM | `/etc/lightdm/lightdm.conf.d/50-autologin.conf` |
| GDM3 | `AutomaticLoginEnable` y `AutomaticLogin` en `/etc/gdm3/daemon.conf` |
| SDDM | `/etc/sddm.conf.d/autologin.conf` |
| LXDM | `autologin=` en `/etc/lxdm/lxdm.conf` |
| Ly | `auto_login_user` en `/etc/ly/config.ini` |
| greetd | `[initial_session]` en `/etc/greetd/config.toml` |
| Sin gestor gráfico | autologin en la consola (tty1) |

Respaldos en `/var/backups/autologin-debian/`. Registro de cambios en
`/var/lib/autologin-debian/estado`.

### Notas

- LightDM necesita `autologin-user-timeout=0`; el script lo pone. Si existe el
  grupo `nopasswdlogin`, agrega al usuario.
- Si hay varias sesiones y no indicas `--sesion` con SDDM, usa la última recordada.
- Cuando no hay ningún gestor gráfico, configura autologin en tty1. En un servidor
  eso baja la seguridad: úsalo solo en equipos de confianza.
- Si hay varios usuarios humanos y no pasas el nombre, el script se detiene y te
  dice cuáles son, en vez de adivinar.

---

## limpiar-kernels.sh

Cuenta los kernels instalados y quita los viejos con sus headers y dependencias.
Nunca toca el kernel que está corriendo y deja uno de respaldo.

### Ver cuántos kernels hay

Lista las versiones instaladas, su tamaño en `/boot` y cuál está en uso.
No borra nada.

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh | sudo bash -s -- --lista
```

### Simular la limpieza

Muestra qué kernels se quedarían, qué paquetes se purgarían y cuánto espacio se
liberaría. No borra nada.

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh | sudo bash -s -- --probar
```

### Aplicar sin preguntar

Quita los kernels viejos conservando 2: el que está en uso y uno anterior.
Es el modo para usar por `curl`.

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh | sudo bash -s -- --si
```

### Aplicar preguntando antes

Solo funciona con el script en disco (no por `curl`). Pide escribir `SI`.

```bash
sudo bash limpiar-kernels.sh
```

### Conservar más kernels

Primero simula con el número que quieras:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh | sudo bash -s -- --conservar 3 --probar
```

Si te parece bien, aplica con el mismo número:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh | sudo bash -s -- --conservar 3 --si
```

### Instalar como comando

Deja el script en `/usr/local/sbin/limpiar-kernels`.

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/install-limpiar-kernels.sh | sudo bash
```

Ya instalado, estos son los comandos:

```bash
sudo limpiar-kernels --lista
```

```bash
sudo limpiar-kernels --probar
```

```bash
sudo limpiar-kernels --si
```

```bash
sudo limpiar-kernels --conservar 3 --probar
```

### Qué conserva y qué borra

Conserva siempre el kernel en uso y los más nuevos hasta llegar a N
(`--conservar`, por defecto 2). De cada versión que sale purga:

- `linux-image-<versión>-<arch>`
- `linux-headers-<versión>-<arch>`
- `linux-headers-<base>-common`

Al final corre `apt-get autoremove --purge` para llevarse `linux-kbuild` y los
compiladores que ya no se necesitan. También marca manual el meta
`linux-image-<arch>` para que sigan llegando kernels nuevos.

### Notas

- Antes de borrar muestra la simulación de apt con los MB que se liberan.
- Después corre `update-grub` y te enseña el espacio libre en `/boot` y en `/`.
- En equipos con kernel propio de la imagen (ARM, kernel compilado a mano) avisa
  que no hay kernels versionados y no toca nada. En esta Orange Pi, por ejemplo,
  el kernel es `linux-image-next-sun60iw2` y `/boot/uImage`.
- Si tienes módulos de terceros (DKMS), conservar un kernel anterior te salva si
  el nuevo falla.

---

## Problemas comunes

### `sudo: a terminal is required to read the password`

Entra por SSH con `ssh -t usuario@equipo`, o hazlo como root.

### `sin terminal para confirmar; vuelve a correrlo con --si`

Es el aviso de `limpiar-kernels` cuando va por `curl`. Agrega `--si` al final.

### `curl: command not found`

Usa `wget`:

```bash
wget -qO- https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh | sudo bash -s -- --probar
```

### El autologin no se ve al reiniciar

Revisa que el gestor esté habilitado (`systemctl is-enabled lightdm`) y que el
archivo que muestra `--estado` tenga el usuario correcto. Con `--reiniciar` se
prueba sin apagar la computadora.

### Quiero revisar antes de ejecutar

Descarga el archivo y léelo:

```bash
curl -fsSLO https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh
```
