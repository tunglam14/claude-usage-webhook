# usage-webhook for Claude Code

Send your Claude Code **plan usage** (5-hour session limit, weekly limit, reset times) to any webhook as JSON, on a schedule, **even when Claude Code is closed**. Use the webhook as a hub to drive Telegram alerts, desktop widgets on Ubuntu/macOS, dashboards or a usage history store.

> Unofficial. It reads the same usage endpoint that Claude Code's `/usage` screen uses (`api.anthropic.com/api/oauth/usage`), which is undocumented and may change.

## Install

In Claude Code:

```
/plugin marketplace add tunglam14/claude-usage-webhook
/plugin install usage-webhook@tunglam14
/usage-webhook:setup https://your-webhook.example.com/claude 5
```

`setup` takes `<webhook-url> [interval-minutes=5] [header]`. The optional header is sent with every POST so the receiver can authenticate, e.g.:

```
/usage-webhook:setup https://n8n.example.com/webhook/claude 5 X-Webhook-Secret: abc123
```

Other commands:

| Command | What it does |
|---|---|
| `/usage-webhook:status` | scheduler state, masked config, last payload, recent log (`status now` sends one immediately) |
| `/usage-webhook:uninstall` | removes the scheduler, config and cache |

Requirements: `bash`, `curl`, `jq` (`apt install jq` / `brew install jq`; macOS 15+ ships `jq`). You must be logged in to Claude Code with a claude.ai account (Pro/Max/Team/Enterprise); API-key users have no plan limits.

## How it works

- `setup` copies `scripts/collect.sh` to `~/.local/share/claude-usage-webhook/` and installs a scheduler that runs it every N minutes:
  - **Linux:** a systemd user timer, or a cron line when systemd `--user` is not available. If the timer should keep running after you log out, run `sudo loginctl enable-linger $USER`.
  - **macOS:** a launchd agent (`~/Library/LaunchAgents/io.github.tunglam14.claude-usage-webhook.plist`).
- Each run reads Claude Code's OAuth access token from `$CLAUDE_CONFIG_DIR/.credentials.json` (Linux) or the macOS Keychain, calls the usage endpoint, and POSTs the payload. It retries 3 times.
- The token is never written to logs, cache or the payload. The collector does **not** refresh the token: a running Claude Code keeps it fresh. If Claude Code stays closed past the token's expiry, the collector sends `status: "auth_expired"` with the last known numbers (`stale: true`) until you open Claude Code again.
- A `SessionStart` hook sends one update when you open Claude Code, at most once a minute, in the background. It also keeps the installed collector in sync with plugin updates.
- The latest payload is always written to **`~/.cache/claude-usage-webhook/last.json`**, so local widgets can read it without going through the webhook.

Config lives in `~/.config/claude-usage-webhook/config` (mode 600). Logs are in `~/.cache/claude-usage-webhook/collect.log`.

## Payload (schema 1)

`POST` with `Content-Type: application/json`:

```json
{
  "schema": 1,
  "source": "claude-usage-webhook",
  "version": "0.1.0",
  "ts": "2026-11-29T09:33:09Z",
  "ts_epoch": 1795944789,
  "host": "my-laptop",
  "user": "lam",
  "os": "Linux",
  "account": { "email": "me@example.com", "org": "Example", "org_id": "…", "account_id": "…" },
  "status": "ok",
  "error": null,
  "stale": false,
  "last_ok_ts": "2026-11-29T09:33:09Z",
  "plan": "team",
  "tier": "default_raven",
  "token_expires_at": "2026-11-29T17:19:12Z",
  "five_hour": { "pct": 6.0, "resets_at": "2026-11-29T13:59:59.669364+00:00" },
  "seven_day": { "pct": 38.0, "resets_at": "2026-11-30T03:59:59.669385+00:00" },
  "seven_day_opus": null,
  "seven_day_sonnet": null,
  "limits": [
    { "kind": "session", "group": "session", "percent": 6, "severity": "normal", "resets_at": "…", "is_active": false },
    { "kind": "weekly_all", "group": "weekly", "percent": 38, "severity": "normal", "resets_at": "…", "is_active": true }
  ],
  "extra_usage": { "enabled": false, "utilization": null, "used_credits": null, "monthly_limit": null, "currency": "USD" }
}
```

| Field | Meaning |
|---|---|
| `status` | `ok`, `auth_expired`, `no_credentials`, `api_error`, `network_error` |
| `stale` | `true` when this run failed and the usage numbers are from `last_ok_ts` |
| `five_hour` / `seven_day` | `pct` is utilization 0–100; `resets_at` is ISO 8601 UTC |
| `limits` | the API's own normalized list (with `severity`); prefer it for future-proof consumers |
| `token_expires_at` | when the current access token expires; useful for an "open Claude Code" reminder |
| `account` | who this is, for aggregating several people or machines; `null` if not found |

New fields may be added; `schema` changes only on breaking changes.

## Ideas for consumers

- **Telegram alert:** in n8n, Node-RED or a small server, send a message when `five_hour.pct >= 80` or `status != "ok"`, and again when `resets_at` passes.
- **Desktop widget:** see [`examples/widget.sh`](examples/widget.sh), a plugin for [xbar](https://xbarapp.com)/[SwiftBar](https://swiftbar.app) (macOS) and [Argos](https://github.com/p-e-w/argos) (GNOME/Ubuntu) that reads `last.json`.
- **History:** store every payload in a database and chart utilization over time.

## Tiếng Việt (tóm tắt)

Plugin gửi usage gói Claude Code (giới hạn 5 giờ, giới hạn tuần, giờ reset) lên webhook theo chu kỳ, kể cả khi Claude Code đang tắt. Cài đặt:

```
/plugin marketplace add tunglam14/claude-usage-webhook
/plugin install usage-webhook@tunglam14
/usage-webhook:setup <webhook-url> [số-phút=5] [header]
```

Dữ liệu mới nhất luôn có ở `~/.cache/claude-usage-webhook/last.json` để widget đọc trực tiếp. Xem trạng thái bằng `/usage-webhook:status`, gỡ bằng `/usage-webhook:uninstall`.

## License

MIT
