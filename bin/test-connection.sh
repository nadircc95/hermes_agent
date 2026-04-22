#!/bin/bash
# Comprehensive Connection Test for Hermes + Metabase + Telegram Integration

set -e

echo "🔗 === Hermes Metabase Telegram Integration - Connection Test ==="
echo
# Ambil lokasi absolut dari folder tempat script ini berada
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Tentukan path file .env relatif terhadap SCRIPT_DIR
ENV_FILE="$SCRIPT_DIR/.env"

# Load environment
if [ -f "$ENV_FILE" ]; then
    set -a
    source "$ENV_FILE"
    set +a
    echo "✅ Environment loaded from $ENV_FILE"
else
    echo "❌ $ENV_FILE tidak ditemukan"
    exit 1
fi

echo "---"

# =============================================================================
# 1. MODEL CONNECTIVITY TEST
# =============================================================================
echo "🤖 === MODEL CONNECTIVITY TEST ==="
test_model_connection() {
    local provider=$1
    local key_var=$2
    local test_url=$3
    local key=${!key_var}

    if [ -z "$key" ] || [[ "$key" == *"your-"* ]] || [[ "$key" == *"here"* ]]; then
        echo "❌ $provider: API key not configured"
        return 1
    fi

    echo -n "🔄 Testing $provider... "

    if [[ "$provider" == "OpenRouter" ]]; then
        # OpenRouter punya endpoint khusus untuk cek kuota
        local res=$(curl -s -H "Authorization: Bearer $key" "https://openrouter.ai/api/v1/auth/key")
        local is_valid=$(echo $res | jq -r '.data != null')
        
        if [ "$is_valid" = "true" ]; then
            local limit=$(echo $res | jq -r '.data.limit // "Unlimited"')
            local usage=$(echo $res | jq -r '.data.usage // "0"')
            # Kalkulasi sisa saldo sederhana (limit - usage)
            echo "✅ Active | Limit: \$$limit | Usage: \$$usage"
            return 0
        fi

    elif [[ "$provider" == "Google Gemini" ]]; then
        # Gemini tidak punya endpoint saldo spesifik, tapi kita bisa cek model list
        local res=$(curl -s "${test_url}?key=${key}")
        if echo "$res" | grep -q "models/gemini"; then
            echo "✅ Active | Plan: Free/Pay-as-you-go"
            return 0
        fi

    elif [[ "$provider" == "Anthropic" ]]; then
        # Anthropic sangat ketat, biasanya tidak memberikan info saldo via API messages
        local code=$(curl -s -o /dev/null -w "%{http_code}" \
            -H "x-api-key: $key" -H "anthropic-version: 2023-06-01" "$test_url")
        if [ "$code" = "200" ] || [ "$code" = "400" ]; then 
            # 400 sering muncul jika body kosong, tapi key valid
            echo "✅ Active"
            return 0
        fi
    fi

    echo "❌ Failed/Inactive"
    return 1
}
# test_model_connection() {
#     local provider=$1
#     local key_var=$2
#     local test_url=$3
#     local key=${!key_var}

#     if [ -z "$key" ] || [[ "$key" == *"your-"* ]] || [[ "$key" == *"here"* ]]; then
#         echo "❌ $provider: API key not configured ($key_var)"
#         return 1
#     fi

#     echo -n "🔄 Testing $provider connection... "

#     local http_code=""

#     # Logika pengiriman key berdasarkan provider menggunakan URL dari argumen
#     if [[ "$provider" == "Anthropic" ]]; then
#         http_code=$(curl -s -o /dev/null -w "%{http_code}" \
#             -H "x-api-key: $key" \
#             -H "anthropic-version: 2023-06-01" \
#             "$test_url")
            
#     elif [[ "$provider" == "Google Gemini" ]]; then
#         # Gemini biasanya menggunakan API Key di URL parameter
#         http_code=$(curl -s -o /dev/null -w "%{http_code}" \
#             "${test_url}?key=${key}")
            
#     else
#         # Default untuk OpenRouter atau provider lain yang pakai Bearer token
#         http_code=$(curl -s -o /dev/null -w "%{http_code}" \
#             -H "Authorization: Bearer $key" \
#             "$test_url")
#     fi

#     # Cek hasil HTTP Code (Hanya 200 yang dianggap sukses)
#     if [ "$http_code" = "200" ]; then
#         echo "✅ Active"
#         return 0
#     else
#         echo "❌ Failed (HTTP $http_code)"
#         return 1
#     fi
# }
# test_model_connection() {
#     local provider=$1
#     local key_var=$2
#     local test_url=$3
#     local key=${!key_var}

#     if [ -z "$key" ] || [[ "$key" == *"your-"* ]] || [[ "$key" == *"here"* ]]; then
#         echo "❌ $provider: API key not configured ($key_var)"
#         return 1
#     fi

#     echo "🔄 Testing $provider connection..."

#     # Simple curl test to check if API key works
#     if curl -s -H "Authorization: Bearer $key" "$test_url" -o /dev/null -w "%{http_code}" | grep -q "200\|401\|403"; then
#         echo "✅ $provider: API accessible (key format valid)"
#         return 0
#     else
#         echo "❌ $provider: Connection failed"
#         return 1
#     fi
# }

MODEL_CONNECTED=false
MODEL_ANT=false
MODEL_OPR=false
MODEL_GMN=false

# Test Anthropic
if test_model_connection "Anthropic" "ANTHROPIC_API_KEY" "https://api.anthropic.com/v1/messages"; then
    MODEL_CONNECTED=true
    MODEL_ANT=true
fi

# Test OpenRouter
if test_model_connection "OpenRouter" "OPENROUTER_API_KEY" "https://openrouter.ai/api/v1/models"; then
    MODEL_CONNECTED=true
    MODEL_OPR=true
fi

# Test Google Gemini
if test_model_connection "Google Gemini" "GOOGLE_API_KEY" "https://generativelanguage.googleapis.com/v1beta/models"; then
    MODEL_CONNECTED=true
    MODEL_GMN=true
fi

if [ "$MODEL_CONNECTED" = true ]; then
    echo "============================================="
    echo "✅ Connected Model Providers:"
    
    # Cek tiap provider dan tampilkan jika true
    [ "$MODEL_ANT" = true ] && echo "   - Anthropic"
    [ "$MODEL_OPR" = true ] && echo "   - OpenRouter"
    [ "$MODEL_GMN" = true ] && echo "   - Google Gemini"
    
    echo "============================================="
else
    echo "============================================================="
    echo "⚠️  No model providers configured - add API keys to bin/.env"
    echo "============================================================="
fi

echo

# =============================================================================
# 2. METABASE CONNECTIVITY TEST
# =============================================================================
echo "📊 === METABASE CONNECTIVITY TEST ==="

# if [ -n "$MB_URL" ] && [ -n "$MB_API_KEY" ]; then
#     echo "🔄 Testing Metabase connection..."

#     # Test Metabase API
#     response=$(curl -s -w "\n%{http_code}" \
#         -H "X-Metabase-API-Key: $MB_API_KEY" \
#         "$MB_URL/api/user/current" 2>/dev/null || echo "000")

#     http_code=$(echo "$response" | tail -n1)

#     if [ "$http_code" = "200" ]; then
#         echo "✅ Metabase: Connected successfully"
#         METABASE_CONNECTED=true
#     elif [ "$http_code" = "401" ] || [ "$http_code" = "403" ]; then
#         echo "⚠️  Metabase: API key may be invalid (HTTP $http_code)"
#         METABASE_CONNECTED=false
#     else
#         echo "❌ Metabase: Connection failed (HTTP $http_code)"
#         METABASE_CONNECTED=false
#     fi
# else
#     echo "❌ Metabase: URL or API key not configured"
#     METABASE_CONNECTED=false
# fi

if [ -n "$MB_URL" ] && [ -n "$MB_API_KEY" ]; then
    echo "🔄 Testing Metabase connection..."

    http_code=$(curl -s -o /dev/null -w "%{http_code}" \
        -H "x-api-key: $MB_API_KEY" \
        "$MB_URL/api/user/current" 2>/dev/null)
    http_code="${http_code:-000}"

    if [ "$http_code" = "200" ]; then
        echo "✅ Metabase: Connected successfully"
        METABASE_CONNECTED=true
    elif [ "$http_code" = "401" ] || [ "$http_code" = "403" ]; then
        echo "⚠️  Metabase: API key invalid (HTTP $http_code)"
        echo "Key: '$MB_API_KEY'"
        echo "URL: '$MB_URL'"
        METABASE_CONNECTED=false
    elif [ "$http_code" = "000" ]; then
        echo "❌ Metabase: Unreachable (network error / not running)"
        METABASE_CONNECTED=false
    else
        echo "❌ Metabase: Connection failed (HTTP $http_code)"
        METABASE_CONNECTED=false
    fi
else
    echo "❌ Metabase: MB_URL or MB_API_KEY not set"
    METABASE_CONNECTED=false
fi

echo

# =============================================================================
# 3. TELEGRAM BOT CONNECTIVITY TEST
# =============================================================================
echo "📱 === TELEGRAM BOT CONNECTIVITY TEST ==="

if [ -n "$TELEGRAM_BOT_TOKEN" ]; then
    echo "🔄 Testing Telegram bot connection..."

    # Test Telegram Bot API
    response=$(curl -s "https://api.telegram.org/bot$TELEGRAM_BOT_TOKEN/getMe")

    if echo "$response" | grep -q '"ok":true'; then
        bot_username=$(echo "$response" | grep -o '"username":"[^"]*"' | cut -d'"' -f4)
        echo "✅ Telegram: Bot connected (@$bot_username)"
        TELEGRAM_CONNECTED=true
    else
        echo "❌ Telegram: Bot token invalid or connection failed"
        TELEGRAM_CONNECTED=false
    fi
else
    echo "❌ Telegram: Bot token not configured"
    TELEGRAM_CONNECTED=false
fi

echo

# =============================================================================
# 4. HERMES INTEGRATION TEST
# =============================================================================
echo "🔗 === HERMES INTEGRATION TEST ==="

# Check if hermes command is available
if command -v hermes >/dev/null 2>&1; then
    echo "✅ Hermes CLI: Available"

    # Test hermes doctor if possible
    if hermes doctor >/dev/null 2>&1; then
        echo "✅ Hermes: Doctor check passed"
    else
        echo "⚠️  Hermes: Doctor check failed (may need API keys)"
    fi
else
    echo "❌ Hermes CLI: Not available in PATH"
fi

echo

# =============================================================================
# 5. SUMMARY
# =============================================================================
echo "📋 === CONNECTION SUMMARY ==="
echo

if [ "$MODEL_CONNECTED" = true ]; then
    echo "🤖 MODEL: ✅ Connected"
else
    echo "🤖 MODEL: ❌ Not configured"
fi

if [ "$METABASE_CONNECTED" = true ]; then
    echo "📊 METABASE: ✅ Connected"
else
    echo "📊 METABASE: ❌ Not connected"
fi

if [ "$TELEGRAM_CONNECTED" = true ]; then
    echo "📱 TELEGRAM: ✅ Connected"
else
    echo "📱 TELEGRAM: ❌ Not configured"
fi

echo

if [ "$MODEL_CONNECTED" = true ] && [ "$METABASE_CONNECTED" = true ] && [ "$TELEGRAM_CONNECTED" = true ]; then
    echo "🎉 ALL SYSTEMS CONNECTED! Ready to run full integration."
    echo
    echo "🚀 To start everything:"
    echo "   nix run .#hermes"
    echo
    echo "📱 Telegram bot will be available for chat"
    echo "📊 Metabase available at: $MB_URL"
    echo "🤖 AI models ready for inference"
elif [ "$MODEL_CONNECTED" = true ] || [ "$METABASE_CONNECTED" = true ] || [ "$TELEGRAM_CONNECTED" = true ]; then
    echo "⚠️  PARTIALLY CONNECTED - Some components working, others need configuration."
    echo
    echo "💡 Check bin/.env and add missing API keys/tokens"
else
    echo "❌ NO CONNECTIONS - Configure API keys in bin/.env first"
fi

echo
echo "🔧 Configuration file: bin/.env"
echo "🧪 Test again: ./test-connection.sh"