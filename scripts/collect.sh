#!/usr/bin/env bash
# claude-usage-webhook: fetch Claude Code plan usage and POST it to a webhook.
#
# Usage: collect.sh [--min-age SECONDS] [--dry-run] [--quiet]
#   --min-age N  skip if the last run was less than N seconds ago (used by the SessionStart hook)
#   --dry-run    print the payload, do not POST
#   --quiet      no stdout
#
# Config: ${XDG_CONFIG_HOME:-~/.config}/claude-usage-webhook/config (written by install.sh)
# Output: ${XDG_CACHE_HOME:-~/.cache}/claude-usage-webhook/last.json (latest payload, for local widgets)
set -uo pipefail

VERSION="0.1.0"
SCHEMA=1
USAGE_URL="https://api.anthropic.com/api/oauth/usage"

# cron/launchd run with a minimal PATH
export PATH="$PATH:/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin"

CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/claude-usage-webhook"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/claude-usage-webhook"
CONF_FILE="$CONF_DIR/config"
LAST_FILE="$CACHE_DIR/last.json"
LAST_OK_RAW="$CACHE_DIR/last_ok_raw.json"
LOG_FILE="$CACHE_DIR/collect.log"

MIN_AGE=0 DRY_RUN=0 QUIET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --min-age) MIN_AGE="${2:-0}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --quiet) QUIET=1; shift ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

mkdir -p "$CACHE_DIR"
chmod 700 "$CACHE_DIR" 2>/dev/null

log() {
  printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >>"$LOG_FILE"
  # keep the log small
  if [ "$(wc -c <"$LOG_FILE" 2>/dev/null || echo 0)" -gt 200000 ]; then
    tail -n 500 "$LOG_FILE" >"$LOG_FILE.tmp" && mv "$LOG_FILE.tmp" "$LOG_FILE"
  fi
}
say() { [ "$QUIET" = 1 ] || echo "$*"; }

command -v jq >/dev/null || { log "jq not found"; echo "claude-usage-webhook: jq is required" >&2; exit 1; }
command -v curl >/dev/null || { log "curl not found"; echo "claude-usage-webhook: curl is required" >&2; exit 1; }

# shellcheck disable=SC1090
[ -f "$CONF_FILE" ] && . "$CONF_FILE"
WEBHOOK_URL="${WEBHOOK_URL:-}"
WEBHOOK_HEADER="${WEBHOOK_HEADER:-}"
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"

NOW=$(date +%s)

# --- throttle -------------------------------------------------------------
if [ "$MIN_AGE" -gt 0 ] && [ -f "$LAST_FILE" ]; then
  last_epoch=$(jq -r '.ts_epoch // 0' "$LAST_FILE" 2>/dev/null || echo 0)
  if [ $((NOW - last_epoch)) -lt "$MIN_AGE" ]; then
    say "skipped: last run $((NOW - last_epoch))s ago"
    exit 0
  fi
fi

# --- single instance ------------------------------------------------------
LOCK_DIR="$CACHE_DIR/.lock"
got_lock=0
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
  if mkdir "$LOCK_DIR" 2>/dev/null; then got_lock=1; break; fi
  # stale lock (older than 2 minutes)?
  if [ -n "$(find "$LOCK_DIR" -maxdepth 0 -mmin +2 2>/dev/null)" ]; then rmdir "$LOCK_DIR" 2>/dev/null; continue; fi
  sleep 2
done
if [ "$got_lock" = 0 ]; then say "skipped: another run is in progress"; exit 0; fi
trap 'rmdir "$LOCK_DIR" 2>/dev/null' EXIT

# --- credentials ----------------------------------------------------------
read_credentials() {
  local f="$CLAUDE_DIR/.credentials.json"
  if [ -r "$f" ]; then cat "$f"; return 0; fi
  if [ "$(uname)" = "Darwin" ] && command -v security >/dev/null; then
    local svc
    for svc in ${KEYCHAIN_SERVICE:-} "Claude Code-credentials"; do
      security find-generic-password -s "$svc" -w 2>/dev/null && return 0
    done
    # CLAUDE_CONFIG_DIR installs use a suffixed service name
    svc=$(security dump-keychain 2>/dev/null | sed -n 's/.*"svce"<blob>="\(Claude Code-credentials[^"]*\)".*/\1/p' | head -1)
    [ -n "$svc" ] && security find-generic-password -s "$svc" -w 2>/dev/null && return 0
  fi
  return 1
}

STATUS="ok" ERROR="" HTTP_CODE="" RAW="" CREDS="" TOKEN="" TOKEN_EXP="" PLAN="" TIER=""
if CREDS=$(read_credentials) && [ -n "$CREDS" ]; then
  TOKEN=$(jq -r '.claudeAiOauth.accessToken // empty' <<<"$CREDS" 2>/dev/null)
  TOKEN_EXP=$(jq -r '.claudeAiOauth.expiresAt // empty' <<<"$CREDS" 2>/dev/null)
  PLAN=$(jq -r '.claudeAiOauth.subscriptionType // empty' <<<"$CREDS" 2>/dev/null)
  TIER=$(jq -r '.claudeAiOauth.rateLimitTier // empty' <<<"$CREDS" 2>/dev/null)
fi
CREDS=""

if [ -z "$TOKEN" ]; then
  STATUS="no_credentials"; ERROR="no Claude Code OAuth token found (looked in $CLAUDE_DIR/.credentials.json and macOS Keychain)"
elif [ -n "$TOKEN_EXP" ] && [ $((TOKEN_EXP / 1000)) -lt "$NOW" ]; then
  STATUS="auth_expired"; ERROR="access token expired; open Claude Code to refresh it"
else
  RESP=$(curl -sS -m 20 -w '\n%{http_code}' "$USAGE_URL" \
    -H "Authorization: Bearer $TOKEN" \
    -H "anthropic-beta: oauth-2025-04-20" \
    -H "Accept: application/json" \
    -H "User-Agent: claude-usage-webhook/$VERSION" 2>&1)
  rc=$?
  HTTP_CODE=$(tail -n1 <<<"$RESP")
  RAW=$(sed '$d' <<<"$RESP")
  if [ $rc -ne 0 ]; then
    STATUS="network_error"; ERROR="curl exit $rc: $(head -c 300 <<<"$RAW")"; RAW=""
  elif [ "$HTTP_CODE" = "401" ] || [ "$HTTP_CODE" = "403" ]; then
    STATUS="auth_expired"; ERROR="HTTP $HTTP_CODE from usage API"; RAW=""
  elif [ "$HTTP_CODE" != "200" ] || ! jq -e . >/dev/null 2>&1 <<<"$RAW"; then
    STATUS="api_error"; ERROR="HTTP $HTTP_CODE: $(head -c 300 <<<"$RAW")"; RAW=""
  fi
fi
TOKEN=""

STALE=false
if [ "$STATUS" = "ok" ]; then
  printf '%s' "$RAW" >"$LAST_OK_RAW"
  printf '%s' "$NOW" >"$LAST_OK_RAW.ts"
elif [ -f "$LAST_OK_RAW" ]; then
  RAW=$(cat "$LAST_OK_RAW"); STALE=true
fi
[ -z "$RAW" ] && RAW='{}'
LAST_OK_EPOCH=$(cat "$LAST_OK_RAW.ts" 2>/dev/null || echo "")

# --- account (who is this) -------------------------------------------------
ACCOUNT='null'
for f in "$CLAUDE_DIR/.claude.json" "$HOME/.claude.json"; do
  if [ -r "$f" ]; then
    ACCOUNT=$(jq -c '.oauthAccount | if . then {email: .emailAddress, org: .organizationName, org_id: .organizationUuid, account_id: .accountUuid} else null end' "$f" 2>/dev/null || echo null)
    [ "$ACCOUNT" != "null" ] && break
  fi
done

# --- payload ---------------------------------------------------------------
PAYLOAD=$(jq -c -n \
  --argjson raw "$RAW" \
  --argjson account "${ACCOUNT:-null}" \
  --arg schema "$SCHEMA" --arg version "$VERSION" \
  --arg now "$NOW" --arg host "$(hostname 2>/dev/null || uname -n)" --arg user "$(id -un)" \
  --arg os "$(uname -s)" \
  --arg status "$STATUS" --arg error "$ERROR" --argjson stale "$STALE" \
  --arg last_ok "$LAST_OK_EPOCH" \
  --arg plan "$PLAN" --arg tier "$TIER" --arg token_exp "$TOKEN_EXP" '
  def win($w): if $w == null then null else {pct: $w.utilization, resets_at: $w.resets_at} end;
  def iso($e): if ($e // "") == "" then null else ($e | tonumber | todate) end;
  {
    schema: ($schema | tonumber),
    source: "claude-usage-webhook",
    version: $version,
    ts: iso($now),
    ts_epoch: ($now | tonumber),
    host: $host,
    user: $user,
    os: $os,
    account: $account,
    status: $status,
    error: (if $error == "" then null else $error end),
    stale: $stale,
    last_ok_ts: iso($last_ok),
    plan: (if $plan == "" then null else $plan end),
    tier: (if $tier == "" then null else $tier end),
    token_expires_at: (if $token_exp == "" then null else ($token_exp | tonumber / 1000 | floor | todate) end),
    five_hour: win($raw.five_hour),
    seven_day: win($raw.seven_day),
    seven_day_opus: win($raw.seven_day_opus),
    seven_day_sonnet: win($raw.seven_day_sonnet),
    limits: [($raw.limits // [])[] | {kind, group, percent, severity, resets_at, is_active}],
    extra_usage: (if $raw.extra_usage then {enabled: $raw.extra_usage.is_enabled, utilization: $raw.extra_usage.utilization, used_credits: $raw.extra_usage.used_credits, monthly_limit: $raw.extra_usage.monthly_limit, currency: $raw.extra_usage.currency} else null end)
  }')

if [ -z "$PAYLOAD" ]; then
  log "failed to build payload"; echo "claude-usage-webhook: failed to build payload" >&2; exit 1
fi

printf '%s\n' "$PAYLOAD" >"$LAST_FILE.tmp" && mv "$LAST_FILE.tmp" "$LAST_FILE"

if [ "$DRY_RUN" = 1 ]; then
  [ "$QUIET" = 1 ] || jq . <<<"$PAYLOAD"
  exit 0
fi

# --- deliver ---------------------------------------------------------------
if [ -z "$WEBHOOK_URL" ]; then
  log "status=$STATUS (no WEBHOOK_URL configured, saved locally only)"
  say "status=$STATUS; no webhook configured, saved to $LAST_FILE"
  exit 0
fi

hdr=(-H "Content-Type: application/json" -H "User-Agent: claude-usage-webhook/$VERSION")
[ -n "$WEBHOOK_HEADER" ] && hdr+=(-H "$WEBHOOK_HEADER")

code="" attempt=0
while [ $attempt -lt 3 ]; do
  attempt=$((attempt + 1))
  code=$(curl -sS -m 15 -o /dev/null -w '%{http_code}' -X POST "${hdr[@]}" --data-binary "$PAYLOAD" "$WEBHOOK_URL" 2>>"$LOG_FILE")
  case "$code" in 2??) break ;; esac
  sleep $((attempt * 2))
done

case "$code" in
  2??) log "status=$STATUS webhook=$code"; say "status=$STATUS; sent to webhook (HTTP $code)" ;;
  *)   log "status=$STATUS webhook_failed=$code"; say "status=$STATUS; webhook failed (HTTP ${code:-none})"; exit 1 ;;
esac
