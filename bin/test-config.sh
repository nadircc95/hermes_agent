#!/bin/bash
# Test script to verify API keys and model configuration

echo "=== Hermes Metabase Integration - Configuration Test ==="
echo

# 1. Tentukan direktori script agar path selalu benar
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="$SCRIPT_DIR/.env"

# 2. Load environment dengan pengecekan
if [ -f "$ENV_FILE" ]; then
    set -a
    source "$ENV_FILE"
    set +a
    echo "✅ Environment loaded from: $ENV_FILE"
else
    echo "❌ Error: File $ENV_FILE tidak ditemukan!"
    exit 1
fi

echo ""

echo "🔧 Default Model Configuration:"
echo "  HERMES_DEFAULT_MODEL: $HERMES_DEFAULT_MODEL"
echo "  HERMES_INFERENCE_PROVIDER: $HERMES_INFERENCE_PROVIDER"
echo

echo "🔑 API Keys Status:"
echo "  OPENROUTER_API_KEY: $(if [ -n "$OPENROUTER_API_KEY" ] && [ "$OPENROUTER_API_KEY" != "sk-or-v1-your-openrouter-key-here" ]; then echo 'CONFIGURED'; else echo 'NOT SET'; fi)"
echo "  ANTHROPIC_API_KEY: $(if [ -n "$ANTHROPIC_API_KEY" ] && [ "$ANTHROPIC_API_KEY" != "sk-ant-api03-your-anthropic-key-here" ]; then echo 'CONFIGURED'; else echo 'NOT SET'; fi)"
echo "  GOOGLE_API_KEY: $(if [ -n "$GOOGLE_API_KEY" ] && [ "$GOOGLE_API_KEY" != "your-google-ai-studio-key-here" ]; then echo 'CONFIGURED'; else echo 'NOT SET'; fi)"
echo "  OLLAMA_API_KEY: $(if [ -n "$OLLAMA_API_KEY" ] && [ "$OLLAMA_API_KEY" != "your-ollama-cloud-key-here" ]; then echo 'CONFIGURED'; else echo 'NOT SET'; fi)"
echo

echo "🤖 Telegram Integration:"
echo "  TELEGRAM_BOT_TOKEN: $(if [ -n "$TELEGRAM_BOT_TOKEN" ] && [ "$TELEGRAM_BOT_TOKEN" != "your-telegram-bot-token-here" ]; then echo 'CONFIGURED'; else echo 'NOT SET'; fi)"
echo "  TELEGRAM_ALLOWED_USERS: ${TELEGRAM_ALLOWED_USERS:-NOT SET}"
echo

echo "📊 Metabase Integration:"
echo "  MB_URL: ${MB_URL:-NOT SET}"
echo "  MB_USERNAME: ${MB_USERNAME:-NOT SET}"
echo "  MB_API_KEY: $(if [ -n "$MB_API_KEY" ]; then echo 'CONFIGURED'; else echo 'NOT SET'; fi)"
echo

echo "✅ Configuration test completed!"
echo "💡 To activate a module, replace the placeholder values in bin/.env with your actual API keys"