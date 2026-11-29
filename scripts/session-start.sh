#!/usr/bin/env bash
# SessionStart hook: keep the installed collector in sync with this plugin version, then
# send one update for the profile of THIS session's account, in the background.
# Silent no-op if setup was never run or this account has no profile. Never blocks Claude.
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/lib.sh"
[ -f "$CUW_CONF/config" ] || [ -n "$(cuw_profiles)" ] || exit 0
command -v jq >/dev/null && command -v curl >/dev/null || exit 0
bash "$HERE/install.sh" --refresh >/dev/null 2>&1
nohup bash "$HERE/collect.sh" --quiet --min-age 60 --claude-dir "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" >/dev/null 2>&1 &
exit 0
