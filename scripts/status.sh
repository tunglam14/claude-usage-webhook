#!/usr/bin/env bash
# Show scheduler state, profiles (secrets masked) and each profile's last payload.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib.sh
. "$HERE/lib.sh"
cuw_migrate

echo "== scheduler (every $(cuw_interval || true) min)"
if [ "$(uname)" = "Darwin" ]; then
  launchctl print "gui/$(id -u)/$CUW_LABEL" 2>/dev/null | grep -E 'state|last exit|run interval' || echo "launchd agent not loaded"
elif command -v systemctl >/dev/null && systemctl --user list-timers "$CUW_NAME.timer" --no-pager 2>/dev/null | grep -q "$CUW_NAME"; then
  systemctl --user list-timers "$CUW_NAME.timer" --no-pager | head -2
else
  crontab -l 2>/dev/null | grep "# $CUW_NAME\$" || echo "no scheduler found"
fi

profiles=$(cuw_profiles)
if [ -z "$profiles" ]; then
  echo; echo "No profiles configured (run /usage-webhook:setup)."
  exit 0
fi

for p in $profiles; do
  echo; echo "== profile '$p'"
  url=$(cuw_profile_get "$p" WEBHOOK_URL)
  hdr=$(cuw_profile_get "$p" WEBHOOK_HEADER)
  echo "claude dir: $(cuw_profile_get "$p" CLAUDE_CONFIG_DIR)"
  echo "webhook:    ${url:0:40}$([ ${#url} -gt 40 ] && echo ...)"
  echo "header:     $([ -n "$hdr" ] && echo "${hdr%%:*}: ***" || echo none)"
  if [ -f "$CUW_CACHE/$p/last.json" ]; then
    jq -r '"account:    \(.account.email // "?")",
           "last run:   \(.ts)  status=\(.status)\(if .stale then " (stale)" else "" end)\(if .error then "  error: \(.error)" else "" end)",
           "5-hour:     \(.five_hour.pct // "-")%  resets \(.five_hour.resets_at // "-")",
           "weekly:     \(.seven_day.pct // "-")%  resets \(.seven_day.resets_at // "-")",
           "token exp:  \(.token_expires_at // "-")"' "$CUW_CACHE/$p/last.json"
  else
    echo "last run:   none yet"
  fi
  echo "log:"; tail -n 3 "$CUW_CACHE/$p/collect.log" 2>/dev/null | sed 's/^/  /' || echo "  empty"
done
