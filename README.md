# hermes

AI agent with Telegram gateway and Metabase analytics, powered by [NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent).

Everything runs project-level. Nothing touches `~/`.

## requirements

- [nix](https://nixos.org/) with flakes enabled

## quickstart

```sh
nix develop
# edit bin/.env with your API keys and TELEGRAM_BOT_TOKEN
$EDITOR bin/.env
hermes doctor
```

## configuration

### API Keys Setup

Edit `bin/.env` and configure API keys for your preferred providers:

```bash
# Primary providers (choose one or more)
export OPENROUTER_API_KEY="sk-or-v1-your-actual-key"
export ANTHROPIC_API_KEY="sk-ant-api03-your-actual-key"
export GOOGLE_API_KEY="your-actual-google-key"

# Other providers (optional)
export OLLAMA_API_KEY="your-ollama-key"
export GLM_API_KEY="your-z-ai-key"
export KIMI_API_KEY="sk-kimi-your-key"
```

### Default Model

The system is pre-configured with:
- **Default Model**: `anthropic/claude-opus-4.6`
- **Provider**: `auto` (auto-detects from available API keys)

To change the default model, edit `bin/.env`:
```bash
export HERMES_DEFAULT_MODEL="your-preferred-model"
export HERMES_INFERENCE_PROVIDER="openrouter"  # or anthropic, gemini, etc.
```

### Test Configuration

```bash
bin/test-config.sh
```

This will show which API keys are configured and which need to be set.

## usage

```sh
hermes                    # interactive cli chat
hermes gateway run        # telegram gateway (foreground)
./bin/env.sh              # load environment
nix run .#hermes          # process-compose: gateway + metabase + integration
```

metabase is available at `http://localhost:3000` when running via process-compose.

## file structure

```
.data/
├── hermes/              # HERMES_HOME
│   ├── .env            # detailed API configs
│   ├── config.yaml     # model & provider settings
│   └── ...
└── metabase/
    ├── metabase.db
    └── plugins/
bin/
├── .env                # main env file (sources .data/hermes/.env)
├── env.sh              # env loading script
└── ...
test-config.sh          # configuration test script
```

## supported providers

| Provider | Environment Variable | Status |
|----------|---------------------|---------|
| OpenRouter | `OPENROUTER_API_KEY` | ✅ Primary |
| Anthropic | `ANTHROPIC_API_KEY` | ✅ Primary |
| Google Gemini | `GOOGLE_API_KEY` | ✅ Ready |
| Ollama Cloud | `OLLAMA_API_KEY` | ✅ Ready |
| z.ai/GLM | `GLM_API_KEY` | ✅ Ready |
| Kimi/Moonshot | `KIMI_API_KEY` | ✅ Ready |
| GitHub Copilot | `GITHUB_TOKEN` | ✅ Ready |
| And 10+ more... | See `bin/.env` | ✅ Ready |

## telegram setup

```sh
export TELEGRAM_BOT_TOKEN=<from @BotFather>
export TELEGRAM_ALLOWED_USERS=<comma-separated user ids>
```

## metabase integration

The system automatically:
- Sets up Metabase user account
- Creates analytics database
- Builds sample dashboards
- Configures permissions

Access Metabase at `http://localhost:3000` with:
- Username: `hermes@local.com`
- Password: `hermes123`
│   ├── state.db         # sessions (sqlite)
│   ├── memories/
│   ├── cron/
│   ├── logs/
│   └── ...
└── metabase/
    └── metabase.db      # metabase h2 database
```

## license

MIT
