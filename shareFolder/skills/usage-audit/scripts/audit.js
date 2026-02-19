#!/usr/bin/env node
/**
 * Usage Audit - Registra y audita uso de tokens (OpenAI vs Ollama/Qwen).
 * Uso: node audit.js [--report-only] [--tail N] [--savings]
 */

const fs = require('fs');
const path = require('path');
const { execSync, spawnSync } = require('child_process');

const OPENCLAW_HOME = process.env.OPENCLAW_HOME || path.join(process.env.HOME || process.env.USERPROFILE || '', '.openclaw');
const AUDIT_FILE = path.join(OPENCLAW_HOME, 'usage-audit.jsonl');
const DEFAULT_LOG_DIR = '/tmp/openclaw';

function getOpenClawConfig() {
  const cfgPath = path.join(OPENCLAW_HOME, 'openclaw.json');
  if (!fs.existsSync(cfgPath)) return {};
  try {
    return JSON.parse(fs.readFileSync(cfgPath, 'utf8'));
  } catch (e) {
    return {};
  }
}

function runStatusUsage() {
  try {
    const out = execSync('openclaw status --usage 2>&1', { encoding: 'utf8', maxBuffer: 1024 * 1024 });
    return { ok: true, output: out };
  } catch (e) {
    return { ok: false, output: (e.stdout || '') + (e.stderr || e.message || '') };
  }
}

function getLogDir(config) {
  const logCfg = config.logging || {};
  const filePath = logCfg.file || '';
  if (filePath) {
    const dir = path.dirname(filePath);
    if (dir && dir !== '.') return dir;
  }
  return DEFAULT_LOG_DIR;
}

function readRecentLogs(logDir, maxLines = 500) {
  const summary = { lines: 0, usageLike: [], tokens: [], models: [] };
  if (!fs.existsSync(logDir)) return summary;
  const files = fs.readdirSync(logDir).filter(f => f.startsWith('openclaw-') && f.endsWith('.log')).sort().reverse();
  const reUsage = /token|usage|input_tokens|output_tokens|responseUsage|provider|model/i;
  const reTokens = /(?:input_tokens|output_tokens|prompt_tokens|total_tokens)["']?\s*[:=]\s*(\d+)/gi;
  let totalLines = 0;
  for (const f of files) {
    if (totalLines >= maxLines) break;
    const fp = path.join(logDir, f);
    let content;
    try {
      content = fs.readFileSync(fp, 'utf8');
    } catch (e) {
      continue;
    }
    const lines = content.split('\n');
    for (let i = lines.length - 1; i >= 0 && totalLines < maxLines; i--) {
      totalLines++;
      const line = lines[i];
      if (reUsage.test(line)) {
        summary.usageLike.push(line.slice(0, 200));
        const m = line.match(/(\d+)\s*(?:tokens?|input|output)/gi);
        if (m) summary.tokens.push(...m);
      }
    }
  }
  summary.lines = totalLines;
  return summary;
}

function appendAuditEntry(entry) {
  try {
    fs.mkdirSync(path.dirname(AUDIT_FILE), { recursive: true });
    fs.appendFileSync(AUDIT_FILE, JSON.stringify(entry) + '\n', 'utf8');
  } catch (e) {
    console.error('No se pudo escribir el registro:', e.message);
  }
}

function tailAudit(n) {
  if (!fs.existsSync(AUDIT_FILE)) {
    console.log('Aún no hay entradas en el registro.');
    return;
  }
  const lines = fs.readFileSync(AUDIT_FILE, 'utf8').trim().split('\n').filter(Boolean);
  const last = lines.slice(-n);
  last.forEach(l => {
    try {
      const o = JSON.parse(l);
      console.log(JSON.stringify(o, null, 2));
    } catch (e) {
      console.log(l);
    }
  });
}

/** Parsea output de "openclaw status --usage" para extraer tokens por sesión principal y sub-sesiones (subagentes). */
function parseUsageOutput(output) {
  const main = { tokens: 0 };
  const subagent = { tokens: 0, count: 0 };
  const subagentOpenAI = { tokens: 0, count: 0 };
  if (!output) return { main, subagent, subagentOpenAI };
  // Sesión principal: línea con "agent:main:main" (sin "subagent"); tabla usa | o │
  const mainLineRegex = /agent:main:main\s+[\|\u2502][^\n]+/g;
  let mainLine;
  while ((mainLine = mainLineRegex.exec(output)) !== null) {
    const tokenMatch = mainLine[0].match(/(\d+(?:\.\d+)?)\s*k?\s*\/\s*\d+k?/i);
    if (tokenMatch) main.tokens = Math.round(parseFloat(tokenMatch[1]) * (tokenMatch[0].toLowerCase().includes('k') ? 1000 : 1));
  }
  // Formato tabla: líneas con "agent:main:subagent:" y columnas | Model | Tokens |
  const subagentLineRegex = /agent:main:subagent:[^\n]+/g;
  let line;
  while ((line = subagentLineRegex.exec(output)) !== null) {
    const fullLine = line[0];
    const tokenMatch = fullLine.match(/(\d+(?:\.\d+)?)\s*k?\s*\/\s*\d+k?/i) || fullLine.match(/(\d+(?:\.\d+)?)\s*k(?=\/|\)|\s|$)/i);
    const tokens = tokenMatch ? Math.round(parseFloat(tokenMatch[1]) * (tokenMatch[0].toLowerCase().includes('k') ? 1000 : 1)) : 0;
    const isLocal = /\ollama\/|qwen|7b|14b/i.test(fullLine);
    if (isLocal) {
      subagent.tokens += tokens;
      subagent.count += 1;
    } else {
      subagentOpenAI.tokens += tokens;
      subagentOpenAI.count += 1;
    }
  }
  // Formato antiguo: "Sesión principal ... 41k tokens" / "Sub-sesión ... ~8.9k tokens"
  const mainMatch = output.match(/Sesión principal[^:]*:\s*~?(\d+(?:\.\d+)?)\s*k?\s*tokens/i);
  if (mainMatch) main.tokens = Math.round(parseFloat(mainMatch[1]) * (mainMatch[0].toLowerCase().includes('k') ? 1000 : 1));
  const subRegex = /Sub-sesión[^:]*:\s*~?(\d+(?:\.\d+)?)\s*k?\s*tokens/gi;
  let m;
  while ((m = subRegex.exec(output)) !== null) {
    const k = m[0].toLowerCase().includes('k');
    subagent.tokens += Math.round(parseFloat(m[1]) * (k ? 1000 : 1));
    subagent.count += 1;
  }
  return { main, subagent, subagentOpenAI };
}

/** Estima coste en USD (input+output). Precios por 1M tokens (orientativos). */
function estimateCost(tokens, pricePer1MInput = 2.5, pricePer1MOutput = 10) {
  if (!tokens || tokens <= 0) return 0;
  const inputTokens = Math.round(tokens * 0.6);
  const outputTokens = Math.round(tokens * 0.4);
  const costInput = (inputTokens / 1e6) * pricePer1MInput;
  const costOutput = (outputTokens / 1e6) * pricePer1MOutput;
  return Math.round((costInput + costOutput) * 100) / 100;
}

/** Precios orientativos por 1M (input, output) para modelos tipo gpt-4o / codex. */
const OPENAI_PRICE_PER_1M = { input: 2.5, output: 10 };

function main() {
  const args = process.argv.slice(2);
  if (args.includes('--tail')) {
    const i = args.indexOf('--tail');
    const n = parseInt(args[i + 1], 10) || 20;
    tailAudit(n);
    return;
  }
  const reportOnly = args.includes('--report-only');
  const withSavings = args.includes('--savings');

  const config = getOpenClawConfig();
  const logDir = getLogDir(config);

  console.log('=== Auditoría de uso de tokens ===\n');

  const status = runStatusUsage();
  if (status.ok) {
    console.log('--- openclaw status --usage ---');
    console.log(status.output);
    if (withSavings) {
      const parsed = parseUsageOutput(status.output);
      const costMain = estimateCost(parsed.main.tokens, OPENAI_PRICE_PER_1M.input, OPENAI_PRICE_PER_1M.output);
      const costSubagentIfOpenAI = estimateCost(parsed.subagent.tokens, OPENAI_PRICE_PER_1M.input, OPENAI_PRICE_PER_1M.output);
      const costSubagentWithQwen = 0;

      console.log('\n--- Coste estimado y ahorro (OpenAI vs Qwen) ---');
      if (parsed.main.tokens > 0) {
        console.log('Sesión principal (cerebro, OpenAI):', parsed.main.tokens, 'tokens → coste estimado ~$' + costMain.toFixed(2));
      }
      if (parsed.subagentOpenAI && parsed.subagentOpenAI.count > 0) {
        console.log('Subagentes que usaron OpenAI:', parsed.subagentOpenAI.count, '· ~' + parsed.subagentOpenAI.tokens + ' tokens.');
        console.log('→ Pasa siempre "model" (p. ej. ollama/qwen2.5:7b) en sessions_spawn para usar Qwen. Ver AGENTS.md / TOOLS.md.');
      }
      if (parsed.subagent.tokens > 0) {
        console.log('');
        console.log('Subagentes con Qwen (desarrollo/local):', parsed.subagent.count, '·', parsed.subagent.tokens, 'tokens');
        console.log('  · Coste si se ejecutara con OpenAI (estimado): ~$' + costSubagentIfOpenAI.toFixed(2));
        console.log('  · Coste real con Qwen: $' + costSubagentWithQwen.toFixed(2));
        console.log('  · Ahorro por usar Qwen: ~$' + costSubagentIfOpenAI.toFixed(2), '(100% en esas tareas)');
        console.log('');
        console.log('(Precios orientativos OpenAI por 1M tokens; factura real en platform.openai.com/usage)');
      } else if (!parsed.subagentOpenAI || parsed.subagentOpenAI.count === 0) {
        console.log('No se detectaron sub-sesiones en la tabla de status --usage.');
        console.log('Si los subagentes usan Qwen, esos tokens no se facturan a OpenAI.');
      }
    }
  } else {
    console.log('(openclaw status --usage no disponible o falló)');
    if (status.output) console.log(status.output.slice(0, 500));
  }

  console.log('\n--- Resumen desde logs ---');
  const logSummary = readRecentLogs(logDir);
  console.log('Directorio de logs:', logDir);
  console.log('Líneas revisadas:', logSummary.lines);
  if (logSummary.usageLike.length > 0) {
    console.log('Entradas relacionadas con uso:', logSummary.usageLike.length);
    logSummary.usageLike.slice(0, 5).forEach((l, i) => console.log('  ', (i + 1) + ')', l));
  }

  const entry = {
    ts: new Date().toISOString(),
    statusOutput: status.ok ? status.output.slice(0, 2000) : undefined,
    logDir,
    logLinesScanned: logSummary.lines,
    usageLikeCount: logSummary.usageLike.length,
  };
  if (!reportOnly) {
    appendAuditEntry(entry);
    console.log('\nRegistro añadido a:', AUDIT_FILE);
  } else {
    console.log('\n(solo reporte; no se escribió en el registro)');
  }

  console.log('\nPara ver uso facturado de OpenAI: https://platform.openai.com/usage');
  console.log('Para ver últimas entradas del registro: node audit.js --tail 20');
  if (!withSavings) console.log('Para estimar ahorro por uso local: node audit.js --savings');
}

main();
