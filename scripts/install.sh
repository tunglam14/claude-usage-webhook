#!/usr/bin/env bash
# Install / reconfigure the periodic collector.
#
# Usage: install.sh --url URL [--interval MINUTES] [--header "Name: value"] [--claude-dir DIR]
#        install.sh --refresh     (re-copy collect.sh only; used by the SessionStart hook)
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
NAME="claude-usage-webhook"
LABEL="io.github.tunglam14.claude-usage-webhook"
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/$NAME"
CONF_FILE="$CONF_DIR/config"
BIN_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/$NAME"
BIN="$BIN_DIR/collect.sh"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/$NAME"

URL="" INTERVAL="" HEADER="" CLAUDE_DIR="" REFRESH=0 HEADER_SET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --url) URL="$2"; shift 2 ;;
    --interval) INTERVAL="$2"; shift 2 ;;
    --header) HEADER="$2"; HEADER_SET=1; shift 2 ;;
    --claude-dir) CLAUDE_DIR="$2"; shift 2 ;;
    --refresh) REFRESH=1; shift ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

copy_bin() {
  mkdir -p "$BIN_DIR"
  cp "$HERE/collect.sh" "$BIN.tmp" && chmod 755 "$BIN.tmp" && mv "$BIN.tmp" "$BIN"
}

if [ "$REFRESH" = 1 ]; then
  [ -f "$CONF_FILE" ] && copy_bin
  exit 0
fi

for dep in jq curl; do
  command -v "$dep" >/dev/null || { echo "ERROR: '$dep' is required. Install it first (apt install $dep / brew install $dep)." >&2; exit 1; }
done

# keep existing values when re-running without them
if [ -f "$CONF_FILE" ]; then
  # shellcheck disable=SC1090
  . "$CONF_FILE"
  [ -z "$URL" ] && URL="${WEBHOOK_URL:-}"
  [ -z "$INTERVAL" ] && INTERVAL="${INTERVAL_MINUTES:-}"
  [ "$HEADER_SET" = 0 ] && HEADER="${WEBHOOK_HEADER:-}"
  [ -z "$CLAUDE_DIR" ] && CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-}"
fi
INTERVAL="${INTERVAL:-5}"
CLAUDE_DIR="${CLAUDE_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}}"

[ -n "$URL" ] || { echo "ERROR: --url is required" >&2; exit 2; }
case "$URL" in http://*|https://*) ;; *) echo "ERROR: URL must start with http:// or https://" >&2; exit 2 ;; esac
case "$INTERVAL" in ''|*[!0-9]*) echo "ERROR: --interval must be a whole number of minutes" >&2; exit 2 ;; esac
[ "$INTERVAL" -ge 1 ] || INTERVAL=1

mkdir -p "$CONF_DIR"; chmod 700 "$CONF_DIR"
umask 077
{
  echo "# $NAME config (written by install.sh)"
  printf 'WEBHOOK_URL=%q\n' "$URL"
  printf 'WEBHOOK_HEADER=%q\n' "$HEADER"
  printf 'CLAUDE_CONFIG_DIR=%q\n' "$CLAUDE_DIR"
  printf 'INTERVAL_MINUTES=%q\n' "$INTERVAL"
} >"$CONF_FILE"
chmod 600 "$CONF_FILE"
umask 022

copy_bin
mkdir -p "$CACHE_DIR"

SCHED=""
if [ "$(uname)" = "Darwin" ]; then
  PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
  mkdir -p "$(dirname "$PLIST")"
  cat >"$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>$BIN</string><string>--quiet</string></array>
  <key>StartInterval</key><integer>$((INTERVAL * 60))</integer>
  <key>RunAtLoad</key><true/>
  <key>StandardOutPath</key><string>$CACHE_DIR/launchd.out.log</string>
  <key>StandardErrorPath</key><string>$CACHE_DIR/launchd.err.log</string>
</dict>
</plist>
EOF
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$PLIST"
  SCHED="launchd ($PLIST)"
elif command -v systemctl >/dev/null && systemctl --user show-environment >/dev/null 2>&1; then
  UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
  mkdir -p "$UNIT_DIR"
  cat >"$UNIT_DIR/$NAME.service" <<EOF
[Unit]
Description=Send Claude Code usage to webhook

[Service]
Type=oneshot
ExecStart=/bin/bash $BIN --quiet
EOF
  cat >"$UNIT_DIR/$NAME.timer" <<EOF
[Unit]
Description=Send Claude Code usage to webhook every $INTERVAL min

[Timer]
OnBootSec=1min
OnActiveSec=30s
OnUnitActiveSec=${INTERVAL}min
AccuracySec=30s
Persistent=true

[Install]
WantedBy=timers.target
EOF
  systemctl --user daemon-reload
  systemctl --user enable "$NAME.timer" >/dev/null 2>&1
  systemctl --user restart "$NAME.timer"
  SCHED="systemd user timer ($UNIT_DIR/$NAME.timer)"
  if command -v loginctl >/dev/null && [ "$(loginctl show-user "$(id -un)" -p Linger --value 2>/dev/null)" != "yes" ]; then
    SCHED="$SCHED
  NOTE: the timer stops when you log out. To keep it running, run: sudo loginctl enable-linger $(id -un)"
  fi
elif command -v crontab >/dev/null; then
  if [ "$INTERVAL" -lt 60 ]; then spec="*/$INTERVAL * * * *"; else spec="0 */$((INTERVAL / 60)) * * *"; fi
  { crontab -l 2>/dev/null | grep -v "# $NAME\$" || true
    echo "$spec /bin/bash $BIN --quiet >/dev/null 2>&1 # $NAME"; } | crontab -
  SCHED="cron ($spec)"
else
  echo "ERROR: no scheduler found (need launchd, systemd --user or crontab)" >&2
  exit 1
fi

echo "Installed $NAME"
echo "  config:    $CONF_FILE"
echo "  collector: $BIN"
echo "  schedule:  every $INTERVAL min via $SCHED"
echo "  last data: $CACHE_DIR/last.json"
echo
echo "Test run:"
/bin/bash "$BIN" || true
