---
description: Configure the webhook URL and schedule for Claude Code usage reports
argument-hint: <webhook-url> [interval-minutes] [header]
allowed-tools: Bash, AskUserQuestion
---

Set up usage-webhook. `${CLAUDE_PLUGIN_ROOT}` is this plugin's install directory.

Arguments given: `$ARGUMENTS`

1. Work out the values:
   - **Webhook URL** (required): the first argument. If missing, ask the user for it (AskUserQuestion, with an "Other" free-text answer). It must start with `http://` or `https://`.
   - **Interval in minutes**: the second argument if it is a number, otherwise 5.
   - **Header** (optional): anything after that, e.g. `Authorization: Bearer xyz` or `X-Webhook-Secret: abc`. Do not ask for one if it was not given.
2. Run, quoting every value:
   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/install.sh" --url '<URL>' --interval <N> [--header '<HEADER>'] --claude-dir "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
   ```
3. Report to the user, briefly: which scheduler was installed, the interval, and the test-run result line. If it printed a NOTE (e.g. about `loginctl enable-linger`), pass it on. If the status is not `ok`, explain what it means:
   - `no_credentials`: not logged in to Claude Code with a claude.ai account (API-key users have no plan limits).
   - `auth_expired`: the access token expired; it refreshes the next time Claude Code is used.
   - `api_error` / `network_error`: show the error text.
4. Mention that the latest payload is always at `~/.cache/claude-usage-webhook/last.json` for local widgets, and that `/usage-webhook:status` shows the state.

Never print the contents of any credentials file.
