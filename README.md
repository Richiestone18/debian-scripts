# debian-scripts

Los scripts de este repo ahora tienen su propio repositorio, cada uno por separado:

| Script | Repo |
|---|---|
| autologin-debian | [Richiestone18/autologin-debian](https://github.com/Richiestone18/autologin-debian) |
| limpiar-kernels | [Richiestone18/limpiar-kernels](https://github.com/Richiestone18/limpiar-kernels) |

Los archivos de este repo quedan como redirección: si usas un comando viejo, descarga
la versión actual desde el repo correspondiente y la ejecuta. No se rompe nada.

## Comandos actuales

Autologin, simular:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/autologin-debian/main/autologin-debian.sh | sudo bash -s -- --probar
```

Autologin, aplicar:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/autologin-debian/main/autologin-debian.sh | sudo bash
```

Kernels, ver cuántos hay:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/limpiar-kernels/main/limpiar-kernels.sh | sudo bash -s -- --lista
```

Kernels, simular la limpieza:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/limpiar-kernels/main/limpiar-kernels.sh | sudo bash -s -- --probar
```

Kernels, limpiar conservando 2:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/limpiar-kernels/main/limpiar-kernels.sh | sudo bash -s -- --si
```

## Comandos viejos (siguen funcionando)

Autologin por este repo:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/autologin-debian.sh | sudo bash -s -- --probar
```

Kernels por este repo:

```bash
curl -fsSL https://raw.githubusercontent.com/Richiestone18/debian-scripts/main/limpiar-kernels.sh | sudo bash -s -- --lista
```
