#!/usr/bin/env bash
# Remove one profile (--profile NAME) or everything (no arguments).
# Removing the last profile also removes the scheduler.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib.sh
. "$HERE/lib.sh"

PROFILE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --profile) PROFILE="${2:-}"; shift 2 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

cuw_migrate

if [ -n "$PROFILE" ]; then
  if [ ! -f "$CUW_CONF/$PROFILE/config" ]; then
    echo "No profile '$PROFILE'. Configured: $(cuw_profiles | tr '\n' ' ')" >&2
    exit 1
  fi
  rm -rf "${CUW_CONF:?}/$PROFILE" "${CUW_CACHE:?}/$PROFILE"
  command -v jq >/dev/null && cuw_write_all
  echo "Removed profile '$PROFILE'."
  if [ -n "$(cuw_profiles)" ]; then
    echo "Still active: $(cuw_profiles | tr '\n' ' ')"
    exit 0
  fi
  echo "That was the last profile; removing the scheduler too."
fi

if [ "$(uname)" = "Darwin" ]; then
  launchctl bootout "gui/$(id -u)/$CUW_LABEL" 2>/dev/null
  rm -f "$HOME/Library/LaunchAgents/$CUW_LABEL.plist"
fi
if command -v systemctl >/dev/null && systemctl --user show-environment >/dev/null 2>&1; then
  systemctl --user disable --now "$CUW_NAME.timer" >/dev/null 2>&1
  rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/$CUW_NAME".{service,timer}
  systemctl --user daemon-reload
fi
if command -v crontab >/dev/null && crontab -l 2>/dev/null | grep -q "# $CUW_NAME\$"; then
  crontab -l 2>/dev/null | grep -v "# $CUW_NAME\$" | crontab -
fi

rm -rf "$CUW_CONF" "${XDG_DATA_HOME:-$HOME/.local/share}/$CUW_NAME" "$CUW_CACHE"
echo "Removed $CUW_NAME scheduler, config and cache."
