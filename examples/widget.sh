#!/usr/bin/env bash
# <xbar.title>Claude usage</xbar.title>
# <xbar.desc>Claude Code 5-hour / weekly usage from usage-webhook's last.json</xbar.desc>
# <xbar.dependencies>jq</xbar.dependencies>
#
# Menu bar / top bar widget for:
#   macOS:  xbar or SwiftBar  -> copy to the plugins folder as claude-usage.1m.sh
#   Ubuntu: GNOME Argos       -> copy to ~/.config/argos/claude-usage.1m.sh
# Requires the usage-webhook plugin to be set up (it writes last.json every few minutes).
export PATH="$PATH:/usr/local/bin:/opt/homebrew/bin"
F="${XDG_CACHE_HOME:-$HOME/.cache}/claude-usage-webhook/last.json"

if [ ! -f "$F" ]; then echo "Claude ?"; echo "---"; echo "Run /usage-webhook:setup in Claude Code"; exit 0; fi

jq -r '
  def p($w): if $w then ($w.pct | floor | tostring) + "%" else "–" end;
  def t($w): if $w and $w.resets_at then ($w.resets_at | sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | fromdate | localtime | strftime("%a %H:%M")) else "–" end;
  def color: if .status != "ok" then "gray"
             elif ((.five_hour.pct // 0) >= 90 or (.seven_day.pct // 0) >= 90) then "red"
             elif ((.five_hour.pct // 0) >= 70 or (.seven_day.pct // 0) >= 70) then "orange"
             else "" end;
  "CC \(p(.five_hour)) · \(p(.seven_day))" + (if .stale then " ⚠" else "" end) + (if color != "" then " | color=\(color)" else "" end),
  "---",
  "5-hour: \(p(.five_hour)) (resets \(t(.five_hour)))",
  "Weekly: \(p(.seven_day)) (resets \(t(.seven_day)))",
  "Status: \(.status)" + (if .error then " – \(.error)" else "" end),
  "Updated: \(.ts_epoch | localtime | strftime("%H:%M:%S"))"
' "$F"
