---
name: usage-audit
description: Registrar y auditar uso de tokens (OpenAI vs Qwen/Ollama). Ejecuta openclaw status --usage, parsea logs y escribe un registro en JSONL.
homepage: https://docs.openclaw.ai/concepts/usage-tracking
user-invocable: true
disable-model-invocation: false
triggers:
  - auditar tokens
  - uso de tokens
  - token usage
  - usage report
  - reporte de uso
  - cuántos tokens
metadata:
  clawdbot:
    emoji: "📊"
    requires:
      bins: [node]
---

# Usage Audit / Auditoría de tokens

Registra y muestra un reporte de uso de tokens por proveedor (OpenAI, Ollama/Qwen).

## Comandos

### Reporte actual y registro
```bash
node {baseDir}/scripts/audit.js
```

### Solo reporte (no escribe en el registro)
```bash
node {baseDir}/scripts/audit.js --report-only
```

### Ver últimas entradas del registro
```bash
node {baseDir}/scripts/audit.js --tail 20
```

## Dónde se guarda el registro

- `~/.openclaw/usage-audit.jsonl` — una línea JSON por cada ejecución del script (timestamp, resumen de status, resumen de logs).

## Qué hace el script

- Ejecuta `openclaw status --usage` y muestra la salida.
- Busca logs de OpenClaw en `/tmp/openclaw/` o en la ruta configurada y extrae líneas que mencionen uso/tokens.
- Añade una línea al archivo de auditoría con la fecha y un resumen.
- No envía datos a ningún servidor externo; todo es local.

## Ejemplo de uso

**Usuario:** "Auditar tokens" / "¿Cuántos tokens hemos usado?"  
**Acción:** Ejecutar `node scripts/audit.js` y responder con el reporte.
