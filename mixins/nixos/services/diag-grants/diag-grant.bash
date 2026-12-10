#!/usr/bin/env bash

# Grant (or revoke) short-lived ssh diagnosis access to yjpark@this-host for
# the agent containers of another mesh host. See default.nix for the design.
#
# A grant is a file in /run/diag-grants.d (tmpfs: a reboot revokes every
# grant) named by the granted host's tailscale IP, holding the expiry epoch on
# line 1 and the shared agent key with a from= scope on line 2. sshd's
# AuthorizedKeysCommand for yjpark (yjpark-grants-akc) emits it while valid.
#
# Usage:
#   diag-grant allow <hostname-or-ip> [duration]   (default duration 1h)
#   diag-grant list
#   diag-grant revoke <hostname-or-ip>
#
# Durations: bare seconds or with an s/m/h/d suffix (e.g. 90m, 12h).

set -euo pipefail

GRANTS_DIR=/run/diag-grants.d
AGENT_PUB="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIId7nacYjrH/gdWlMOXxwERGDCGw329KiFMzXvXFiPqX yolo-diag-2026-12-10"

info() { printf 'INFO: %s\n' "$*"; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

duration_seconds() {
  local d="${1:-3600}"
  case $d in
    *[!0-9smhd]*) die "bad duration '$d' (use seconds or Ns/Nm/Nh/Nd)" ;;
  esac
  local n="${d%[smhd]}"
  local u="${d##*[0-9]}"; u="${u:-s}"
  case $u in
    s) echo $(( n )) ;;
    m) echo $(( n * 60 )) ;;
    h) echo $(( n * 3600 )) ;;
    d) echo $(( n * 86400 )) ;;
  esac
}

# tailscale status is fetched once; resolve/reverse both read it.
TS_JSON=""
ts_json() {
  if [ -z "$TS_JSON" ]; then
    TS_JSON=$(tailscale status --json 2>/dev/null || true)
  fi
  printf '%s' "$TS_JSON"
}

# Print the tailscale IPv4 for a peer/self name (or validate a literal IP).
resolve_ip() {
  local q=$1
  if [[ $q =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "$q"; return 0
  fi
  q=$(echo "$q" | tr '[:upper:]' '[:lower:]')
  jq -r --arg q "$q" '
    [ .Self ] + ( .Peer // {} | to_entries | .[].value )
    | .[]
    | (.TailscaleIPs // [])[] as $ip
    | select(
        (.HostName // "" | ascii_downcase) == $q
        or ((.DNSName // "") | rtrimstr(".") | ascii_downcase) == $q
        or ((.DNSName // "") | rtrimstr(".") | split(".")[0] | ascii_downcase) == $q
      )
    | $ip
  ' < <(ts_json) | head -n 1
}

# Print the hostname for a tailscale IPv4 (best effort; echoes the IP on miss).
reverse_name() {
  local ip=$1
  local name
  name=$(jq -r --arg ip "$ip" '
    [ .Self ] + ( .Peer // {} | to_entries | .[].value )
    | .[]
    | select((.TailscaleIPs // []) | index($ip))
    | .HostName // empty
  ' < <(ts_json) | head -n 1)
  echo "${name:-$ip}"
}

[ $# -ge 1 ] || die "usage: diag-grant allow|list|revoke ..."

cmd=$1; shift

case $cmd in
  allow)
    [ $# -ge 1 ] || die "usage: diag-grant allow <hostname-or-ip> [duration]"
    target=$1
    secs=$(duration_seconds "${2:-1h}")
    ip=$(resolve_ip "$target")
    [ -n "$ip" ] || die "cannot resolve '$target' to a tailscale peer (use its tailscale IP directly if it is offline)"
    expiry=$(( $(date +%s) + secs ))
    tmp="$GRANTS_DIR/.tmp.$$"
    printf '%s\nfrom="%s" %s\n' "$expiry" "$ip" "$AGENT_PUB" > "$tmp"
    chmod 644 "$tmp"
    mv "$tmp" "$GRANTS_DIR/$ip"
    info "granted $(reverse_name "$ip") ($ip) diagnosis access until $(date -d @"$expiry" '+%Y-%m-%d %H:%M %Z')"
    info "revoke with: sudo diag-grant revoke $ip"
    ;;
  list)
    [ -d "$GRANTS_DIR" ] || { info "no grants directory"; exit 0; }
    found=0
    for f in "$GRANTS_DIR"/*; do
      [ -f "$f" ] || continue
      found=1
      ip=$(basename "$f")
      expiry=$(head -n 1 "$f" || true)
      if [[ $expiry =~ ^[0-9]+$ ]] && [ "$(date +%s)" -lt "$expiry" ]; then
        printf '  %s (%s): valid until %s\n' "$(reverse_name "$ip")" "$ip" "$(date -d @"$expiry" '+%Y-%m-%d %H:%M %Z')"
      else
        printf '  %s (%s): EXPIRED (removing)\n' "$(reverse_name "$ip")" "$ip"
        rm -f "$f"
      fi
    done
    [ "$found" -eq 1 ] || info "no grants"
    ;;
  revoke)
    [ $# -ge 1 ] || die "usage: diag-grant revoke <hostname-or-ip>"
    ip=$(resolve_ip "$1")
    if [ -n "$ip" ] && [ -f "$GRANTS_DIR/$ip" ]; then
      rm -f "$GRANTS_DIR/$ip"
      info "revoked $(reverse_name "$ip") ($ip)"
    else
      die "no grant found for '$1'"
    fi
    ;;
  *)
    die "usage: diag-grant allow|list|revoke ..."
    ;;
esac
