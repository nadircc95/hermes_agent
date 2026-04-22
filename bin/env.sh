#!/usr/bin/env bash
# Script to load environment variables from bin/.env

set -euo pipefail

# Get the project root (assuming this script is in hermes_metabase/bin/)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PRJ_ROOT="$(dirname "$SCRIPT_DIR")"
ENV_FILE="$PRJ_ROOT/bin/.env"

if [ ! -f "$ENV_FILE" ]; then
    echo "Error: $ENV_FILE not found. Run 'nix develop' first to create it."
    exit 1
fi

echo "Loading environment from $ENV_FILE"

# Export all variables from .env file
set -a
source "$ENV_FILE"
set +a

echo "Environment loaded successfully"
echo "HERMES_ENV_FILE=$ENV_FILE"

# If run directly, start an interactive shell with the loaded environment
if [ "$0" = "${BASH_SOURCE[0]}" ]; then
    exec "$SHELL"
fi