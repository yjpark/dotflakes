#!/usr/bin/env bash
set -euo pipefail

# Print a valid Kimi Code OAuth access token; refresh it when it is near
# expiry. Used as Claude Code's apiKeyHelper by claude-kimi.
#
# The token lives in the kimi CLI's own store (~/.kimi-code/credentials/
# kimi-code.json, wire keys access_token/refresh_token/expires_at/...). Access
# tokens last 15 minutes, so this refreshes through the same OAuth endpoint
# and client id kimi-code uses, and writes the rotated pair back for the CLI.
# The kimi CLI takes a proper-lockfile directory lock at
# ~/.kimi-code/oauth/kimi-code.lock; we take the same one so neither process
# rotates the refresh token behind the other's back.

config_dir="${KIMI_CODE_HOME:-${HOME:?HOME is not set}/.kimi-code}"
token_file="$config_dir/credentials/kimi-code.json"
lock="$config_dir/oauth/kimi-code.lock"
oauth_host="${KIMI_CODE_OAUTH_HOST:-${KIMI_OAUTH_HOST:-https://auth.kimi.com}}"
client_id="17e5f671-d194-4dfb-9706-5516cb48c098"
min_valid_seconds=300
tmp=""

fail() {
  echo "kimi-auth-token: $*" >&2
  exit 1
}

field() {
  jq -r --arg key "$1" '.[$key] // empty' "$token_file"
}

valid_for() {
  local expires_at
  expires_at="$(field expires_at)"
  [[ -n "$1" && "$expires_at" =~ ^[0-9]+$ ]] &&
    (( expires_at > $(date +%s) + min_valid_seconds ))
}

[ -r "$token_file" ] || fail "no kimi CLI login at $token_file; run 'kimi login' first"

access_token="$(field access_token)"
if valid_for "$access_token"; then
  printf '%s\n' "$access_token"
  exit 0
fi

refresh_token="$(field refresh_token)"
[[ -n "$refresh_token" ]] || fail "stored kimi login has no refresh token; run 'kimi login' again"

mkdir -p "$(dirname "$lock")"

# Take the kimi CLI's lock. proper-lockfile treats a lock older than 5s as
# stale, so mirror that and touch the directory while we hold it.
acquired=0
for _ in $(seq 1 240); do
  if mkdir "$lock" 2>/dev/null; then
    acquired=1
    break
  fi
  if [[ -d "$lock" ]]; then
    lock_age=$(( $(date +%s) - $(stat -c %Y "$lock" 2>/dev/null || date +%s) ))
    if (( lock_age >= 5 )); then
      if mkdir "$lock.stale" 2>/dev/null; then
        rmdir "$lock" 2>/dev/null || true
        rmdir "$lock.stale" 2>/dev/null || true
      fi
    fi
  fi
  sleep 0.25
done
(( acquired )) || fail "timed out waiting for the kimi OAuth refresh lock"

keeper=""
cleanup() {
  [[ -z "$keeper" ]] || kill "$keeper" 2>/dev/null || true
  rmdir "$lock" 2>/dev/null || true
  [[ -z "$tmp" ]] || rm -f "$tmp"
}
trap cleanup EXIT

( while [[ -d "$lock" ]]; do touch "$lock" 2>/dev/null || true; sleep 2; done ) &
keeper=$!

# Someone may have refreshed while we waited for the lock.
access_token="$(field access_token)"
if valid_for "$access_token"; then
  printf '%s\n' "$access_token"
  exit 0
fi
refresh_token="$(field refresh_token)"
[[ -n "$refresh_token" ]] || fail "stored kimi login has no refresh token; run 'kimi login' again"

response="$(
  curl -sS --noproxy '*' --connect-timeout 5 --max-time 20 \
    -w '\n%{http_code}' "$oauth_host/api/oauth/token" \
    -H 'Content-Type: application/x-www-form-urlencoded' \
    -H 'Accept: application/json' \
    -H 'X-Msh-Platform: kimi_code_cli' \
    -H "X-Msh-Version: ${kimi_version:-2.7.2}" \
    -H "X-Msh-Device-Name: $(hostname)" \
    -H "X-Msh-Device-Model: $(uname -s) $(uname -r) $(uname -m)" \
    -H "X-Msh-Os-Version: $(uname -r)" \
    -H "X-Msh-Device-Id: $(cat "$config_dir/device_id" 2>/dev/null || true)" \
    --data-urlencode "client_id=$client_id" \
    --data-urlencode "grant_type=refresh_token" \
    --data-urlencode "refresh_token=$refresh_token"
)" || fail "kimi OAuth refresh request failed"

status="${response##*$'\n'}"
body="${response%$'\n'*}"

if [[ "$status" != "200" ]]; then
  # If another kimi process rotated the refresh token meanwhile, use its token.
  access_token="$(field access_token)"
  if [[ "$(field refresh_token)" != "$refresh_token" ]] && valid_for "$access_token"; then
    printf '%s\n' "$access_token"
    exit 0
  fi
  detail="$(printf '%s' "$body" | jq -r '.error_description // .message // .error // empty' 2>/dev/null || true)"
  fail "kimi OAuth refresh failed (HTTP $status)${detail:+: $detail}"
fi

new_access="$(printf '%s' "$body" | jq -r '.access_token // empty')"
new_refresh="$(printf '%s' "$body" | jq -r '.refresh_token // empty')"
expires_in="$(printf '%s' "$body" | jq -r '.expires_in // empty')"
if [[ -z "$new_access" || -z "$new_refresh" || ! "$expires_in" =~ ^[0-9]+$ ]]; then
  fail "kimi OAuth refresh returned an unexpected payload"
fi

# Last check before writing: if another process won the race, keep its token.
access_token="$(field access_token)"
if [[ "$(field refresh_token)" != "$refresh_token" ]] && valid_for "$access_token"; then
  printf '%s\n' "$access_token"
  exit 0
fi

tmp="$token_file.tmp.$$"
(
  umask 077
  jq -n \
    --arg access_token "$new_access" \
    --arg refresh_token "$new_refresh" \
    --argjson expires_at "$(( $(date +%s) + expires_in ))" \
    --arg scope "$(printf '%s' "$body" | jq -r '.scope // ""')" \
    --arg token_type "$(printf '%s' "$body" | jq -r '.token_type // "Bearer"')" \
    --argjson expires_in "$expires_in" \
    '{
      access_token: $access_token,
      refresh_token: $refresh_token,
      expires_at: $expires_at,
      scope: $scope,
      token_type: $token_type,
      expires_in: $expires_in
    }' > "$tmp"
)
chmod 600 "$tmp"
mv "$tmp" "$token_file"
tmp=""

printf '%s\n' "$new_access"
