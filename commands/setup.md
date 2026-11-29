---
description: Configure the webhook URL and schedule for Claude Code usage reports (per account profile)
argument-hint: <webhook-url> [interval-minutes] [header] [--profile name]
allowed-tools: Bash, AskUserQuestion
---

Set up usage-webhook for the Claude Code account of this session. `${CLAUDE_PLUGIN_ROOT}` is this plugin's install directory.

Arguments given: `$ARGUMENTS`

Each Claude Code config dir (one account) is a separate **profile**, named after the dir by default (`~/.claude` → `claude`). Running setup again for the same account updates that profile; running it in a session of another account (different `CLAUDE_CONFIG_DIR`) adds a new profile. One scheduler sends all profiles; the interval is shared.

1. Work out the values:
   - **Webhook URL**: the first argument. If missing and the script below reports `--url is required`, ask the user for it. It must start with `http://` or `https://`.
   - **Interval in minutes**: the second argument if it is a number. Omit it to keep the current interval (default 5).
   - **Header** (optional): e.g. `Authorization: Bearer xyz` or `X-Webhook-Secret: abc`. Omit to keep the current one. If the user asks to remove the header, pass `--header ''`.
   - **Profile** (optional): only if the user gave `--profile NAME`.
2. Run, quoting every value and leaving out options that were not given:
   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/install.sh" --claude-dir "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" --url '<URL>' --interval <N> --header '<HEADER>' --profile '<NAME>'
   ```
   If it says `jq` or `curl` is missing, tell the user the install command for their OS (`sudo apt install jq`, `brew install jq`) and stop. Do not install it yourself.
3. Report briefly: whether the profile was added, updated (list the changes it printed) or unchanged, the schedule, the list of profiles, and the test-run line. Pass on any NOTE. If the status is not `ok`, explain it:
   - `no_credentials`: this account is not logged in to Claude Code with a claude.ai account (API-key users have no plan limits).
   - `auth_expired`: the access token expired; it refreshes the next time Claude Code is used with this account.
   - `api_error` / `network_error`: show the error text.
4. Mention `/usage-webhook:status`, and that local widgets can read `~/.cache/claude-usage-webhook/all.json`.

Never print the contents of any credentials file.
