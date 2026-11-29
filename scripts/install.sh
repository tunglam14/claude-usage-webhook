#!/usr/bin/env bash
# Add or update a profile and install the (single) scheduler.
#
# Usage: install.sh --url URL [--interval MINUTES] [--header "Name: value"] [--claude-dir DIR] [--profile NAME]
#        install.sh --refresh     (re-copy the collector only; used by the SessionStart hook)
#
# A profile = one Claude Code config dir (= one account). The profile name defaults to the
# config dir's name (~/.claude -> claude). The interval is shared by all profiles.
# --header '' removes a previously set header.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib.sh
. "$HERE/lib.sh"
BIN_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/$CUW_NAME"
BIN="$BIN_DIR/collect.sh"

URL="" INTERVAL="" HEADER="" CLAUDE_DIR="" PROFILE="" REFRESH=0 HEADER_SET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --url) URL="$2"; shift 2 ;;
    --interval) INTERVAL="$2"; shift 2 ;;
    --header) HEADER="$2"; HEADER_SET=1; shift 2 ;;
    --claude-dir) CLAUDE_DIR="$2"; shift 2 ;;
    --profile) PROFILE="$2"; shift 2 ;;
    --refresh) REFRESH=1; shift ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

copy_bin() {
  mkdir -p "$BIN_DIR"
  cp "$HERE/lib.sh" "$BIN_DIR/lib.sh.tmp" && mv "$BIN_DIR/lib.sh.tmp" "$BIN_DIR/lib.sh"
  cp "$HERE/collect.sh" "$BIN.tmp" && chmod 755 "$BIN.tmp" && mv "$BIN.tmp" "$BIN"
}

if [ "$REFRESH" = 1 ]; then
  if [ -f "$CUW_CONF/config" ] || [ -n "$(cuw_profiles)" ]; then
    copy_bin
    bash "$BIN" --migrate-only 2>/dev/null || true
  fi
  exit 0
fi

for dep in jq curl; do
  command -v "$dep" >/dev/null || { echo "ERROR: '$dep' is required. Install it first (apt install $dep / brew install $dep)." >&2; exit 1; }
done

copy_bin
bash "$BIN" --migrate-only

# --- which profile ------------------------------------------------------------
CLAUDE_DIR=$(cuw_norm_dir "${CLAUDE_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}}")
EXISTING_FOR_DIR=$(cuw_profile_for_dir "$CLAUDE_DIR" || true)
if [ -z "$PROFILE" ]; then
  PROFILE="${EXISTING_FOR_DIR:-$(cuw_profile_name "$CLAUDE_DIR")}"
else
  PROFILE=$(printf '%s' "$PROFILE" | tr -c 'A-Za-z0-9._-' '-')
  if [ -n "$EXISTING_FOR_DIR" ] && [ "$EXISTING_FOR_DIR" != "$PROFILE" ]; then
    echo "ERROR: $CLAUDE_DIR is already tracked by profile '$EXISTING_FOR_DIR'. Use --profile $EXISTING_FOR_DIR, or uninstall it first." >&2
    exit 2
  fi
fi
PCONF="$CUW_CONF/$PROFILE/config"
if [ -f "$PCONF" ]; then
  OLD_DIR=$(cuw_norm_dir "$(cuw_profile_get "$PROFILE" CLAUDE_CONFIG_DIR)")
  if [ "$OLD_DIR" != "$CLAUDE_DIR" ]; then
    echo "ERROR: profile '$PROFILE' already tracks $OLD_DIR. Choose another name with --profile." >&2
    exit 2
  fi
fi

# --- merge with previous values -------------------------------------------------
NEW_PROFILE=1 OLD_URL="" OLD_HEADER=""
if [ -f "$PCONF" ]; then
  NEW_PROFILE=0
  OLD_URL=$(cuw_profile_get "$PROFILE" WEBHOOK_URL)
  OLD_HEADER=$(cuw_profile_get "$PROFILE" WEBHOOK_HEADER)
  [ -z "$URL" ] && URL="$OLD_URL"
  [ "$HEADER_SET" = 0 ] && HEADER="$OLD_HEADER"
fi
OLD_INTERVAL=$(cuw_interval)
INTERVAL="${INTERVAL:-${OLD_INTERVAL:-5}}"

[ -n "$URL" ] || { echo "ERROR: --url is required" >&2; exit 2; }
case "$URL" in http://*|https://*) ;; *) echo "ERROR: URL must start with http:// or https://" >&2; exit 2 ;; esac
case "$INTERVAL" in ''|*[!0-9]*) echo "ERROR: --interval must be a whole number of minutes" >&2; exit 2 ;; esac
[ "$INTERVAL" -ge 1 ] || INTERVAL=1

# --- write config --------------------------------------------------------------
mkdir -p "$CUW_CONF/$PROFILE" "$CUW_CACHE/$PROFILE"
chmod 700 "$CUW_CONF" "$CUW_CONF/$PROFILE" "$CUW_CACHE" "$CUW_CACHE/$PROFILE"
( umask 077
  { echo "# $CUW_NAME profile '$PROFILE' (written by install.sh)"
    printf 'WEBHOOK_URL=%q\n' "$URL"
    printf 'WEBHOOK_HEADER=%q\n' "$HEADER"
    printf 'CLAUDE_CONFIG_DIR=%q\n' "$CLAUDE_DIR"
  } >"$PCONF"
  printf 'INTERVAL_MINUTES=%q\n' "$INTERVAL" >"$CUW_SETTINGS" )

# --- scheduler (one for all profiles) --------------------------------------------
SCHED=""
if [ "$(uname)" = "Darwin" ]; then
  PLIST="$HOME/Library/LaunchAgents/$CUW_LABEL.plist"
  mkdir -p "$(dirname "$PLIST")"
  cat >"$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$CUW_LABEL</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>$BIN</string><string>--quiet</string></array>
  <key>StartInterval</key><integer>$((INTERVAL * 60))</integer>
  <key>RunAtLoad</key><true/>
  <key>StandardOutPath</key><string>$CUW_CACHE/launchd.out.log</string>
  <key>StandardErrorPath</key><string>$CUW_CACHE/launchd.err.log</string>
</dict>
</plist>
EOF
  launchctl bootout "gui/$(id -u)/$CUW_LABEL" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$PLIST"
  SCHED="launchd"
elif command -v systemctl >/dev/null && systemctl --user show-environment >/dev/null 2>&1; then
  UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
  mkdir -p "$UNIT_DIR"
  cat >"$UNIT_DIR/$CUW_NAME.service" <<EOF
[Unit]
Description=Send Claude Code usage to webhook

[Service]
Type=oneshot
ExecStart=/bin/bash $BIN --quiet
EOF
  cat >"$UNIT_DIR/$CUW_NAME.timer" <<EOF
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
  systemctl --user enable "$CUW_NAME.timer" >/dev/null 2>&1
  systemctl --user restart "$CUW_NAME.timer"
  SCHED="systemd user timer"
  if command -v loginctl >/dev/null && [ "$(loginctl show-user "$(id -un)" -p Linger --value 2>/dev/null)" != "yes" ]; then
    SCHED="$SCHED
  NOTE: the timer stops when you log out. To keep it running, run: sudo loginctl enable-linger $(id -un)"
  fi
elif command -v crontab >/dev/null; then
  if [ "$INTERVAL" -lt 60 ]; then spec="*/$INTERVAL * * * *"; else spec="0 */$((INTERVAL / 60)) * * *"; fi
  { crontab -l 2>/dev/null | grep -v "# $CUW_NAME\$" || true
    echo "$spec /bin/bash $BIN --quiet >/dev/null 2>&1 # $CUW_NAME"; } | crontab -
  SCHED="cron ($spec)"
else
  echo "ERROR: no scheduler found (need launchd, systemd --user or crontab)" >&2
  exit 1
fi

# --- report -------------------------------------------------------------------
host_of() { printf '%s' "$1" | sed -E 's#^[a-z]+://([^/]+).*#\1#'; }
if [ "$NEW_PROFILE" = 1 ]; then
  echo "Added profile '$PROFILE' ($CLAUDE_DIR)"
else
  changes=()
  [ "$URL" != "$OLD_URL" ] && changes+=("webhook URL changed ($(host_of "$OLD_URL") -> $(host_of "$URL"))")
  if [ "$HEADER" != "$OLD_HEADER" ]; then
    if [ -z "$HEADER" ]; then changes+=("header removed"); elif [ -z "$OLD_HEADER" ]; then changes+=("header added"); else changes+=("header changed"); fi
  fi
  [ -n "$OLD_INTERVAL" ] && [ "$INTERVAL" != "$OLD_INTERVAL" ] && changes+=("interval $OLD_INTERVAL -> $INTERVAL min (all profiles)")
  if [ ${#changes[@]} -eq 0 ]; then
    echo "Profile '$PROFILE' already installed; nothing changed (scheduler re-applied)"
  else
    echo "Updated profile '$PROFILE':"
    for c in "${changes[@]}"; do echo "  - $c"; done
  fi
fi
echo
echo "Schedule: every $INTERVAL min via $SCHED"
echo "Profiles:"
for p in $(cuw_profiles); do
  printf '  %-20s %s -> %s\n' "$p" "$(cuw_profile_get "$p" CLAUDE_CONFIG_DIR)" "$(host_of "$(cuw_profile_get "$p" WEBHOOK_URL)")"
done
echo "Local data: $CUW_CACHE/<profile>/last.json, all profiles in $CUW_CACHE/all.json"
echo
echo "Test run:"
bash "$BIN" --profile "$PROFILE" || true
