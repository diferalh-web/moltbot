# Configurar OpenClaw para pipeline de desarrollo (OpenAI + Qwen)

Guía para dejar OpenClaw listo como agente de desarrollo: **OpenAI** como cerebro (si ya lo usas, no se toca) y **Qwen** (Ollama) para desarrollo, debug y pruebas vía subagentes.

**Si ya tienes OpenAI funcionando** (p. ej. el chat muestra `openai/gpt-5.1-codex`), el script **no modificará** esa configuración; solo añadirá Ollama/Qwen para que los subagentes usen Qwen.

## Requisitos

- **VM** con OpenClaw instalado y gateway accesible.
- **OpenAI** ya configurado y respondiendo en el chat (o configurar API key después).
- **Host** con Docker y contenedor **ollama-qwen** (puerto 11437) accesible desde la VM.
- Modelo **qwen2.5-coder:14b-instruct** en ollama-qwen:
  ```bash
  docker exec ollama-qwen ollama pull qwen2.5-coder:14b-instruct
  ```

## Pasos de configuración

### 1. Ejecutar el script en la VM

Desde el repo (en la VM, con shareFolder ya copiado):

```bash
cd ~/shareFolder
chmod +x configurar-openclaw-desarrollo-openai-qwen.sh
bash configurar-openclaw-desarrollo-openai-qwen.sh
```

Con IP del host explícita (si no usas VirtualBox NAT o tienes otra red):

```bash
# VirtualBox NAT (host visto desde VM):
bash configurar-openclaw-desarrollo-openai-qwen.sh 10.0.2.2

# Red bridged (reemplaza por la IP de tu PC):
bash configurar-openclaw-desarrollo-openai-qwen.sh 192.168.1.100
```

El script:

- Fusiona la plantilla de desarrollo (herramientas, browser, timeout).
- **No modifica** el provider OpenAI ni el modelo principal si ya existen.
- Añade o actualiza el provider **Ollama** con Qwen y establece **subagentes** = `ollama/qwen2.5-coder:14b-instruct`.
- En `auth-profiles.json`: actualiza `ollama`; solo añade `openai` si no existía.

### 2. Reiniciar el gateway

```bash
openclaw gateway stop
openclaw gateway
```

### 3. (Opcional) Configurar OpenAI si aún no funciona

Si el chat no usaba OpenAI y quieres que el cerebro sea OpenAI, en la VM:

```bash
export OPENAI_API_KEY='sk-...'
# Opcional: echo 'export OPENAI_API_KEY="sk-..."' >> ~/.bashrc && source ~/.bashrc
```

O edita `~/.openclaw/agents/main/agent/auth-profiles.json` y añade la entrada `"openai": { "apiKey": "sk-..." }`. Luego reinicia el gateway.

## Cómo revisar si la API key de OpenAI está configurada

- **En el chat:** Si al preguntar "¿Qué modelo usas?" responde algo como `openai/gpt-5.1-codex`, OpenAI ya está configurado y la clave se está usando.
- **Variable de entorno:** `echo $OPENAI_API_KEY` (en el shell donde corre el gateway).
- **Auth:** `cat ~/.openclaw/agents/main/agent/auth-profiles.json` y comprueba si existe la entrada `"openai"` con `"apiKey"`.

## Verificación

En la VM:

```bash
openclaw doctor
openclaw models list
```

Debe aparecer:

- **Modelo primario:** el que ya tenías (p. ej. `openai/gpt-5.1-codex`).
- **Modelos disponibles:** ese mismo y `ollama/qwen2.5-coder:14b-instruct`.

En una conversación, el agente principal sigue usando tu modelo actual; al crear subagentes (p. ej. "crea un proyecto landing"), usará Qwen.

## Probar el flujo de creación de proyectos

### 1. Comprobaciones previas (en la VM)

```bash
# Modelos: debe aparecer tu modelo OpenAI y ollama/qwen2.5-coder:14b-instruct
openclaw models list

# Workspace y plantillas (AGENTS.md con la sección "Pipeline de desarrollo")
ls -la ~/.openclaw/workspace/
head -80 ~/.openclaw/workspace/AGENTS.md   # debe contener "Pipeline de desarrollo (proyectos desde cero)"

# Gateway en marcha (en otra terminal)
openclaw gateway
```

Opcional: Chrome para pruebas UI: `which google-chrome-stable` o instalar con `install-browser-deps.sh`.

### 2. Dónde enviar el mensaje

- **WhatsApp:** al número/canal conectado al gateway (el que usas normalmente).
- **TUI (terminal):** si corres `openclaw gateway` en modo TUI, escribe en la misma conversación que tenga el agente main.

Asegúrate de estar en la **misma conversación/sesión** donde el agente usa el workspace de desarrollo (p. ej. sesión main con el número de WhatsApp correcto).

### 3. Frases para probar el flujo

Empieza por algo corto para ver que el cerebro y el subagente reaccionan:

- *"Crea un proyecto ejemplo: landing page de una sola página para ventas de un producto."*
- *"Quiero un proyecto nuevo: landing estática que diga 'Bienvenido' y un botón."*

Si eso avanza (ves que responde, spawnea subagente o escribe código), prueba algo un poco más grande:

- *"Crea un proyecto de desarrollo: landing para ventas con sección hero, características y contacto."*

El agente debería (según AGENTS.md):

1. Generar un prompt inicial y una especificación (plan + stack).
2. Llamar a **sessions_spawn** con la tarea de implementar en `~/.openclaw/workspace` y modelo Qwen.
3. Cuando el subagente termine, revisar el resultado y, si hace falta, usar **browser** para probar en localhost o spawnear otro subagente de debug.

### 4. Qué esperar

- **Primera respuesta:** texto del cerebro (OpenAI) con el plan o la spec, y en algún momento la creación de un subagente (en TUI puede verse algo como "subagent spawned" o el resultado cuando termine).
- **Segunda respuesta o continuación:** resultado del subagente (código creado, errores, etc.) y luego revisión del cerebro (y, si aplica, pruebas con browser o más iteraciones).
- **Al final:** mensaje tipo "Listo: ..." con resumen y cómo ver el código (`~/.openclaw/workspace`) y la app (localhost con port forwarding).

Puede tardar varios minutos (especialmente la primera vez: crear proyecto, npm install, levantar servidor, browser).

### 5. Dónde revisar si algo falla

- **Código generado:** `ls -la ~/.openclaw/workspace/` y abrir los archivos; el subagente escribe ahí.
- **Logs del gateway:** en la terminal donde corre `openclaw gateway` (errores de modelo, timeout, tools).
- **Si no spawnea subagente:** revisa que en el pie de la conversación el modelo sea OpenAI y que `agents.defaults.subagents.model` en `openclaw.json` sea `ollama/qwen2.5-coder:14b-instruct`.
- **Si el subagente no tiene herramientas:** que el workspace tenga TOOLS.md con la sección de `sessions_spawn`; que `openclaw.json` tenga `tools` y `group:sessions` (el script de configuración ya lo deja).
- **Browser (pruebas UI):** si falla "Failed to start Chrome", instala dependencias con `install-browser-deps.sh` y revisa `browser.executablePath` en `openclaw.json`.

### 6. Prueba mínima sin subagente (opcional)

Para comprobar solo que el cerebro planifica y escribe algo, puedes pedir:

- *"Planifica y escribe la especificación técnica para una landing de ventas; no implementes todavía."*

Así verificas que OpenAI genera la spec sin depender del subagente ni del browser.

## Solución de problemas

### No se puede conectar a Ollama desde la VM

- Comprueba que el contenedor `ollama-qwen` esté en marcha en el host: `docker ps`.
- Desde la VM: `curl -s http://HOST_IP:11437/api/tags`. Si usas VirtualBox NAT, HOST_IP suele ser `10.0.2.2`.
- Si usas red bridged, usa la IP de tu PC en la LAN y asegura que el firewall del host permita el puerto 11437.

### OpenAI devuelve 401 o "invalid API key"

- Si antes funcionaba (p. ej. openai/gpt-5.1-codex), la clave puede estar en `openclaw.json` o en el entorno del proceso que inicia el gateway; no la sobrescribas.
- Si acabas de configurar: exporta `OPENAI_API_KEY` o añade `openai` con `apiKey` en `~/.openclaw/agents/main/agent/auth-profiles.json`.
- Verifica que la clave sea correcta y tenga saldo en [platform.openai.com](https://platform.openai.com).

### Error «model not allowed» al spawnear subagente

OpenClaw usa **agents.defaults.models** como allowlist: si está definido, **solo** los modelos listados ahí pueden usarse (incluido el modelo del subagente). Si el modelo Qwen no está en esa lista, el gateway rechaza el spawn con *"model not allowed"* y el desarrollo lo hace el modelo principal (OpenAI) en lugar de Qwen.

**Solución:**

1. **Re-ejecutar el script de configuración** (recomendado): el script actualizado añade el modelo de subagentes a la allowlist.
   ```bash
   cd ~/shareFolder
   bash configurar-openclaw-desarrollo-openai-qwen.sh [HOST_IP]
   openclaw gateway stop && openclaw gateway
   ```
2. **O editar a mano** `~/.openclaw/openclaw.json`: dentro de `agents.defaults` añade o completa `models` para incluir el modelo de subagentes (y el principal si hace falta), por ejemplo:
   ```json
   "models": {
     "openai/gpt-5.1-codex": { "alias": "Principal" },
     "ollama/qwen2.5:7b": { "alias": "Qwen (subagentes dev/debug)" }
   }
   ```
   El ID debe coincidir exactamente con el que usas en `agents.defaults.subagents.model` y con lo que muestra `openclaw models list` (p. ej. `ollama/qwen2.5:7b` o `ollama/qwen2.5-coder:14b-instruct`).

Tras cambiar la config, **reinicia el gateway** (`openclaw gateway stop` y luego `openclaw gateway`). Si antes ya habías visto "model not allowed" en esa conversación, OpenClaw puede haber bloqueado ese modelo para la sesión actual: en ese caso **abre una conversación nueva** (otro hilo o nuevo chat) y vuelve a pedir "crea un proyecto...". Verifica con una tarea que spawnee subagente (p. ej. "crea un proyecto landing") y en logs o `/subagents log` que el subagente use Qwen.

### Los subagentes no usan Qwen / ollama aparece "missing"

Para dejar Ollama (puerto 11437) y el modelo de subagentes en un solo paso, en la VM:

```bash
cd ~/shareFolder
python3 actualizar-ollama-qwen-openclaw.py 10.0.2.2
openclaw models list
```

(Otras IP: `python3 actualizar-ollama-qwen-openclaw.py 192.168.1.100`). Luego reinicia el gateway si hace falta.

- Comprueba en `~/.openclaw/openclaw.json` que exista `agents.defaults.subagents.model` con valor `ollama/qwen2.5-coder:14b-instruct` (o `ollama/qwen2.5:7b` si usas 7b por RAM).
- **Que el mismo modelo esté en** `agents.defaults.models` (allowlist), si no verás "model not allowed".
- Si en el flujo se pasa otro `model` en `sessions_spawn`, ese valor tendrá prioridad; revisa AGENTS.md/TOOLS.md para no sobrescribir por error.

### "models.providers.openai.baseUrl: expected string, received undefined"

OpenClaw 2026 exige que el provider `openai` tenga `baseUrl`. En la VM ejecuta:

```bash
python3 -c "
import json, os
p = os.path.expanduser('~/.openclaw/openclaw.json')
with open(p) as f: c = json.load(f)
prov = c.get('models', {}).get('providers', {}).get('openai', {})
if prov and not prov.get('baseUrl') and not prov.get('baseURL'):
    prov['baseUrl'] = 'https://api.openai.com/v1'
    with open(p, 'w') as f: json.dump(c, f, indent=2)
    print('baseUrl añadido a openai')
else:
    print('openai ya tiene baseUrl o no existe')
"
```

Luego: `openclaw gateway`.

### openclaw.json inválido tras el script

- Restaura el backup en `~/.openclaw/backup/` y vuelve a ejecutar el script.
- Valida el JSON: `python3 -m json.tool ~/.openclaw/openclaw.json > /dev/null`.

## Auditoría: tokens (OpenAI vs Qwen) y flujo

### Tokens por proveedor

- **En el chat (TUI):** escribe `/usage tokens` o `/usage cost` para ver uso de la sesión actual (input/output tokens y coste estimado). `/status` muestra modelo activo, contexto y tokens de la última respuesta.
- **CLI:** `openclaw status --usage` muestra desglose por proveedor (OpenAI vs Ollama) cuando está soportado.
- **Pie de conversación:** en la TUI suele aparecer algo como `tokens 34k/400k`; eso es contexto de la sesión, no desglose OpenAI/Qwen.
- **Logs:** OpenClaw escribe logs en archivo (por defecto en `/tmp/openclaw/` o el path en `openclaw.json`). Cada respuesta puede incluir `responseUsage` (input/output tokens). Para ver solo líneas con uso:
  ```bash
  grep -i usage /tmp/openclaw/openclaw-*.log 2>/dev/null | tail -50
  ```
  O revisar la variable de entorno/campo de configuración que define la ruta de logs (ver [OpenClaw Logging](https://docs.openclaw.ai/logging)).
- **OpenAI:** el uso facturado se ve en [platform.openai.com/usage](https://platform.openai.com/usage). Ahí verás solo tokens de llamadas a la API de OpenAI (cerebro).
- **Qwen (local):** no hay facturación; para ver “uso” puedes revisar logs de Ollama en el host (`docker logs ollama-qwen`) o los logs de OpenClaw cuando el subagente responde (ahí suele aparecer el modelo usado y a veces tokens).

### Comprobar que el flujo es el definido (cerebro OpenAI, subagentes Qwen)

1. **Logs con más detalle:** arranca el gateway con nivel debug para ver herramientas y modelos:
   ```bash
   OPENCLAW_LOG_LEVEL=debug openclaw gateway
   ```
   En los logs busca: llamadas a `sessions_spawn`, el modelo asignado al subagente (`ollama/qwen2.5:7b` o el que tengas), y respuestas del subagente.

2. **En el chat (TUI):** durante o después de un flujo de creación:
   - `/subagents list` — lista subagentes recientes.
   - `/subagents log [N]` — muestra el log de las últimas ejecuciones de subagentes (modelo, tarea, resultado). Ahí puedes verificar que el subagente usó Qwen y no OpenAI.

3. **Qué deberías ver si el flujo es correcto:**
   - Primera respuesta: generada por el modelo por defecto (OpenAI); en el pie de la conversación: `openai/gpt-5.1-codex`.
   - Al spawnear subagente: en logs o en TUI aparece la creación de una sesión tipo `agent::subagent:...` y el modelo del subagente (`ollama/qwen2.5:7b`).
   - Cuando el subagente termina: su respuesta llega al hilo; en `/subagents log` esa ejecución debe aparecer con modelo Ollama/Qwen.

4. **Resumen:** para auditar tokens, usa `/usage` y la consola de OpenAI; para auditar que el flujo es el definido, usa `OPENCLAW_LOG_LEVEL=debug`, `/subagents log` y revisar que las sesiones de subagente usen el modelo Qwen configurado.

### Skill de auditoría (registro en JSONL)

El proyecto incluye un skill **usage-audit** que el agente puede ejecutar cuando pidas "auditar tokens" o "reporte de uso":

- **Ubicación:** `shareFolder/skills/usage-audit/`
- **Script:** `scripts/audit.js` — ejecuta `openclaw status --usage`, revisa logs de OpenClaw y escribe una línea en `~/.openclaw/usage-audit.jsonl` por cada ejecución.
- **Instalación en la VM:** copiar a `~/.openclaw/skills/usage-audit` (o sincronizar shareFolder). En el chat, di "auditar tokens" y el agente debe invocar el script con `exec`.
- **Uso manual:** `cd ~/.openclaw/skills/usage-audit && node scripts/audit.js` (o `--report-only`, `--tail 20`).

Ver `shareFolder/skills/usage-audit/README.md` para detalles.

### Cuantificar ahorro al usar modelos locales (Qwen para dev/debug/test)

El pipeline está pensado para que **solo el cerebro** (plan, spec, revisión) use OpenAI y **desarrollo, debug y pruebas** usen Qwen local. Así reduces tokens facturados y puedes estimar el ahorro.

**Fórmula aproximada:**

- **Tokens “evitados”:** son los que se usan en **subagentes** (sesiones que usan `ollama/qwen2.5:7b` o el modelo local configurado). Esos tokens no se envían a OpenAI.
- **Coste evitado (OpenAI):** si esos mismos tokens se hubieran enviado a OpenAI, el coste dependería del modelo (p. ej. gpt-4o o gpt-5.1-codex). Ejemplo orientativo (revisa precios actuales en [OpenAI Pricing](https://openai.com/api/pricing/)):
  - Input: ~\$2.50 / 1M tokens (gpt-4o mini) a ~\$15 / 1M (modelos más capaces).
  - Output: ~\$10 / 1M a ~\$60 / 1M.
  - Ahorro = (tokens_subagentes_input / 1e6 × precio_input) + (tokens_subagentes_output / 1e6 × precio_output). Con Qwen local, coste = \$0.

**Dónde sacar los números:**

1. **openclaw status --usage:** desglose por sesión; identifica sesiones de subagente (modelo local) y tokens de cada una.
2. **Skill usage-audit:** `node scripts/audit.js` (y opción `--savings` si está implementada) para un resumen y estimación de ahorro.
3. **OpenAI Usage:** en [platform.openai.com/usage](https://platform.openai.com/usage) ves solo lo facturado (cerebro). Si antes hacías todo con OpenAI y ahora solo el cerebro, la diferencia en la factura es tu ahorro real.

**Ejemplo de mensaje para el agente:** *"¿Cuánto ahorramos usando Qwen para desarrollo? Dame un resumen de tokens por sesión y un estimado de coste evitado."* El agente puede ejecutar el skill de auditoría y, si tiene `--savings`, devolverte la estimación.

## Referencias

- Pipeline y flujo: ver plan "OpenClaw Dev Pipeline OpenAI Qwen" y [shareFolder/AGENTS-desarrollo.md.template](shareFolder/AGENTS-desarrollo.md.template) (sección Pipeline de desarrollo).
- **Workspace por carpetas y acceso desde Windows:** [docs/OPENCLAW_WORKSPACE_ACCESO_WINDOWS.md](OPENCLAW_WORKSPACE_ACCESO_WINDOWS.md).
- Modelos recomendados: [docs/MODELOS_RECOMENDADOS_OPENCLAW.md](MODELOS_RECOMENDADOS_OPENCLAW.md).
- Agente de desarrollo: [docs/AGENTE_DESARROLLO_OPENCLAW.md](AGENTE_DESARROLLO_OPENCLAW.md).
