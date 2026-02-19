# Skill: usage-audit

Registra y audita el uso de tokens (OpenAI vs Qwen/Ollama) para OpenClaw.

## Instalación

Copiar el skill en la VM (o sincronizar `shareFolder`):

```bash
# En la VM, si shareFolder está en ~/shareFolder:
mkdir -p ~/.openclaw/skills
cp -r ~/shareFolder/skills/usage-audit ~/.openclaw/skills/
```

O desde el host (scp):

```bash
scp -P 2222 -r shareFolder/skills/usage-audit clawbot@127.0.0.1:~/.openclaw/skills/
```

## Uso

Desde el chat (WhatsApp/TUI), di por ejemplo:

- "Auditar tokens"
- "Uso de tokens"
- "Reporte de uso"

El agente ejecutará:

```bash
cd ~/.openclaw/skills/usage-audit && node scripts/audit.js
```

Manual en la VM:

```bash
cd ~/.openclaw/skills/usage-audit
node scripts/audit.js                 # reporte + añade línea al registro
node scripts/audit.js --report-only   # solo reporte
node scripts/audit.js --savings       # reporte + estimación de ahorro (tokens locales vs coste OpenAI)
node scripts/audit.js --tail 20       # ver últimas 20 entradas del registro
```

Con `--savings` el script parsea la salida de `openclaw status --usage`, suma los tokens de las sub-sesiones (subagentes que usan Qwen/local) y muestra un coste equivalente en OpenAI y el ahorro (esas tareas = 0€ en la nube).

## Registro

Cada ejecución (salvo `--report-only`) añade una línea a:

`~/.openclaw/usage-audit.jsonl`

Cada línea es un JSON con: `ts`, `statusOutput`, `logDir`, `logLinesScanned`, `usageLikeCount`.

## Requisitos

- Node.js
- OpenClaw instalado (`openclaw status --usage` en el PATH)
