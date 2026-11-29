# usage-webhook: design

## Intent
Collect Claude Code plan usage (5-hour and weekly limit %, reset times) on a schedule and POST it as stable JSON to a webhook. The webhook is a hub: downstream systems (Telegram alerts, Ubuntu/macOS widgets, history storage) consume it. Must keep updating while Claude Code is closed. Easy install from GitHub as a Claude Code plugin.

## Goals / non-goals
- Goals: plan-limit data (not token/cost logs); runs even with Claude closed; Linux + macOS; one-command setup; generic versioned JSON; never leak the OAuth token.
- Non-goals: Telegram bot, widgets, storage (downstream; one widget example only); token/cost accounting from local logs.
- Anti-goals: refreshing the OAuth token in the background (rotating the refresh token could log Claude Code out).

## Approaches considered
1. **Bash + curl + jq collector, plugin command installs an OS scheduler (systemd user timer / cron / launchd), plus a SessionStart hook.** Chosen: no build step, light, works on both OSes.
2. Go/Rust daemon distributed via releases: more robust, but heavy for a single API call.
3. Claude Code hooks only: rejected, no updates while Claude is closed.

## Decisions
- Data source: `GET https://api.anthropic.com/api/oauth/usage` with the Claude Code OAuth token and `anthropic-beta: oauth-2025-04-20` (verified working 2026-11-29). Unofficial.
- Token: read fresh each run from `$CLAUDE_CONFIG_DIR/.credentials.json` or macOS Keychain. The user keeps Claude Code running (tmux), which keeps it refreshed. On expiry: `status: auth_expired` + last good numbers with `stale: true`.
- Collector is copied to a stable path (`~/.local/share/claude-usage-webhook/`) because the plugin cache path changes per version; the SessionStart hook re-copies it.
- Payload schema 1 (see README), including the API's `limits` array and `account` info for multi-user aggregation.
- Local copy of the latest payload at `~/.cache/claude-usage-webhook/last.json` for widgets.
- Plugin name `usage-webhook` and marketplace `tunglam14` (names starting with `claude-` are reserved); repo `tunglam14/claude-usage-webhook`.
