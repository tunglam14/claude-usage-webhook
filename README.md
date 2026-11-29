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
| `/usage-webhook:status` | scheduler state and, per profile: masked config, last payload, recent log (`status now` sends immediately) |
| `/usage-webhook:uninstall [profile]` | removes one profile, or everything (the scheduler goes with the last profile) |

Running `setup` again updates the existing profile and prints what changed (webhook, header, interval). Options you leave out keep their current value; `--header ''` removes the header.

### Several accounts on one machine (profiles)

Each Claude Code config dir (`CLAUDE_CONFIG_DIR`, default `~/.claude`) is one account and one **profile**, named after the dir (`~/.claude` → `claude`, `~/.claude-work` → `claude-work`; override with `--profile NAME`). Run `/usage-webhook:setup` once in a Claude Code session of each account. Each profile has its own webhook URL, header, cache and lock; one scheduler sends all of them, at a shared interval. Every payload carries `profile` and `account` so the receiver can tell them apart.

Opening Claude Code in several folders with the same account changes nothing: settings are per account, not per folder, and the SessionStart update is throttled to once a minute per profile.

Requirements: `bash`, `curl`, `jq` (`apt install jq` / `brew install jq`; macOS 15+ ships `jq`). You must be logged in to Claude Code with a claude.ai account (Pro/Max/Team/Enterprise); API-key users have no plan limits.

## How it works

- `setup` copies the collector to `~/.local/share/claude-usage-webhook/` and installs one scheduler that runs it every N minutes for every profile:
  - **Linux:** a systemd user timer, or a cron line when systemd `--user` is not available. If the timer should keep running after you log out, run `sudo loginctl enable-linger $USER`.
  - **macOS:** a launchd agent (`~/Library/LaunchAgents/io.github.tunglam14.claude-usage-webhook.plist`).
- Each run reads Claude Code's OAuth access token from `$CLAUDE_CONFIG_DIR/.credentials.json` (Linux) or the macOS Keychain, calls the usage endpoint, and POSTs the payload. It retries 3 times.
- The token is never written to logs, cache or the payload. The collector does **not** refresh the token: a running Claude Code keeps it fresh. If Claude Code stays closed past the token's expiry, the collector sends `status: "auth_expired"` with the last known numbers (`stale: true`) until you open Claude Code again.
- A `SessionStart` hook sends one update for the current session's account when you open Claude Code (at most once a minute, in the background). It also keeps the installed collector in sync with plugin updates and migrates v0.1 installs to profiles.
- Local files, so widgets can read the data without going through the webhook:

| Path | Content |
|---|---|
| `~/.config/claude-usage-webhook/settings` | shared interval |
| `~/.config/claude-usage-webhook/<profile>/config` | webhook URL, header, Claude config dir (mode 600) |
| `~/.cache/claude-usage-webhook/<profile>/last.json` | latest payload of that profile |
| `~/.cache/claude-usage-webhook/<profile>/collect.log` | delivery log |
| **`~/.cache/claude-usage-webhook/all.json`** | `{"updated": …, "profiles": [<last.json of each profile>]}` |

## Payload (schema 1)

`POST` with `Content-Type: application/json`:

```json
{
  "schema": 1,
  "source": "claude-usage-webhook",
  "version": "0.2.0",
  "ts": "2026-11-29T09:33:09Z",
  "ts_epoch": 1795944789,
  "host": "my-laptop",
  "user": "lam",
  "os": "Linux",
  "profile": "claude",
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
| `profile` | local profile name (one per Claude Code config dir on this machine) |
| `account` | who this is, for aggregating several people or machines; `null` if not found |

New fields may be added; `schema` changes only on breaking changes.

## Ready-made n8n receiver

[`examples/n8n/claude-usage.json`](examples/n8n/claude-usage.json) is an n8n workflow you can import as is (*Workflows → Import from File*). It needs a Redis credential and has two branches on the same path:

| Request | What it does |
|---|---|
| `POST /webhook/claude-usage` | stores the payload in Redis under `claude-usage-webhook_<account.email>` (latest payload per account, overwritten each run) |
| `GET /webhook/claude-usage` | returns a JSON array with the latest payload of every account |

1. Import the file, open both Redis nodes and pick your Redis credential (the template ships with a placeholder).
2. Activate the workflow and point the plugin at it: `/usage-webhook:setup https://<your-n8n>/webhook/claude-usage 5`.
3. Read everything back: `curl https://<your-n8n>/webhook/claude-usage`.

The sample data pinned in the workflow is fake. Both webhook nodes ship **without authentication** and the `GET` returns account emails: before exposing n8n to the internet, set *Authentication → Header Auth* on both nodes and pass the same header to `setup` (e.g. `X-Webhook-Secret: …`). The Android widget cannot send that header on `GET`; see [Android home-screen widget](#android-home-screen-widget).

## Android home-screen widget

[`clients/android-widget`](clients/android-widget) is a small Android app (8.0+) with a home-screen widget that shows one line per profile, e.g. `vccorp - 12% / 3h38 - 39% / 0.5d (!)`. It reads the `GET` endpoint of your receiver (the n8n template above works as is), so the phone needs no Claude token:

```
plugin (every N min) --POST--> n8n + Redis <--GET (every 15 min / on tap)-- Android widget
```

- **Install a ready APK:** `adb install -r clients/android-widget/app/build/outputs/apk/debug/app-debug.apk`, or copy the APK to the phone and open it (allow installing unknown apps). The APK is a build output and is not committed.
- **Build it:** JDK 17+ and Android SDK 35, then `cd clients/android-widget && ./gradlew assembleDebug` (or `installDebug`).
- **Configure:** open the *Claude Usage* app to set the receiver URL, text colour and the staleness threshold for the `(!)` mark, then add the widget from the launcher's widget list. The app sends no auth header, so leave the `GET` node open or give it a hard-to-guess path.

Full guide (Vietnamese): [`clients/android-widget/README.md`](clients/android-widget/README.md).

## Ideas for consumers

- **Telegram alert:** in n8n, Node-RED or a small server, send a message when `five_hour.pct >= 80` or `status != "ok"`, and again when `resets_at` passes.
- **Android widget:** see [above](#android-home-screen-widget).
- **Desktop widget:** see [`examples/widget.sh`](examples/widget.sh), a plugin for [xbar](https://xbarapp.com)/[SwiftBar](https://swiftbar.app) (macOS) and [Argos](https://github.com/p-e-w/argos) (GNOME/Ubuntu) that reads `all.json` and shows one line per profile.
- **History:** store every payload in a database and chart utilization over time.

## Tiếng Việt (tóm tắt)

Plugin gửi usage gói Claude Code (giới hạn 5 giờ, giới hạn tuần, giờ reset) lên webhook theo chu kỳ, kể cả khi Claude Code đang tắt. Cài đặt:

```
/plugin marketplace add tunglam14/claude-usage-webhook
/plugin install usage-webhook@tunglam14
/usage-webhook:setup <webhook-url> [số-phút=5] [header]
```

Nhiều tài khoản trên một máy: mỗi `CLAUDE_CONFIG_DIR` là một profile riêng (webhook, cache riêng). Chạy `setup` trong phiên Claude của từng tài khoản. Chạy lại `setup` sẽ cập nhật profile và in ra những gì thay đổi. Dữ liệu cho widget: `~/.cache/claude-usage-webhook/all.json` (mọi profile) hoặc `<profile>/last.json`. Xem trạng thái bằng `/usage-webhook:status`, gỡ một profile bằng `/usage-webhook:uninstall <profile>`.

Có sẵn template n8n để hứng webhook: [`examples/n8n/claude-usage.json`](examples/n8n/claude-usage.json). Import vào n8n, chọn credential Redis cho 2 node Redis rồi bật workflow. `POST /webhook/claude-usage` lưu payload mới nhất của từng tài khoản vào Redis, `GET /webhook/claude-usage` trả về danh sách payload của mọi tài khoản. Nên bật Header Auth cho cả 2 node webhook trước khi public n8n ra internet.

Widget Android: [`clients/android-widget`](clients/android-widget) đọc `GET /webhook/claude-usage` mỗi 15 phút (hoặc khi chạm vào widget) và hiển thị mỗi profile một dòng `% 5h / thời gian reset - % 7 ngày / số ngày còn lại`. Cài nhanh bằng `adb install -r clients/android-widget/app/build/outputs/apk/debug/app-debug.apk` hoặc chép file APK sang điện thoại rồi mở để cài; tự build bằng `./gradlew assembleDebug` (JDK 17+, Android SDK 35). App không gửi header xác thực khi `GET`, nên chỉ bật Header Auth cho node `POST` hoặc đặt path `GET` khó đoán. Hướng dẫn đầy đủ: [`clients/android-widget/README.md`](clients/android-widget/README.md).

## License

MIT
