#!/usr/bin/env bash
# Remove the scheduler, config and cached data.
set -uo pipefail
NAME="claude-usage-webhook"
LABEL="io.github.tunglam14.claude-usage-webhook"

if [ "$(uname)" = "Darwin" ]; then
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
  rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
fi
if command -v systemctl >/dev/null && systemctl --user show-environment >/dev/null 2>&1; then
  systemctl --user disable --now "$NAME.timer" >/dev/null 2>&1
  rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/$NAME".{service,timer}
  systemctl --user daemon-reload
fi
if command -v crontab >/dev/null && crontab -l 2>/dev/null | grep -q "# $NAME\$"; then
  crontab -l 2>/dev/null | grep -v "# $NAME\$" | crontab -
fi

rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/$NAME" \
       "${XDG_DATA_HOME:-$HOME/.local/share}/$NAME" \
       "${XDG_CACHE_HOME:-$HOME/.cache}/$NAME"
echo "Removed $NAME scheduler, config and cache."
