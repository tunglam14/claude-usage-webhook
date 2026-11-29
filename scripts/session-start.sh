#!/usr/bin/env bash
# SessionStart hook: if the user has run setup, keep the installed collector in sync
# with this plugin version and send one update in the background. Never blocks Claude.
HERE="$(cd "$(dirname "$0")" && pwd)"
CONF_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/claude-usage-webhook/config"
[ -f "$CONF_FILE" ] || exit 0
command -v jq >/dev/null && command -v curl >/dev/null || exit 0
bash "$HERE/install.sh" --refresh >/dev/null 2>&1
nohup bash "$HERE/collect.sh" --quiet --min-age 60 >/dev/null 2>&1 &
exit 0
