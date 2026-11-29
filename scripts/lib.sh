# Shared helpers for claude-usage-webhook scripts. Source, do not execute.
#
# Layout (one profile per Claude Code config dir / account):
#   ~/.config/claude-usage-webhook/settings            INTERVAL_MINUTES (global, one scheduler)
#   ~/.config/claude-usage-webhook/<profile>/config     WEBHOOK_URL, WEBHOOK_HEADER, CLAUDE_CONFIG_DIR
#   ~/.cache/claude-usage-webhook/<profile>/last.json   latest payload of that profile
#   ~/.cache/claude-usage-webhook/all.json              all profiles' latest payloads, for widgets

CUW_NAME="claude-usage-webhook"
CUW_LABEL="io.github.tunglam14.claude-usage-webhook"
CUW_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/$CUW_NAME"
CUW_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/$CUW_NAME"
CUW_SETTINGS="$CUW_CONF/settings"

# Resolve a directory to an absolute physical path (as-is if it does not exist).
cuw_norm_dir() {
  local d="${1%/}"
  if [ -d "$d" ]; then (cd "$d" && pwd -P); else printf '%s\n' "$d"; fi
}

# ~/.claude -> claude, ~/.claude-work -> claude-work
cuw_profile_name() {
  local b
  b=$(basename "${1%/}"); b="${b#.}"
  b=$(printf '%s' "$b" | tr -c 'A-Za-z0-9._-' '-')
  printf '%s\n' "${b:-default}"
}

# List configured profile names, one per line.
cuw_profiles() {
  local f
  for f in "$CUW_CONF"/*/config; do
    [ -f "$f" ] && basename "$(dirname "$f")"
  done
  return 0
}

# Read one variable from a profile config (values are written shell-quoted).
cuw_profile_get() {
  ( # shellcheck disable=SC1090
    . "$CUW_CONF/$1/config" 2>/dev/null; eval "printf '%s' \"\${$2:-}\"" )
}

# Print the profile tracking the given Claude config dir, if any.
cuw_profile_for_dir() {
  local want p
  want=$(cuw_norm_dir "$1")
  for p in $(cuw_profiles); do
    if [ "$(cuw_norm_dir "$(cuw_profile_get "$p" CLAUDE_CONFIG_DIR)")" = "$want" ]; then
      printf '%s\n' "$p"; return 0
    fi
  done
  return 1
}

cuw_interval() {
  ( # shellcheck disable=SC1090
    . "$CUW_SETTINGS" 2>/dev/null; printf '%s' "${INTERVAL_MINUTES:-}" )
}

# Rebuild all.json from every profile's last.json.
cuw_write_all() {
  local files=() f
  for f in "$CUW_CACHE"/*/last.json; do [ -f "$f" ] && files+=("$f"); done
  if [ ${#files[@]} -eq 0 ]; then rm -f "$CUW_CACHE/all.json"; return 0; fi
  jq -s '{updated: (now | floor | todate), profiles: .}' "${files[@]}" >"$CUW_CACHE/all.json.$$" 2>/dev/null \
    && mv "$CUW_CACHE/all.json.$$" "$CUW_CACHE/all.json"
  rm -f "$CUW_CACHE/all.json.$$"
}

# Migrate the v0.1 single-config layout to profiles. Idempotent.
cuw_migrate() {
  [ -f "$CUW_CONF/config" ] || return 0
  local dir interval p f
  dir=$( . "$CUW_CONF/config"; printf '%s' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" )
  interval=$( . "$CUW_CONF/config"; printf '%s' "${INTERVAL_MINUTES:-5}" )
  p=$(cuw_profile_name "$dir")
  mkdir -p "$CUW_CONF/$p" "$CUW_CACHE/$p"
  chmod 700 "$CUW_CONF" "$CUW_CONF/$p" "$CUW_CACHE" "$CUW_CACHE/$p" 2>/dev/null
  ( umask 077
    grep -v '^INTERVAL_MINUTES=' "$CUW_CONF/config" >"$CUW_CONF/$p/config"
    [ -f "$CUW_SETTINGS" ] || printf 'INTERVAL_MINUTES=%q\n' "$interval" >"$CUW_SETTINGS" )
  rm -f "$CUW_CONF/config"
  for f in last.json last_ok_raw.json last_ok_raw.json.ts collect.log; do
    [ -f "$CUW_CACHE/$f" ] && mv "$CUW_CACHE/$f" "$CUW_CACHE/$p/$f"
  done
  rmdir "$CUW_CACHE/.lock" 2>/dev/null
  return 0
}
