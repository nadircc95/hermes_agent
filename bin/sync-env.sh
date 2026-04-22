#!/usr/bin/env bash
# =============================================================================
# sync-env.sh — Auto-sync bin/.env → .data/hermes/.env + config.yaml
# Usage: ./sync-env.sh [--once]
#   --once   : sync sekali lalu keluar (tanpa watch)
# =============================================================================

set -euo pipefail

# ---------------------------------------------------------------------------
# PATH CONFIGURATION — sesuaikan jika perlu
# ---------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

SOURCE_ENV="$PROJECT_ROOT/bin/.env"                                            # sumber env

SOURCE_MB_SETUP_SCRIPT="$PROJECT_ROOT/bin/metabase/metabase-setup.py"
TARGET_MB_SETUP_SCRIPT="$PROJECT_ROOT/.data/hermes/skills/metabase/scripts/metabase-setup.py"

SOURCE_MB_CLIENT_SCRIPT="$PROJECT_ROOT/bin/metabase/metabase_client.py"
TARGET_MB_CLIENT_SCRIPT="$PROJECT_ROOT/.data/hermes/skills/metabase/scripts/metabase_client.py"

SOURCE_MB_SKILL_SCRIPT="$PROJECT_ROOT/bin/metabase/SKILL.md"
TARGET_MB_SKILL_SCRIPT="$PROJECT_ROOT/.data/hermes/skills/metabase/SKILL.md"

TARGET_ENV="$PROJECT_ROOT/.data/hermes/.env"                                   # target 1
TARGET_YAML="$PROJECT_ROOT/.data/hermes/config.yaml"                           # target 2

# ---------------------------------------------------------------------------
# HELPERS
# ---------------------------------------------------------------------------
log()  { echo "[$(date '+%H:%M:%S')] $*"; }
die()  { echo "ERROR: $*" >&2; exit 1; }

get_val() {
  local key="$1"
  local raw ref_key ref_val
  raw="$(grep -E "^(export )?${key}=" "$SOURCE_ENV" 2>/dev/null | head -1)" || true
  [[ -z "$raw" ]] && return 0
  # Hapus prefix KEY= atau export KEY=
  raw="${raw#*=}"
  # Strip komentar inline
  raw="${raw%%  #*}"
  raw="${raw%% # *}"
  # Strip surrounding quotes (double atau single)
  raw="${raw#\"}" ; raw="${raw%\"}"
  raw="${raw#\'}" ; raw="${raw%\'}"
  # Resolve alias: kalau nilai adalah $VAR atau ${VAR}, ambil nilai VAR
  if [[ "$raw" == \$* ]]; then
    ref_key="${raw#\$}"          # hapus $
    ref_key="${ref_key#\{}"      # hapus { jika ${VAR}
    ref_key="${ref_key%\}}"      # hapus } jika ${VAR}
    ref_val="$(get_val "$ref_key")"
    [[ -n "$ref_val" ]] && echo "$ref_val" || return 0
    return 0
  fi
  echo "$raw"
}

# ---------------------------------------------------------------------------
# SYNC FUNCTION
# ---------------------------------------------------------------------------
do_sync() {
  log "Memulai sync dari: $SOURCE_ENV"

  [[ -f "$SOURCE_ENV" ]] || die "Source tidak ditemukan: $SOURCE_ENV"

  # Buat direktori target jika belum ada
  mkdir -p "$(dirname "$TARGET_ENV")"
  mkdir -p "$(dirname "$TARGET_YAML")"
  mkdir -p "$(dirname "$TARGET_MB_SETUP_SCRIPT")"

  # ----------------------------------------------------------
  # 1. Sync → .data/hermes/.env (format KEY=VALUE, tanpa export)
  # ----------------------------------------------------------
  # Ambil baris export + komentar, strip kata 'export ', buang baris source/if/fi
  {
    while IFS= read -r line; do
      # Lewati baris kosong, source/set
      [[ -z "$line" ]] && echo "" && continue
      [[ "$line" =~ ^#.*Source ]] && continue
      [[ "$line" =~ ^(set|source) ]] && continue
      [[ "$line" =~ ^if|^fi ]] && continue
 
      # Baris komentar — langsung tulis
      if [[ "$line" =~ ^#.* ]]; then
        echo "$line"
        continue
      fi
 
      # Baris export KEY=VALUE
      if [[ "$line" =~ ^(export )?([A-Za-z_][A-Za-z0-9_]*)= ]]; then
        local_key="${BASH_REMATCH[2]}"
        resolved="$(get_val "$local_key")"
        if [[ -n "$resolved" ]]; then
          echo "${local_key}=\"${resolved}\""
        fi
        continue
      fi
    done < "$SOURCE_ENV"
  } > "$TARGET_ENV"

  log "✓ Synced → $TARGET_ENV"

  # ----------------------------------------------------------
  # 2. Sync → config.yaml (nested per section)
  # ----------------------------------------------------------

  # Baca nilai
  DEFAULT_MODEL="$(get_val HERMES_DEFAULT_MODEL)"
  INFERENCE_PROVIDER="$(get_val HERMES_INFERENCE_PROVIDER)"
  DEFAULT_TOKEN_MAX="$(get_val HERMES_DEFAULT_MAX_TOKENS)"

  OPENROUTER_KEY="$(get_val OPENROUTER_API_KEY)"
  OPENROUTER_MAX_TOKEN="$(get_val OPENROUTER_MAX_TOKENS)"
  ANTHROPIC_KEY="$(get_val ANTHROPIC_API_KEY)"
  ANTHROPIC_MAX_TOKEN="$(get_val ANTHROPIC_MAX_TOKENS)"
  OPENAI_KEY="$(get_val OPENAI_API_KEY)"
  OPENAI_MAX_TOKEN="$(get_val OPENAI_MAX_TOKENS)"
  GOOGLE_KEY="$(get_val GOOGLE_API_KEY)"
  GOOGLE_MAX_TOKEN="$(get_val GOOGLE_GEMINI_MAX_TOKENS)"
  GEMINI_BASE="$(get_val GEMINI_BASE_URL)"
  OLLAMA_KEY="$(get_val OLLAMA_API_KEY)"
  OLLAMA_BASE="$(get_val OLLAMA_BASE_URL)"
  OLLAMA_MAX_TOKEN="$(get_val OLLAMA_MAX_TOKENS)"
  GLM_KEY="$(get_val GLM_API_KEY)"
  GLM_BASE="$(get_val GLM_BASE_URL)"
  KIMI_KEY="$(get_val KIMI_API_KEY)"
  NOUS_KEY="$(get_val NOUS_API_KEY)"
  GITHUB_TOK="$(get_val GITHUB_TOKEN)"
  NVIDIA_KEY="$(get_val NVIDIA_API_KEY)"
  HF_TOK="$(get_val HF_TOKEN)"
  MINIMAX_KEY="$(get_val MINIMAX_API_KEY)"
  MINIMAX_CN="$(get_val MINIMAX_CN_API_KEY)"
  XIAOMI_KEY="$(get_val XIAOMI_API_KEY)"
  ARCEE_KEY="$(get_val ARCEEAI_API_KEY)"
  KILO_KEY="$(get_val KILOCODE_API_KEY)"
  AIGT_KEY="$(get_val AI_GATEWAY_API_KEY)"

  MB_URL="$(get_val MB_URL)"
  MB_API="$(get_val MB_API_KEY)"
  MB_USER="$(get_val MB_USERNAME)"
  MB_PASS="$(get_val MB_PASSWORD)"
  MB_DB_ID="$(get_val MB_DATABASE_ID)"

  TG_TOKEN="$(get_val TELEGRAM_BOT_TOKEN)"
  TG_USERS="$(get_val TELEGRAM_ALLOWED_USERS)"

  MB_INTEGRATION="$(get_val HERMES_METABASE_INTEGRATION)"
  AUTO_SETUP="$(get_val HERMES_AUTO_SETUP)"
  MAX_TOKEN="$(get_val HERMES_MAX_TOKENS)"

  # Tulis yaml ke tmp dulu, baru mv (atomic, hindari partial write)
  local _tmp_yaml
  _tmp_yaml="$(mktemp)"

  {
    echo "# ============================================================================="
    echo "# config.yaml — Auto-generated oleh sync-env.sh"
    echo "# Jangan edit manual. Edit bin/.env lalu biarkan sync berjalan."
    echo "# Generated: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "# ============================================================================="
    echo ""
    echo "# -----------------------------------------------------------------------------"
    echo "# Model"
    echo "# -----------------------------------------------------------------------------"
    echo "model:"
    echo "  default:            \"${DEFAULT_MODEL}\""
    echo "  inference_provider: \"${INFERENCE_PROVIDER}\""
    echo "  max_tokens:         ${DEFAULT_TOKEN_MAX}"
    echo ""
    echo "# -----------------------------------------------------------------------------"
    echo "# API Keys"
    echo "# -----------------------------------------------------------------------------"
    echo "api_keys:"
    echo "  openrouter:"
    echo "    key:         \"${OPENROUTER_KEY}\""
    echo "    max_tokens:  ${OPENROUTER_MAX_TOKEN}"
    echo ""
    echo "  anthropic:"
    echo "    key:         \"${ANTHROPIC_KEY}\""
    echo "    max_tokens:  ${ANTHROPIC_MAX_TOKEN}"
    echo ""
    echo "  openai:"
    echo "    key:         \"${OPENAI_KEY}\""
    echo "    max_tokens:  ${OPENAI_MAX_TOKEN}"
    echo ""
    echo "  google:"
    echo "    api_key:     \"${GOOGLE_KEY}\""
    echo "    base_url:    \"${GEMINI_BASE}\""
    echo "    max_tokens:  ${GOOGLE_MAX_TOKEN}"
    echo ""
    echo "  ollama:"
    echo "    api_key:     \"${OLLAMA_KEY}\""
    echo "    base_url:    \"${OLLAMA_BASE}\""
    echo "    max_tokens:  ${OLLAMA_MAX_TOKEN}"
    echo ""
    echo "  zhipu_glm:"
    echo "    api_key:  \"${GLM_KEY}\""
    echo "    base_url: \"${GLM_BASE}\""
    echo ""
    echo "  kimi:        \"${KIMI_KEY}\""
    echo "  nous:        \"${NOUS_KEY}\""
    echo "  github:      \"${GITHUB_TOK}\""
    echo "  nvidia:      \"${NVIDIA_KEY}\""
    echo "  huggingface: \"${HF_TOK}\""
    echo ""
    echo "  minimax:"
    echo "    global: \"${MINIMAX_KEY}\""
    echo "    cn:     \"${MINIMAX_CN}\""
    echo ""
    echo "  xiaomi:     \"${XIAOMI_KEY}\""
    echo "  arcee:      \"${ARCEE_KEY}\""
    echo "  kilocode:   \"${KILO_KEY}\""
    echo "  ai_gateway: \"${AIGT_KEY}\""
    echo ""
    echo "# -----------------------------------------------------------------------------"
    echo "# Metabase"
    echo "# -----------------------------------------------------------------------------"
    echo "metabase:"
    echo "  url:         \"${MB_URL}\""
    echo "  api_key:     \"${MB_API}\""
    echo "  username:    \"${MB_USER}\""
    echo "  password:    \"${MB_PASS}\""
    echo "  database_id: \"${MB_DB_ID}\""
    echo ""
    echo "# -----------------------------------------------------------------------------"
    echo "# Telegram"
    echo "# -----------------------------------------------------------------------------"
    echo "telegram:"
    echo "  bot_token:     \"${TG_TOKEN}\""
    echo "  allowed_users:"
    echo "$TG_USERS" | tr ',' '\n' | sed 's/^[[:space:]]*/    - /'
    echo ""
    echo "# -----------------------------------------------------------------------------"
    echo "# Hermes Settings"
    echo "# -----------------------------------------------------------------------------"
    echo "hermes:"
    echo "  metabase_integration: \"${MB_INTEGRATION}\""
    echo "  auto_setup:           \"${AUTO_SETUP}\""
    echo "  max_tokens:           ${MAX_TOKEN}"
  } > "$_tmp_yaml"

  mv "$_tmp_yaml" "$TARGET_YAML"

  log "✓ Synced → $TARGET_YAML"

  # ----------------------------------------------------------
  # 3. Sync → hermes/skills/metabase/scripts/setup_metabase.py
  # ----------------------------------------------------------
  if [[ -f "$SOURCE_MB_SETUP_SCRIPT" ]]; then
    cp "$SOURCE_MB_SETUP_SCRIPT" "$TARGET_MB_SETUP_SCRIPT"
    log "✓ Synced → $TARGET_MB_SETUP_SCRIPT"
  else
    log "⚠ Source script tidak ditemukan: $SOURCE_MB_SETUP_SCRIPT (skip)"
  fi

  if [[ -f "$SOURCE_MB_CLIENT_SCRIPT" ]]; then
    cp "$SOURCE_MB_CLIENT_SCRIPT" "$TARGET_MB_CLIENT_SCRIPT"
    log "✓ Synced → $TARGET_MB_CLIENT_SCRIPT"
  else
    log "⚠ Source script tidak ditemukan: $SOURCE_MB_CLIENT_SCRIPT (skip)"
  fi

  if [[ -f "$SOURCE_MB_SKILL_SCRIPT" ]]; then
    cp "$SOURCE_MB_SKILL_SCRIPT" "$TARGET_MB_SKILL_SCRIPT"
    log "✓ Synced → $TARGET_MB_SKILL_SCRIPT"
  else
    log "⚠ Source script tidak ditemukan: $SOURCE_MB_SKILL_SCRIPT (skip)"
  fi

  log "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
}

# ---------------------------------------------------------------------------
# MAIN
# ---------------------------------------------------------------------------
MODE="${1:-watch}"

# Sync awal selalu dijalankan
do_sync

if [[ "$MODE" == "--once" ]]; then
  log "Mode --once: selesai."
  exit 0
fi

# Watch mode
# if ! command -v inotifywait &>/dev/null; then
#   log "⚠  inotifywait tidak ditemukan. Install dengan:"
#   log "   sudo apt install inotify-tools   # Debian/Ubuntu"
#   log "   brew install inotify-tools       # macOS (lewat brew-inotify)"
#   log "Fallback: polling setiap 5 detik..."

#   # Fallback polling jika inotifywait tidak ada
#   get_hashes() {
#     local h1 h2
#     h1="$(md5sum "$SOURCE_ENV" 2>/dev/null | cut -d' ' -f1)"
#     h2="$(md5sum "$SOURCE_MB_SETUP_SCRIPT" 2>/dev/null | cut -d' ' -f1)"
#     echo "${h1}:${h2}"
#   }
#   LAST_HASH="$(get_hashes)"
#   while true; do
#     sleep 5
#     CURR_HASH="$(get_hashes)"
#     if [[ "$CURR_HASH" != "$LAST_HASH" ]]; then
#       log "Perubahan terdeteksi (polling)."
#       do_sync
#       LAST_HASH="$CURR_HASH"
#     fi
#   done
# else
#   log "👁  Watching: $SOURCE_ENV + $(basename $SOURCE_MB_SETUP_SCRIPT)  (Ctrl+C untuk berhenti)"
#   while inotifywait -e close_write -q "$SOURCE_ENV" "$SOURCE_MB_SETUP_SCRIPT" 2>/dev/null; do
#     log "Perubahan terdeteksi."
#     do_sync
#   done
# fi
