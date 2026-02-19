# Workspace de OpenClaw: carpetas por proyecto y acceso desde Windows

Guía para la organización del código que genera OpenClaw y cómo acceder a él desde Windows (fuera de la VM).

## Estructura del workspace

- **Raíz:** `~/.openclaw/workspace` (en la VM).
- **Un proyecto por carpeta:** cada proyecto que el agente crea va en su propia subcarpeta, por ejemplo:
  - `~/.openclaw/workspace/landing-ventas/`
  - `~/.openclaw/workspace/app-tareas/`
  - `~/.openclaw/workspace/landing-ventas-2026-02-19/` (si se quiere evitar sobrescribir)

El nombre de la carpeta se deriva del pedido del usuario (minúsculas, guiones, sin espacios). Así puedes tener varios proyectos sin que se mezclen.

## Acceder al código desde Windows

### Opción 1: Cursor con Remote-SSH (recomendado para editar)

1. En Cursor/VS Code, instala la extensión **Remote - SSH**.
2. Conecta a la VM: `clawbot@127.0.0.1` (puerto 2222, o la IP que uses).
3. Abre la carpeta en la VM:
   - **Todos los proyectos:** `~/.openclaw/workspace`
   - **Un proyecto:** `~/.openclaw/workspace/nombre-proyecto`

Puedes editar, ejecutar terminal y ver el código directamente en la VM.

### Opción 2: Copiar una carpeta a Windows (SCP)

Para bajar un proyecto concreto a tu PC (por ejemplo a `C:\code\proyectos`):

**PowerShell (desde tu PC):**
```powershell
scp -P 2222 -r clawbot@127.0.0.1:~/.openclaw/workspace/landing-ventas C:\code\proyectos\
```

Sustituye `landing-ventas` por el nombre de la carpeta del proyecto y `C:\code\proyectos` por la ruta que quieras en Windows.

### Opción 3: Montar la carpeta de la VM como unidad en Windows (SSHFS)

Para ver la VM como un disco más en el Explorador de Windows:

1. Instala **WinFsp** y **SSHFS-Win** (o **rclone** con backend SFTP).
2. Monta la carpeta remota, por ejemplo:
   - Con **rclone:** configura un remote `sftp://clawbot@127.0.0.1:2222` y monta `~/.openclaw/workspace` en una letra de unidad (ej. `Z:`).

Así accedes a `Z:\landing-ventas` como si fuera una carpeta local.

## Ver la app en el navegador (desde Windows)

La app corre dentro de la VM (p. ej. en `localhost:3000` dentro de la VM). Para abrirla en tu navegador de Windows hace falta llevar el puerto a tu PC.

### Si ya tienes port forwarding (VM creada con create-vm.ps1 o similar)

En la configuración de la VM suele estar 3000:3000, 5173:5173, etc. Desde Windows abre:

- http://localhost:3000 (React, Create React App, Next.js)
- http://localhost:5173 (Vite)

### Si no tienes port forwarding: túnel SSH

En una terminal de Windows (PowerShell o Cmd):

```powershell
ssh -L 3000:localhost:3000 clawbot@127.0.0.1 -p 2222
```

Deja esa sesión abierta. En el navegador de Windows abre: http://localhost:3000

(Para Vite usa `-L 5173:localhost:5173` y abre http://localhost:5173.)

## Resumen

| Objetivo              | Método recomendado                          |
|-----------------------|---------------------------------------------|
| Editar código         | Cursor Remote-SSH → `~/.openclaw/workspace` |
| Bajar un proyecto     | `scp -P 2222 -r clawbot@...:workspace/PROYECTO C:\ruta` |
| Ver como disco Windows| SSHFS / rclone montando `workspace`         |
| Ver la app en browser | Port forwarding o túnel SSH al puerto del servidor |
