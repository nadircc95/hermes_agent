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
        in
        {
          devShells.default = pkgs.mkShell {
            packages = [
              hermes
              pkgs.metabase
              pkgs.process-compose
              (pkgs.python3.withPackages (ps: with ps; [
                requests
              ]))
            ];

            shellHook = ''
              export PRJ_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
              export HERMES_HOME="$PRJ_ROOT/.data/hermes"
              export MB_DB_FILE="$PRJ_ROOT/.data/metabase/metabase.db"
              export MB_PLUGINS_DIR="$PRJ_ROOT/.data/metabase/plugins"
              export HERMES_ENV_FILE="$PRJ_ROOT/bin/.env"

              mkdir -p "$HERMES_HOME"/{cron,sessions,logs,hooks,memories,skills,plans,workspace}
              mkdir -p "$PRJ_ROOT/.data/metabase/plugins"
              mkdir -p "$PRJ_ROOT/bin"

              # Copy config templates if missing
              if [ ! -f "$HERMES_HOME/.env" ]; then
                cp "${inputs.hermes-agent}/.env.example" "$HERMES_HOME/.env"
                chmod u+w "$HERMES_HOME/.env"
                echo ">> Created $HERMES_HOME/.env — edit with your API keys and TELEGRAM_BOT_TOKEN"
              fi
              
              if [ ! -f "$HERMES_HOME/config.yaml" ]; then
                cp "${inputs.hermes-agent}/cli-config.yaml.example" "$HERMES_HOME/config.yaml"
                chmod u+w "$HERMES_HOME/config.yaml"
                echo ">> Created $HERMES_HOME/config.yaml"
              fi

              if [ ! -f "$HERMES_ENV_FILE" ]; then
                cat > "$HERMES_ENV_FILE" << EOF
                # Main environment file for Hermes + Metabase integration
                # This file sources the detailed config from .data/hermes/.env

                # Source the main Hermes config
                if [ -f "\$HERMES_HOME/.env" ]; then
                  set -a
                  source "\$HERMES_HOME/.env"
                  set +a
                fi

                # Metabase connection settings
                export MB_URL="http://localhost:3000"
                export MB_API_KEY=""
                export MB_USERNAME="hermes@local"
                export MB_PASSWORD="hermes123"

                # Telegram integration settings
                export TELEGRAM_BOT_TOKEN="''${TELEGRAM_BOT_TOKEN:-}"
                export TELEGRAM_ALLOWED_USERS="''${TELEGRAM_ALLOWED_USERS:-}"

                # Additional integration settings
                export HERMES_METABASE_INTEGRATION="enabled"
                EOF
                chmod u+w "$HERMES_ENV_FILE"
                echo ">> Created $HERMES_ENV_FILE — main env file that connects to Hermes config"
              fi

              echo ""
              echo "Hermes Agent + Metabase Integration dev shell"
              echo "  HERMES_HOME     = $HERMES_HOME"
              echo "  HERMES_ENV_FILE = $HERMES_ENV_FILE"
              echo "  Metabase DB     = $MB_DB_FILE"
              echo "  Metabase URL    = http://localhost:3000"
              echo ""
              echo "Commands:"
              echo "  hermes                    — interactive CLI chat"
              echo "  hermes gateway run        — run gateway (Telegram, etc.)"
              echo "  hermes doctor             — check configuration"
              echo "  ./bin/env.sh              — load environment"
              echo "  nix run .#hermes          — process-compose (gateway + metabase + integration)"
              echo ""
            '';
          };

          process-compose.hermes = {
            settings.processes = {
              hermes-gateway = {
                command = pkgs.writeShellScriptBin "hermes-gateway" ''
                  set -euo pipefail
                  PRJ_ROOT="$(${pkgs.git}/bin/git rev-parse --show-toplevel 2>/dev/null || pwd)"
                  HERMES_ENV_FILE="$PRJ_ROOT/bin/.env"
                  set -a
                  [ -f "$HERMES_ENV_FILE" ] && source "$HERMES_ENV_FILE"
                  set +a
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

              metabase = {
                command = pkgs.writeShellScriptBin "metabase-run" ''
                  set -euo pipefail
                  PRJ_ROOT="$(${pkgs.git}/bin/git rev-parse --show-toplevel 2>/dev/null || pwd)"
                  export MB_DB_FILE="$PRJ_ROOT/.data/metabase/metabase.db"
                  export MB_DB_TYPE=h2
                  export MB_PLUGINS_DIR="$PRJ_ROOT/.data/metabase/plugins"
                  export MB_JETTY_PORT=3000
                  export MB_JETTY_HOST=0.0.0.0
                  export MB_EMOJI_IN_LOGS=false
                  export MB_ANON_TRACKING_ENABLED=false
                  export JAVA_TOOL_OPTIONS="-Xmx512m"
                  mkdir -p "$PRJ_ROOT/.data/metabase/plugins"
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
                availability.restart = "on_failure";
              };

              metabase-setup = {
                command = pkgs.writeShellScriptBin "metabase-setup" ''
                  set -euo pipefail
                  PRJ_ROOT="$(${pkgs.git}/bin/git rev-parse --show-toplevel 2>/dev/null || pwd)"
                  HERMES_ENV_FILE="$PRJ_ROOT/bin/.env"
                  set -a
                  [ -f "$HERMES_ENV_FILE" ] && source "$HERMES_ENV_FILE"
                  set +a
                  exec ${pkgs.python3}/bin/python3 "$HERMES_HOME/skills/metabase/scripts/metabase-setup.py"
                '';
                depends_on.metabase.condition = "process_healthy";
                availability.restart = "no";
              };
            };
          };
        };
    };
}
