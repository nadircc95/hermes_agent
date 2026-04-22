{
  description = "Hermes - AI agent with Telegram gateway and Metabase analytics";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    hermes-agent = {
      url = "github:NousResearch/hermes-agent";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    process-compose-flake.url = "github:Platonic-Systems/process-compose-flake";
  };

  outputs =
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
        "x86_64-darwin"
      ];

      imports = [
        inputs.process-compose-flake.flakeModule
      ];

      perSystem =
        { pkgs, system, ... }:
        let
          hermes = inputs.hermes-agent.packages.${system}.default;

          # Helper: resolve PRJ_ROOT dan set semua path standar Hermes
          hermesEnvSetup = ''
            PRJ_ROOT="$(${pkgs.git}/bin/git rev-parse --show-toplevel 2>/dev/null || pwd)"
            export PRJ_ROOT
            export HERMES_HOME="$PRJ_ROOT/.data/hermes"
            export HERMES_ENV_FILE="$HERMES_HOME/.env"
            export MB_DB_FILE="$PRJ_ROOT/.data/metabase/metabase.db"
            export MB_PLUGINS_DIR="$PRJ_ROOT/.data/metabase/plugins"
          '';

          # Helper: symlink ~/.hermes → $PRJ_ROOT/.data/hermes
          # Hermes hardcode ke ~/.hermes, symlink yang mengarahkannya ke project
          hermesSymlink = ''
            if [ -d "$HOME/.hermes" ] && [ ! -L "$HOME/.hermes" ]; then
              mv "$HOME/.hermes" "$HOME/.hermes.bak.$(date +%Y%m%d_%H%M%S)"
              echo ">> Backed up ~/.hermes ke ~/.hermes.bak.*"
            fi
            ln -sfn "$PRJ_ROOT/.data/hermes" "$HOME/.hermes"
            echo ">> ~/.hermes → $PRJ_ROOT/.data/hermes"
          '';

          # Helper: source .data/hermes/.env (KEY=VALUE format, alias sudah di-resolve oleh sync-env.sh)
          hermesSourceEnv = ''
            if [ -f "$HERMES_HOME/.env" ]; then
              set -a
              source "$HERMES_HOME/.env"
              set +a
            else
              echo "⚠ $HERMES_HOME/.env not found — run bin/sync-env.sh first"
            fi
          '';

          # Helper: reset auth.json supaya Hermes rebuild credential pool dari env
          # Mencegah alias $GOOGLE_API_KEY ter-cache sebagai nilai literal
          hermesResetAuth = ''
            if [ -f "$HERMES_HOME/auth.json" ]; then
              rm "$HERMES_HOME/auth.json"
              echo ">> Cleared auth.json — Hermes will rebuild from env"
            fi
          '';



        in
        {
          devShells.default = pkgs.mkShell {
            packages = [
              hermes
              pkgs.metabase
              pkgs.process-compose
              pkgs.curl
              (pkgs.python3.withPackages (ps: with ps; [
                requests
              ]))
            ];

            shellHook = ''
              ${hermesEnvSetup}

              # Buat direktori yang dibutuhkan
              mkdir -p "$HERMES_HOME"/{cron,sessions,logs,hooks,memories,skills,plans,workspace}
              mkdir -p "$HERMES_HOME/skills/metabase/scripts"
              mkdir -p "$PRJ_ROOT/.data/metabase/plugins"
              # bin/ tidak dibuat di sini karena sudah ada di repo

              # Bootstrap: copy template dari hermes-agent jika belum ada
              # .data/hermes/.env — config utama Hermes (KEY=VALUE, tanpa export)
              if [ ! -f "$HERMES_HOME/.env" ]; then
                if [ -f "${inputs.hermes-agent}/.env.example" ]; then
                  cp "${inputs.hermes-agent}/.env.example" "$HERMES_HOME/.env"
                  chmod u+w "$HERMES_HOME/.env"
                  echo ">> Created $HERMES_HOME/.env — edit dengan API keys kamu"
                else
                  touch "$HERMES_HOME/.env"
                  echo ">> Created empty $HERMES_HOME/.env"
                fi
              fi

              # .data/hermes/config.yaml
              if [ ! -f "$HERMES_HOME/config.yaml" ]; then
                if [ -f "${inputs.hermes-agent}/cli-config.yaml.example" ]; then
                  cp "${inputs.hermes-agent}/cli-config.yaml.example" "$HERMES_HOME/config.yaml"
                  chmod u+w "$HERMES_HOME/config.yaml"
                  echo ">> Created $HERMES_HOME/config.yaml"
                fi
              fi

              # bin/.env — source file utama (edit di sini, sync ke .data/hermes/)
              if [ ! -f "$PRJ_ROOT/bin/.env" ]; then
                mkdir -p "$PRJ_ROOT/bin"
                cat > "$PRJ_ROOT/bin/.env" << 'ENVEOF'
# =============================================================================
# bin/.env — Edit file ini. Jalankan bin/sync-env.sh untuk sync ke:
#   .data/hermes/.env  (KEY=VALUE, alias di-resolve otomatis)
#   .data/hermes/config.yaml
#   .data/hermes/skills/metabase/scripts/metabase-setup.py
# =============================================================================

# Model
HERMES_DEFAULT_MODEL="gemini-2.0-flash"
HERMES_INFERENCE_PROVIDER="gemini"

# Google / Gemini
GOOGLE_API_KEY=""
GEMINI_API_KEY="$GOOGLE_API_KEY"
GEMINI_BASE_URL="https://generativelanguage.googleapis.com/v1beta/openai"

# OpenRouter
OPENROUTER_API_KEY=""

# Metabase
MB_URL="http://localhost:3000"
MB_API_KEY=""
MB_USERNAME="hermes@local.com"
MB_PASSWORD="hermes123"
MB_DATABASE_ID="1"

# Telegram
TELEGRAM_BOT_TOKEN=""
TELEGRAM_ALLOWED_USERS=""

# Hermes
HERMES_METABASE_INTEGRATION="enabled"
HERMES_AUTO_SETUP="true"
ENVEOF
                chmod u+w "$PRJ_ROOT/bin/.env"
                echo ">> Created $PRJ_ROOT/bin/.env — isi API keys lalu jalankan bin/sync-env.sh"
              fi

              # Symlink ~/.hermes → project (Hermes hardcode ke ~/.hermes)
              ${hermesSymlink}

              # Source env ke shell session ini
              ${hermesSourceEnv}

              echo ""
              echo "Hermes Agent + Metabase Integration dev shell"
              echo "  HERMES_HOME     = $HERMES_HOME"
              echo "  HERMES_ENV_FILE = $HERMES_ENV_FILE"
              echo "  Metabase DB     = $MB_DB_FILE"
              echo "  Metabase URL    = http://localhost:3000"
              echo "  Model           = ''${HERMES_DEFAULT_MODEL:-tidak diset}"
              echo ""
              echo "Commands:"
              echo "  hermes                 — interactive CLI chat"
              echo "  hermes gateway run     — jalankan gateway (Telegram, dll)"
              echo "  hermes doctor          — cek konfigurasi"
              echo "  bin/sync-env.sh        — sync bin/.env → .data/hermes/ (watch mode)"
              echo "  bin/sync-env.sh --once — sync sekali"
              echo "  bin/test-connection.sh — test connection api"
              echo "  nix run .#hermes       — jalankan semua process (gateway + metabase)"
              echo ""
            '';
          };

          process-compose.hermes = {
            settings.processes = {

              # ------------------------------------------------------------------
              # 0. Sync env — jalankan pertama sebelum semua process
              # ------------------------------------------------------------------
              sync-env = {
                command = pkgs.writeShellScriptBin "sync-env" ''
                  set -euo pipefail
                  ${hermesEnvSetup}
                  SYNC_SCRIPT="$PRJ_ROOT/bin/sync-env.sh"
                  if [ ! -f "$SYNC_SCRIPT" ]; then
                    echo "⚠ bin/sync-env.sh tidak ditemukan"
                    exit 1
                  fi
                  bash "$SYNC_SCRIPT" --once
                '';
                availability.restart = "no";
              };

              # ------------------------------------------------------------------
              # 1. Metabase server
              # ------------------------------------------------------------------
              metabase = {
                command = pkgs.writeShellScriptBin "metabase-run" ''
                  set -euo pipefail
                  ${hermesEnvSetup}
                  ${hermesSourceEnv}

                  # Metabase internal database (H2)
                  export MB_DB_TYPE=h2
                  export MB_DB_FILE="$MB_DB_FILE"

                  # Jetty
                  export MB_JETTY_PORT=3000
                  export MB_JETTY_HOST=0.0.0.0

                  export MB_EMOJI_IN_LOGS=false
                  export MB_ANON_TRACKING_ENABLED=false
                  export JAVA_TOOL_OPTIONS="-Xmx512m"

                  mkdir -p "$(dirname "$MB_DB_FILE")"
                  mkdir -p "$MB_PLUGINS_DIR"
                  exec ${pkgs.metabase}/bin/metabase
                '';
                readiness_probe = {
                  http_get = {
                    host = "127.0.0.1";
                    port = 3000;
                    path = "/api/health";
                  };
                  initial_delay_seconds = 30;
                  period_seconds = 10;
                };
                depends_on.sync-env.condition = "process_completed_successfully";
                availability.restart = "on_failure";
              };

              # ------------------------------------------------------------------
              # 2. Metabase setup — jalankan setelah Metabase healthy
              # ------------------------------------------------------------------
              metabase-setup = {
                command = pkgs.writeShellScriptBin "metabase-setup" ''
                  set -euo pipefail
                  ${hermesEnvSetup}
                  ${hermesSourceEnv}

                  SETUP_SCRIPT="$HERMES_HOME/skills/metabase/scripts/metabase-setup.py"

                  if [ ! -f "$SETUP_SCRIPT" ]; then
                    echo "⚠ Setup script tidak ditemukan: $SETUP_SCRIPT"
                    echo "  Jalankan bin/sync-env.sh untuk men-sync script dari bin/"
                    exit 1
                  fi

                  exec ${pkgs.python3}/bin/python3 "$SETUP_SCRIPT"
                '';
                depends_on.metabase.condition = "process_healthy";
                availability.restart = "no";
              };

              # ------------------------------------------------------------------
              # 3. Hermes gateway — jalankan setelah setup selesai
              # ------------------------------------------------------------------
              hermes-gateway = {
                command = pkgs.writeShellScriptBin "hermes-gateway" ''
                  set -euo pipefail
                  ${hermesEnvSetup}
                  ${hermesSourceEnv}

                  # Symlink ~/.hermes → project (Hermes hardcode ke ~/.hermes)
                  ${hermesSymlink}

                  # Reset auth.json supaya credential pool di-rebuild dari env
                  ${hermesResetAuth}

                  exec ${hermes}/bin/hermes gateway run
                '';
                depends_on.metabase-setup.condition = "process_completed_successfully";
                readiness_probe = {
                  exec.command = "${hermes}/bin/hermes gateway status";
                  initial_delay_seconds = 5;
                  period_seconds = 30;
                };
                availability.restart = "on_failure";
              };

            };
          };
        };
    };
}
