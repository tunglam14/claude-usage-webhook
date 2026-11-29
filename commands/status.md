---
description: Show the claude-usage-webhook schedule, config and last payload
allowed-tools: Bash
---

Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/status.sh"` and summarise the result for the user in a few lines: whether the scheduler is active, when it last ran and its status, and current 5-hour / weekly usage with reset times (convert to the user's local time if you can tell it).

If the user passed `now` in `$ARGUMENTS`, first run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/collect.sh"` to send an update immediately.
