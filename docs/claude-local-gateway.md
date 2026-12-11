# Use Claude with a project

| What you want | Use | What you need |
| --- | --- | --- |
| **Use your Claude Pro subscription** | [Claude Code](#start-with-claude-pro) | Claude Code and your Claude.ai login |
| **Use Claude inside Codex** | [The local gateway](#optional-setup-for-claude-inside-codex) | Codex Contexts, Docker, Cosign for setup, and funded Claude Console API access |

## Start with Claude Pro

For subscription usage, open the same project in Claude Code. On a Mac with
Homebrew, install the client and sign in once.

```bash
brew install --cask claude-code
claude auth login
claude auth status --text
```

Choose the **Claude.ai** account with your subscription. In your project
directory, run `claude`. You can also sign in with that account in the official
Claude Code extension for VS Code. Keep `ANTHROPIC_API_KEY` unset in Claude
Code's environment so it uses your plan. The subscription workflow needs no
gateway or Docker containers.
[Claude Code installation](https://code.claude.com/docs/en/setup) · [Claude Code subscription sign-in](https://support.claude.com/en/articles/11145838-use-claude-code-with-your-pro-max-or-ultra-plan) · [API key precedence](https://support.claude.com/en/articles/12304248-manage-api-key-environment-variables-in-claude-code)

## Optional setup for Claude inside Codex

The model connection is **Codex → LiteLLM on your computer → Anthropic**.
LiteLLM translates Codex's Responses API requests into Anthropic Messages API
requests. This is the workaround that lets Codex use Claude. Anthropic receives
the prompts, code excerpts and tool results included in the model request.
Usage draws from the Claude Console organization that issued your API key.
[Codex gateway requirements](https://learn.chatgpt.com/docs/enterprise/gateway-compatibility) · [LiteLLM Responses bridge](https://docs.litellm.ai/docs/response_api) · [Claude API billing](https://support.claude.com/en/articles/8977456-how-do-i-pay-for-my-claude-api-usage)

**Keep Docker running while you use `claude-local`.** On Mac, Docker Desktop
runs LiteLLM and Postgres in the background. You can close Terminal after
starting them. Start Docker and the gateway before opening Codex.

### Which client controls skills and tools?

With `codex-home run claude-local`, Claude answers inside a **Codex** session.
Codex supplies the session instructions, discovers skills, runs tools, applies
permissions, and saves the chat in the selected Codex home. Use
`codex-home share-skills claude-local` if you want to link your personal Codex
skills into that home. Codex can also discover skills in project and user
directories. [Skill discovery and sharing](skills.md#skill-discovery-boundaries) · [Gateway and tool boundaries](https://learn.chatgpt.com/docs/enterprise/gateway-compatibility#data-and-tool-boundaries)

Running `claude` opens **Claude Code**, which has its own prompts, tools,
permissions, and skill discovery. It loads project skills from `.claude/skills/`
and follows its own rules for `CLAUDE.md` and `AGENTS.md`. The same Claude model
can behave differently in the two clients because each supplies its own
instructions and executes tools differently.
[Claude Code skills](https://code.claude.com/docs/en/skills) · [Claude Code project instructions](https://code.claude.com/docs/en/memory)

### 1. Install the prerequisites

| Requirement | What to do |
| --- | --- |
| **Codex Contexts and Codex** | Follow [Installation](../INSTALLATION.md). Put the checkout's `bin/` on `PATH` so both `codex-home` and `claude-gateway` are available. For the model picker, use Codex CLI 0.159 or newer or a current Codex extension. [Catalog requirements](https://docs.litellm.ai/docs/proxy/client_setup/codex_cli#4-let-codex-list-the-gateways-models-and-service-tiers) |
| **Docker Desktop on macOS** | [Install and open Docker Desktop](https://docs.docker.com/desktop/setup/install/mac-install/). Wait for the engine to start. The gateway uses a local Docker Engine 28+ and the Compose plugin. [Loopback publishing](https://docs.docker.com/engine/network/port-publishing/) |
| **Cosign and OpenSSL** | Run `brew install cosign` on macOS, or use the [Cosign installer for your system](https://docs.sigstore.dev/cosign/system_config/installation/). Cosign verifies the gateway image during first setup. The system `openssl` command generates local passwords. |
| **Claude Console API access** | Select the intended organization in [Console Billing](https://platform.claude.com/spending/billing), make sure it has usable API credits, and [create a Developer API key](https://platform.claude.com/docs/en/get-api-key) in the intended workspace. |

You can use Docker Engine and Compose on Linux with a local Unix-socket context.
Use your browser to open the admin page when this guide shows macOS's `open`
command.

If your Claude plan includes API credits, claim them by linking a Console
organization from Claude.ai's **Organization settings → Billing → API credits**.
Check the credits in that Console organization and use a key issued there.
Claude.ai's **Usage** settings control extra usage in the Claude product.
[Claim included API credits](https://platform.claude.com/docs/en/about-claude/api-credits-for-subscribers#claim-your-credits) · [Team extra usage](https://support.claude.com/en/articles/12005970-manage-usage-credits-for-team-and-seat-based-enterprise-plans)

### 2. Set up and start the gateway

Run these in Terminal after installing the prerequisites. If you already set up
`~/.local/share/codex-claude-gateway` with the earlier guide, start at
`claude-gateway status`. If the containers are stopped, run
`claude-gateway start`.

```bash
claude-gateway setup && claude-gateway start
```

`setup` verifies the published LiteLLM v1.113.2 image with Cosign. It copies
the [Compose template](../config/claude-gateway/compose.yaml) and writes
a private `.env` in `~/.local/share/codex-claude-gateway/`. This generates
the admin password, the encryption salt, and the database password.
`start` downloads the pinned images if needed and runs the two containers
in the background. This is the LiteLLM and Postgres installation step.
[LiteLLM v1.113.2](https://github.com/BerriAI/litellm/releases/tag/v1.113.2) · [LiteLLM image signatures](https://docs.litellm.ai/docs/proxy/docker_image_security) · [Compose start](https://docs.docker.com/reference/cli/docker/compose/up/)

Run `claude-gateway status` and wait for **Gateway ready**. If it is still
starting, wait a few seconds and retry. Then open
[the local LiteLLM Admin UI](http://127.0.0.1:4000/ui) in your browser, or run
this in Terminal on macOS.

```bash
claude-gateway status && open "http://127.0.0.1:4000/ui"
```

| What is running | What it does |
| --- | --- |
| **Docker Desktop / Docker Engine** | Keeps the containers running after Terminal closes. Start it before using the gateway. |
| **LiteLLM** | Listens on `127.0.0.1:4000` and sends model requests to Anthropic. Codex connects at `http://127.0.0.1:4000/v1`. |
| **Postgres** | Stores the model deployment, the gateway keys and usage records in a Docker volume. Compose publishes no Postgres port. |

### 3. Add the model and create the Codex key

| Credential | Where it goes |
| --- | --- |
| **LiteLLM master key** | The password for the local Admin UI user `admin`. Find `LITELLM_MASTER_KEY` in the gateway's private `.env`. |
| **Claude Console Developer API key** | The **API Key** field on the Anthropic model in the local Admin UI. |
| **LiteLLM virtual key** | The hidden `codex-home set-key claude-local` prompt. `LITELLM_API_KEY` is the name of this credential entry. |

1. Sign in to the local Admin UI as **admin**. To view the generated password,
   run `less "$HOME/.local/share/codex-claude-gateway/.env"` in a private
   terminal. Copy the value after `LITELLM_MASTER_KEY=` and press **q** to
   close the file. [LiteLLM Admin UI login](https://docs.litellm.ai/docs/proxy/ui)
2. Go to **Models + Endpoints → Add Model**. Choose **Anthropic** and select a
   model available in your Console workspace. Choose mode **Chat** if asked.
   Set the public model name to **`claude-local`** and enter your Claude Console
   Developer API key. Run **Test Connect**, then save the model. This test can
   use API credits. [Available Claude models](https://platform.claude.com/docs/en/models/overview) · [Add a LiteLLM model](https://docs.litellm.ai/docs/proxy/docker_quick_start#3-add-your-first-model)
3. Go to **Virtual Keys → Create New Key**. Choose **AI APIs**, limit model
   access to **`claude-local`**, then save the generated virtual key for the
   next step. [Virtual key model access](https://docs.litellm.ai/docs/proxy/access_management/llm#give-an-application-access)

### 4. Connect Codex and check the model picker

```bash
codex-home create-claude-local
codex-home show claude-local
codex-home set-key claude-local
codex-home models claude-local
```

Enter the **LiteLLM virtual key** at the hidden prompt. The preset configures
the loopback Responses URL and authenticated model catalog automatically.
`models` should list `claude-local`. It checks key and model access without
calling Claude. If you already have the identity, skip `create-claude-local`
and `set-key` unless you need to replace the key.

Launch from your project with `codex-home run claude-local`. Check **`/status`**
for the active model and **`/model`** to switch among the models allowed by
your LiteLLM key. `claude-local` is the starting model. If it is the only
model you gave the key access to, it will be the only option.
[Codex catalog discovery](https://learn.chatgpt.com/docs/enterprise/roll-out-a-gateway#implement-the-catalog-endpoint)

#### Add more models to the picker

1. In LiteLLM, add one deployment per Claude model you want to pick. Give
   each a different public name, such as `claude-haiku-local` or
   `claude-opus-local`. Keep `claude-local` for the starting model.
2. Under **Virtual Keys**, edit the key you saved in Codex. In **Models**,
   select `claude-local` and the additional names. If the key belongs to a
   team, allow those models on the team too. Saving the allowlist lets you
   keep using the same key and Codex identity.
3. Run `codex-home models claude-local` to check the allowed names. Relaunch
   the identity and open **`/model`**. Allow up to five minutes for a cached
   catalog to refresh. Test the tool and follow-up behavior for each model
   you plan to use.
   [Change LiteLLM model access](https://docs.litellm.ai/docs/proxy/access_management/llm#change-or-remove-access) · [Codex catalog requirements](https://learn.chatgpt.com/docs/enterprise/gateway-compatibility#model-routing-and-metadata)

The picker chooses a model on the current provider. For a direct ChatGPT or
OpenAI connection, launch that provider's separate identity from the project.
[Switch a project's identity](projects-vscode.md#change-or-remove-a-folders-codex-context)

<details>
<summary>Repair the picker on an earlier claude-local identity</summary>

Use `codex-home show claude-local` to locate its `config.toml`. Add the
following line to the existing `[model_providers.claude-local]` table.

```toml
model_catalog_url = "http://127.0.0.1:4000/v1/models"
```

Set `api_key_model_discovery = true` in the existing `[features]` table or
create that table once. If you want live discovery and have a top-level
`model_catalog_json` setting, remove that assignment. It takes precedence over
the URL. Relaunch Codex with the `claude-local` identity. The picker can cache
results for up to five minutes.
[LiteLLM catalog troubleshooting](https://docs.litellm.ai/docs/proxy/client_setup/codex_cli)

</details>

### 5. Verify a conversation and attach it to a project

Before using project data, open an empty Git repository and launch
`codex-home run claude-local --sandbox workspace-write`. Ask Codex to use a
tool to write `CODEX-CLAUDE-OK` to `codex-smoke.txt`. Check that the tool
succeeds and the reply streams and finishes. In the same chat, ask Codex to
recall the marker without reopening the file. These turns consume API credits.
[Gateway test requirements](https://learn.chatgpt.com/docs/enterprise/gateway-compatibility)

From your real project folder, a one-time session uses
`codex-home run claude-local`. To make the folder select the identity, run
`codex-home project claude-local`. Review the generated `.envrc` and VS Code
workspace, then run `direnv allow .` and `codex-home run` in the approved
folder. For an already configured folder, follow
[the switching procedure](projects-vscode.md#change-or-remove-a-folders-codex-context).
For VS Code, launch with `codex-home vscode-project` or the optional
[Finder action](macos-open-with.md#install-the-finder-integration).
[Project setup and approval](projects-vscode.md)

The standalone Codex desktop app also supports gateways. Configure the
loopback URL and the virtual key through the app's **Settings → Model
Providers**, then start a new chat and verify the route. The steps above
configure the named home used by the CLI and the Codex extension.
[Desktop gateway setup](https://learn.chatgpt.com/docs/enterprise/connect-to-a-gateway#configure-the-provider)

## Daily use and storage

- Run `claude-gateway start` when you need a stopped gateway,
  `claude-gateway status` to check it, and `claude-gateway stop` to pause both
  containers. Stop preserves keys and the database volume. On macOS, you can
  enable **Start Docker Desktop when you sign in**. Docker resumes containers
  governed by `unless-stopped` that were not manually stopped.
  [Docker Desktop settings](https://docs.docker.com/desktop/settings-and-maintenance/settings/) · [Docker restart policy](https://docs.docker.com/engine/containers/start-containers-automatically/)
- Codex saves chats in the identity's `sessions/` directory, normally
  `~/.codex-homes/claude-local/sessions/`. From the same project, resume with
  `codex-home run claude-local resume --last`.
  [Codex transcript locations](https://learn.chatgpt.com/docs/reference/troubleshooting#feedback-and-logs)
- LiteLLM stores spend and error metadata separately in Postgres. Leave
  **Store Prompts in Spend Logs** off. If you also want to suppress new
  detailed database logs, LiteLLM supports `disable_spend_logs: true` and
  `disable_error_logs: true` under `general_settings`. These are optional
  gateway settings. They can leave minimal accounting records and apply to
  future logs. Docker service output and Codex session files are separate.
  [LiteLLM logging controls](https://docs.litellm.ai/docs/proxy/ui_logs)
- Keep `.env` private and with its database. It contains the salt needed to
  read saved model credentials and the database password. To retire the
  connection, stop the gateway, revoke the virtual key and Anthropic key, and
  [disconnect the project context](remove-folder-context.md).
  [LiteLLM database-backed model storage](https://docs.litellm.ai/docs/proxy/model_management#database-vs-configyaml-models)

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| `docker: command not found` | Open Docker Desktop and check **Settings → Advanced** for CLI tool installation. Confirm `docker compose version` works in the same terminal. [Docker Desktop settings](https://docs.docker.com/desktop/settings-and-maintenance/settings/) |
| Docker Desktop is manually paused | Resume Docker from its menu or Dashboard before running `claude-gateway status`. |
| Cosign cannot find `docker-credential-desktop` | Check the same Docker Desktop CLI setting. Open a new terminal and verify `command -v docker-credential-desktop` before retrying setup. |
| Connection refused or gateway still starting | Run `claude-gateway start`, then retry `claude-gateway status`. If another service is already using port 4000, free that port before starting the preset gateway. |
| Admin UI rejects the password | Use **admin** and the generated `LITELLM_MASTER_KEY` value from the gateway's `.env`. |
| Codex gets HTTP 401 or 403 | Check the LiteLLM virtual key's expiry, model access and AI API permissions. Use `codex-home set-key claude-local` to replace it. |
| Anthropic says the credit balance is too low | Check [Claude Console Billing](https://platform.claude.com/spending/billing) for the organization that issued the Developer API key. After confirming usable API credits there, retry **Test Connect**. |
| Picker shows only `claude-local` | [Add more model aliases](#add-more-models-to-the-picker) and grant the existing key access to them. |
| Picker shows bundled models | Check `codex-home show claude-local`, then launch through `codex-home run claude-local`. For earlier identities, see the picker repair steps in [step 4](#4-connect-codex-and-check-the-model-picker). |
| Text works but tools or follow-ups fail | Check the `/v1/responses` request metadata in the local Admin UI and repeat the conversation test for that deployment. Responses support can vary by model and gateway release. [Codex gateway compatibility](https://learn.chatgpt.com/docs/enterprise/gateway-compatibility) |

<details>
<summary>Workload identity federation for managed deployments</summary>

For a gateway with a renewable cloud or CI workload identity, Anthropic
Workload Identity Federation can replace the Developer API key. The Console
organization still provides API billing, and Codex still authenticates to
the gateway. Verify tool calls and follow-ups across a token refresh before
using this route.
[Anthropic workload identity federation](https://platform.claude.com/docs/en/manage-claude/workload-identity-federation) · [LiteLLM Anthropic federation setup](https://docs.litellm.ai/docs/providers/anthropic#workload-identity-federation)

</details>
