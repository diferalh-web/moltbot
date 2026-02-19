#!/bin/bash
# Configura OpenClaw para pipeline de desarrollo: Qwen (desarrollo/debug/pruebas) como subagentes.
# Si ya tienes OpenAI como modelo principal (p. ej. openai/gpt-5.1-codex), NO se modifica; solo se añade Ollama/Qwen.
# Ejecutar en la VM: bash configurar-openclaw-desarrollo-openai-qwen.sh [HOST_IP]
#
# Requisitos:
#   - Ollama (ollama-qwen) accesible desde la VM en HOST_IP:11437
#   - OpenAI ya configurado y funcionando (opcional: export OPENAI_API_KEY si el script debe añadir el provider)
#
# Parámetros:
#   HOST_IP - IP del host donde corre Ollama (default: 10.0.2.2 para VirtualBox NAT)

set -e

HOST_IP="${1:-10.0.2.2}"
OLLAMA_PORT="11437"
# Para menos RAM usar: export OLLAMA_MODEL_ID="qwen2.5:7b" antes del script
OLLAMA_MODEL_ID="${OLLAMA_MODEL_ID:-qwen2.5-coder:14b-instruct}"
OLLAMA_PROVIDER="ollama"
OLLAMA_BASE_URL="http://${HOST_IP}:${OLLAMA_PORT}/v1"

OPENCLAW_DIR="$HOME/.openclaw"
OPENCLAW_FILE="$OPENCLAW_DIR/openclaw.json"
AUTH_PROFILES_FILE="$OPENCLAW_DIR/agents/main/agent/auth-profiles.json"
BACKUP_DIR="$OPENCLAW_DIR/backup"

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
TEMPLATE_FILE="$SCRIPT_DIR/openclaw-desarrollo.json.template"

if [ ! -f "$TEMPLATE_FILE" ]; then
    TEMPLATE_FILE="$HOME/shareFolder/openclaw-desarrollo.json.template"
fi
if [ ! -f "$TEMPLATE_FILE" ]; then
    echo "[X] No se encontró openclaw-desarrollo.json.template"
    exit 1
fi

echo "========================================="
echo "OpenClaw: Qwen para subagentes (dev/debug)"
echo "========================================="
echo ""
echo "HOST_IP (Ollama):   $HOST_IP"
echo "Subagentes (Qwen):  $OLLAMA_PROVIDER/$OLLAMA_MODEL_ID"
echo "(El modelo principal/cerebro no se modifica si ya está configurado)"
echo ""

# Verificar conectividad a Ollama
echo "[0/6] Verificando conectividad a Ollama..."
if curl -s -f --connect-timeout 5 "http://${HOST_IP}:${OLLAMA_PORT}/api/tags" > /dev/null 2>&1; then
    echo "[OK] Ollama responde en ${HOST_IP}:${OLLAMA_PORT}"
else
    echo "[!] No se pudo conectar a Ollama. Verifica Docker y ollama-qwen en el host."
    read -p "¿Continuar de todos modos? (s/N): " resp
    if [ "$resp" != "s" ] && [ "$resp" != "S" ]; then
        exit 1
    fi
fi
echo ""

# Backup
echo "[1/6] Creando backup..."
mkdir -p "$BACKUP_DIR"
if [ -f "$OPENCLAW_FILE" ]; then
    cp "$OPENCLAW_FILE" "$BACKUP_DIR/openclaw.json.$(date +%Y%m%d_%H%M%S)"
    echo "[OK] Backup openclaw.json"
else
    mkdir -p "$OPENCLAW_DIR"
fi
if [ -f "$AUTH_PROFILES_FILE" ]; then
    cp "$AUTH_PROFILES_FILE" "$BACKUP_DIR/auth-profiles.json.$(date +%Y%m%d_%H%M%S)"
fi
mkdir -p "$(dirname "$AUTH_PROFILES_FILE")"
echo ""

# Merge template + Ollama (Qwen); preservar OpenAI y modelo principal si ya existen
echo "[2/6] Fusionando template y configurando Qwen para subagentes..."

python3 << PYEOF
import json
import os

openclaw_file = os.path.expanduser("$OPENCLAW_FILE")
template_file = "$TEMPLATE_FILE"
ollama_base_url = "$OLLAMA_BASE_URL"
ollama_model_id = "$OLLAMA_MODEL_ID"
ollama_provider = "$OLLAMA_PROVIDER"
openai_api_key = os.environ.get("OPENAI_API_KEY", "")

def deep_merge(base, overlay):
    result = dict(base)
    for key, value in overlay.items():
        if key in result and isinstance(result[key], dict) and isinstance(value, dict):
            result[key] = deep_merge(result[key], value)
        else:
            result[key] = value
    return result

# Cargar template
with open(template_file, "r") as f:
    template = json.load(f)

# Cargar config existente
if os.path.exists(openclaw_file):
    with open(openclaw_file, "r") as f:
        config = json.load(f)
else:
    config = {}

# Fusionar template (herramientas, browser, timeout, subagents maxConcurrent, etc.)
config = deep_merge(config, template)

# Asegurar estructura models.providers
if "models" not in config:
    config["models"] = {}
if "providers" not in config["models"]:
    config["models"]["providers"] = {}

# URL oficial de OpenAI (OpenClaw exige baseUrl como string)
OPENAI_BASE_URL = "https://api.openai.com/v1"

# Provider OpenAI: solo añadir si NO existe (no sobrescribir configuración actual)
if "openai" not in config["models"]["providers"]:
    config["models"]["providers"]["openai"] = {
        "baseUrl": OPENAI_BASE_URL,
        "api": "openai-completions",
        "apiKey": openai_api_key if openai_api_key else "\$OPENAI_API_KEY",
        "models": [
            {
                "id": "gpt-4o",
                "name": "OpenAI gpt-4o",
                "contextWindow": 128000,
                "maxTokens": 16384,
                "input": ["text"],
                "cost": {"input": 0, "output": 0, "cacheRead": 0, "cacheWrite": 0},
                "reasoning": False,
            }
        ]
    }
    print("  [OK] Provider openai añadido (no existía)")
else:
    # Asegurar baseUrl si falta (OpenClaw 2026 exige string)
    prov = config["models"]["providers"]["openai"]
    if not prov.get("baseUrl") and not prov.get("baseURL"):
        prov["baseUrl"] = OPENAI_BASE_URL
        print("  [OK] Añadido baseUrl a provider openai existente")
    else:
        print("  [--] Provider openai ya existe, no se modifica")

# Provider Ollama (Qwen para subagentes): siempre actualizar URL y modelo
config["models"]["providers"][ollama_provider] = {
    "baseUrl": ollama_base_url,
    "apiKey": "ollama-local",
    "api": "openai-completions",
    "models": [
        {
            "id": ollama_model_id,
            "name": "Qwen 2.5 Coder 14B Instruct",
            "contextWindow": 32768,
            "maxTokens": 8192,
            "input": ["text"],
            "cost": {"input": 0, "output": 0, "cacheRead": 0, "cacheWrite": 0},
            "reasoning": False,
        }
    ]
}
print("  [OK] Provider ollama (Qwen) configurado para subagentes")

# Agent defaults: NO sobrescribir model.primary si ya es un modelo OpenAI
if "agents" not in config:
    config["agents"] = {}
if "defaults" not in config["agents"]:
    config["agents"]["defaults"] = {}
if "model" not in config["agents"]["defaults"]:
    config["agents"]["defaults"]["model"] = {}

primary = (config["agents"]["defaults"]["model"].get("primary") or "").strip()
if not primary:
    config["agents"]["defaults"]["model"]["primary"] = "openai/gpt-4o"
    print("  [OK] Modelo principal establecido: openai/gpt-4o")
else:
    print("  [--] Modelo principal ya configurado:", primary)

# Subagentes: siempre usar Qwen
if "subagents" not in config["agents"]["defaults"]:
    config["agents"]["defaults"]["subagents"] = {}
config["agents"]["defaults"]["subagents"]["model"] = f"{ollama_provider}/{ollama_model_id}"
print("  [OK] Subagentes: " + f"{ollama_provider}/{ollama_model_id}")

# Allowlist: OpenClaw rechaza "model not allowed" si el modelo del subagente no está en agents.defaults.models
if "models" not in config["agents"]["defaults"]:
    config["agents"]["defaults"]["models"] = {}
models_catalog = config["agents"]["defaults"]["models"]
ollama_ref = f"{ollama_provider}/{ollama_model_id}"
if ollama_ref not in models_catalog:
    models_catalog[ollama_ref] = {"alias": "Qwen (subagentes dev/debug)"}
    print("  [OK] Allowlist: añadido " + ollama_ref + " a agents.defaults.models")
# Incluir también 14b por si AGENTS/TOOLS mencionan 14b y el agente lo envía
ollama_14b = f"{ollama_provider}/qwen2.5-coder:14b-instruct"
if ollama_14b not in models_catalog:
    models_catalog[ollama_14b] = {"alias": "Qwen 14B (subagentes)"}
    print("  [OK] Allowlist: añadido " + ollama_14b)
if primary and primary not in models_catalog:
    models_catalog[primary] = {"alias": "Principal"}
    print("  [OK] Allowlist: añadido modelo principal " + primary)

with open(openclaw_file, "w") as f:
    json.dump(config, f, indent=2)

print("[OK] openclaw.json actualizado")
PYEOF

if [ $? -ne 0 ]; then
    echo "[X] Error al actualizar openclaw.json"
    exit 1
fi
echo ""

# Auth-profiles: ollama siempre; openai solo si no existe (no sobrescribir)
echo "[3/6] Actualizando auth-profiles.json..."

python3 << PYEOF
import json
import os

auth_file = os.path.expanduser("$AUTH_PROFILES_FILE")
openai_key = os.environ.get("OPENAI_API_KEY", "")

if os.path.exists(auth_file):
    with open(auth_file, "r") as f:
        auth = json.load(f)
else:
    auth = {}

# Ollama: siempre actualizar para subagentes
auth["ollama"] = {"apiKey": "ollama-local"}

# OpenAI: solo añadir si no existe (respeta configuración actual / clave ya guardada)
if "openai" not in auth:
    auth["openai"] = {"apiKey": openai_key if openai_key else "\$OPENAI_API_KEY"}
    print("[OK] Entrada openai añadida a auth-profiles")
else:
    print("[--] Entrada openai ya existe, no se modifica")

os.makedirs(os.path.dirname(auth_file), exist_ok=True)
with open(auth_file, "w") as f:
    json.dump(auth, f, indent=2)

print("[OK] auth-profiles.json actualizado (ollama; openai preservado si existía)")
PYEOF

if [ $? -ne 0 ]; then
    echo "[X] Error al actualizar auth-profiles.json"
    exit 1
fi
echo ""

# Validar JSON
echo "[4/6] Validando JSON..."
python3 -m json.tool "$OPENCLAW_FILE" > /dev/null && echo "[OK] openclaw.json válido" || {
    echo "[X] openclaw.json inválido"
    exit 1
}
python3 -m json.tool "$AUTH_PROFILES_FILE" > /dev/null && echo "[OK] auth-profiles.json válido" || {
    echo "[X] auth-profiles.json inválido"
    exit 1
}
echo ""

# Recordar OPENAI solo si añadimos el provider
echo "[5/6] Comprobación..."
echo "  Si el chat ya usaba openai/gpt-5.1-codex (u otro OpenAI), no hace falta cambiar nada."
echo "  Subagentes quedarán con: $OLLAMA_PROVIDER/$OLLAMA_MODEL_ID"
echo ""

# Resumen
echo "[6/6] Resumen"
echo "========================================="
echo "OpenClaw: Qwen listo para subagentes"
echo "========================================="
echo ""
echo "Subagentes (dev/debug): $OLLAMA_PROVIDER/$OLLAMA_MODEL_ID"
echo "Ollama URL:             $OLLAMA_BASE_URL"
echo ""
echo "Reinicia el gateway para aplicar:"
echo "  openclaw gateway stop"
echo "  openclaw gateway"
echo ""
echo "Verificación:"
echo "  openclaw doctor"
echo "  openclaw models list"
echo ""
