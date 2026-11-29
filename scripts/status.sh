#!/usr/bin/env bash
# Show scheduler state, config (secrets masked) and the last payload.
set -uo pipefail
NAME="claude-usage-webhook"
LABEL="io.github.tunglam14.claude-usage-webhook"
CONF_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/$NAME/config"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/$NAME"

echo "== config ($CONF_FILE)"
if [ -f "$CONF_FILE" ]; then
  # mask header value and URL query/path secrets
  sed -E 's/^(WEBHOOK_HEADER=[^:]*:).*/\1 ***/; s#^(WEBHOOK_URL=.{0,40}).*#\1...#' "$CONF_FILE" | grep -v '^#'
else
  echo "not configured (run /usage-webhook:setup)"
fi

echo; echo "== scheduler"
if [ "$(uname)" = "Darwin" ]; then
  launchctl print "gui/$(id -u)/$LABEL" 2>/dev/null | grep -E 'state|last exit|run interval' || echo "launchd agent not loaded"
elif command -v systemctl >/dev/null && systemctl --user list-timers "$NAME.timer" --no-pager 2>/dev/null | grep -q "$NAME"; then
  systemctl --user list-timers "$NAME.timer" --no-pager | head -3
else
  crontab -l 2>/dev/null | grep "# $NAME\$" || echo "no scheduler found"
fi

echo; echo "== last payload ($CACHE_DIR/last.json)"
if [ -f "$CACHE_DIR/last.json" ]; then
  jq '{ts, status, error, stale, five_hour, seven_day, token_expires_at}' "$CACHE_DIR/last.json"
else
  echo "none yet"
fi

echo; echo "== recent log"
tail -n 5 "$CACHE_DIR/collect.log" 2>/dev/null || echo "empty"
