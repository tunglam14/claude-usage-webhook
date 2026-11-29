---
description: Stop sending usage reports for one profile, or remove everything
argument-hint: [profile]
allowed-tools: Bash
---

If `$ARGUMENTS` names a profile, run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/uninstall.sh" --profile '<name>'`. That removes only that profile (and the scheduler only if it was the last one).

With no argument, run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/status.sh"` first; if more than one profile exists, ask the user whether to remove all of them or just one. Then run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/uninstall.sh"` (everything) or with `--profile`.

Tell the user the result. To remove the plugin itself: `/plugin uninstall usage-webhook@tunglam14`.
