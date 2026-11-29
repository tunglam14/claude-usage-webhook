# usage-webhook: design

Status: implemented in v0.2.0 (2026-11-29).

## Intent
Collect Claude Code plan usage (5-hour and weekly limit %, reset times) on a schedule and POST it as stable JSON to a webhook. The webhook is a hub: downstream systems (Telegram alerts, Ubuntu/macOS widgets, history storage) consume it. Must keep updating while Claude Code is closed. Easy install from GitHub as a Claude Code plugin. One machine may run several Claude Code accounts, each tracked separately.

## Goals / non-goals
- Goals: plan-limit data (not token/cost logs); runs even with Claude closed; Linux + macOS; one-command setup; generic versioned JSON; several accounts per machine without interference; never leak the OAuth token.
- Non-goals: Telegram bot, widgets, storage (downstream; examples only: one widget, one n8n receiver workflow in `examples/n8n/`); token/cost accounting from local logs; installing dependencies (`jq`, `curl`): setup only reports the install command.
- Anti-goals: refreshing the OAuth token in the background (rotating the refresh token could log Claude Code out); mixing one account's data into another account's payload.

## Approaches considered
1. **Bash + curl + jq collector, plugin command installs an OS scheduler (systemd user timer / cron / launchd), plus a SessionStart hook.** Chosen: no build step, light, works on both OSes.
2. Go/Rust daemon distributed via releases: more robust, but heavy for a single API call.
3. Claude Code hooks only: rejected, no updates while Claude is closed.

For several accounts:
- **One scheduler, per-profile config/cache (chosen):** one thing to install and remove; the collector loops over profiles.
- One scheduler per profile: rejected, more units/plists to manage for no gain.

## Decisions

### Data source and auth
- `GET https://api.anthropic.com/api/oauth/usage` with the Claude Code OAuth token and `anthropic-beta: oauth-2025-04-20` (verified working 2026-11-29). Unofficial; may change.
- Token read fresh each run from `<claude dir>/.credentials.json` or the macOS Keychain. A running Claude Code (e.g. in tmux) keeps it refreshed. On expiry or failure: `status` ≠ `ok`, last good numbers sent with `stale: true`.
- Account info (`account`) comes only from `<claude dir>/.claude.json`; `~/.claude.json` is used only for the default dir `~/.claude`.

### Profiles
- A profile = one Claude Code config dir (`CLAUDE_CONFIG_DIR`, default `~/.claude`) = one account. Name derived from the dir (`~/.claude-work` → `claude-work`), override with `--profile`. A dir can belong to only one profile and vice versa; conflicts are refused with a clear error.
- Per profile: webhook URL, header, cache, lock, throttle, log. Global: interval (single scheduler).
- Setup run in a session adds or updates the profile for that session's `CLAUDE_CONFIG_DIR`. Re-running prints what changed (URL host, header added/removed/changed, interval) or "nothing changed". Omitted options keep current values; `--header ''` clears the header.
- Uninstall removes one profile, or everything; removing the last profile removes the scheduler.
- SessionStart hook sends only the current session's profile, throttled to once a minute per profile; no-op if that account has no profile.
- v0.1 single-config installs migrate automatically (by the hook, setup, status or the collector) into a profile named after their config dir.

### Files
| Path | Content |
|---|---|
| `~/.config/claude-usage-webhook/settings` | `INTERVAL_MINUTES` |
| `~/.config/claude-usage-webhook/<profile>/config` | `WEBHOOK_URL`, `WEBHOOK_HEADER`, `CLAUDE_CONFIG_DIR` (mode 600) |
| `~/.cache/claude-usage-webhook/<profile>/last.json` | latest payload |
| `~/.cache/claude-usage-webhook/all.json` | `{updated, profiles: [last.json…]}` for widgets |
| `~/.local/share/claude-usage-webhook/{collect,lib}.sh` | stable copy run by the scheduler (plugin cache path changes per version; the hook re-copies) |

### Payload
Schema 1 (see README): host, user, os, `profile`, `account`, status/error/stale, plan/tier, `token_expires_at`, `five_hour`, `seven_day`, `seven_day_opus`, `seven_day_sonnet`, the API's `limits` array, `extra_usage`. New fields may be added; `schema` changes only on breaking changes.

### Naming
Plugin `usage-webhook`, marketplace `tunglam14` (names starting with `claude-` are reserved); repo `tunglam14/claude-usage-webhook`.

## Left open
- macOS path (launchd, Keychain lookup incl. suffixed service names for custom config dirs) is untested on real hardware.
- Webhook authentication is optional and only a static header.
