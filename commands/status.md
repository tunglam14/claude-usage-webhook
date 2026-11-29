---
description: Show the usage-webhook schedule, profiles and each profile's last payload
argument-hint: [now]
allowed-tools: Bash
---

If `$ARGUMENTS` contains `now`, first run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/collect.sh"` to send an update for every profile immediately.

Then run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/status.sh"` and summarise for the user in a few lines: whether the scheduler is active and its interval, then per profile: account, last run and status, 5-hour and weekly usage with reset times (convert to the user's local time if you can tell it).
