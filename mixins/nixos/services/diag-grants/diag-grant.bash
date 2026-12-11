#!/usr/bin/env bash

# Grant (or revoke) short-lived ssh diagnosis access to yjpark@this-host for
# the agent containers of another mesh host — or of THIS host ('self').
# See default.nix for the design.
#
# A grant is a file in /run/diag-grants.d (tmpfs: a reboot revokes every
# grant) named by the granted host's tailscale IP (or 'self'), holding the
# expiry epoch on line 1 and the shared agent key with a from= scope on line 2.
# sshd's AuthorizedKeysCommand for yjpark (yjpark-grants-akc) emits it while
# valid.
#
# Usage:
#   diag-grant <hostname-or-ip|self> [duration]     (default 1h; 'allow' optional)
#   diag-grant allow <hostname-or-ip|self> [duration]
#   diag-grant list
#   diag-grant revoke <hostname-or-ip|self>
#
# 'self' grants THIS host's agent containers (10.100.0.0/24) access over the
# incus bridge gateway (10.100.0.1:22) via a runtime-only firewalld rule and
# a per-container SSH config drop-in, so `diag <this-host>` works from inside
# the container.
#
# Durations: bare seconds or with an s/m/h/d suffix (e.g. 90m, 12h).

set -euo pipefail

# Invoked from systemd/sshd contexts may have a minimal PATH.
export PATH="/run/current-system/sw/bin:${PATH:-/usr/bin:/bin}"

GRANTS_DIR=/run/diag-grants.d
AGENT_PUB="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIId7nacYjrH/gdWlMOXxwERGDCGw329KiFMzXvXFiPqX yolo-diag-2026-12-10"
AGENT_CONTAINERS=(yolo)
CONTAINER_USER_HOME=/home/yj
SELF_SUBNET="${DIAG_GRANT_SELF_SUBNET:-10.100.0.0/24}"
SELF_GATEWAY="${DIAG_GRANT_SELF_GATEWAY:-10.100.0.1}"
SELF_RICH_RULE="rule family=\"ipv4\" source address=\"$SELF_SUBNET\" port port=\"22\" protocol=\"tcp\" accept"

info() { printf 'INFO: %s\n' "$*"; }
warn() { printf 'WARN: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

duration_seconds() {
  local d="${1:-3600}"
  case $d in
    ''|*[!0-9smhd]*) die "bad duration '$d' (use seconds or Ns/Nm/Nh/Nd)" ;;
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
    [ .Self ] + [ ( .Peer // {} )[] ]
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
    [ .Self ] + [ ( .Peer // {} )[] ]
    | .[]
    | select((.TailscaleIPs // []) | index($ip))
    | .HostName // empty
  ' < <(ts_json) | head -n 1)
  echo "${name:-$ip}"
}

for_each_running_agent() {
  local c
  for c in "${AGENT_CONTAINERS[@]}"; do
    if incus list --format json 2>/dev/null | jq -e --arg n "$c" \
        '.[] | select(.name == $n) | select(.status == "Running")' >/dev/null 2>&1; then
      printf '%s\n' "$c"
    else
      warn "container $c not running; skipped"
    fi
  done
}

allow_self() {
  local secs=$1
  local host expiry c
  host=$(hostname)
  expiry=$(( $(date +%s) + secs ))
  command -v firewall-cmd >/dev/null || die "firewall-cmd not found (self grant requires firewalld)"

  local tmp="$GRANTS_DIR/.tmp.self.$$"
  printf '%s\nfrom="%s" %s\n' "$expiry" "$SELF_SUBNET" "$AGENT_PUB" > "$tmp"
  chmod 644 "$tmp"
  mv "$tmp" "$GRANTS_DIR/self"

  # Runtime-only rule in the incus zone: a reboot or firewalld restart
  # revokes bridge SSH too. Without --zone=incus firewalld adds the rule to
  # the default (public) zone, where it never matches incusbr0.
  firewall-cmd --zone=incus --add-rich-rule="$SELF_RICH_RULE" >/dev/null 2>&1 || true

  local sc
  while IFS= read -r c; do
    info "Injecting self SSH config into $c ..."
    incus exec "$c" -- mkdir -p "$CONTAINER_USER_HOME/.ssh/config.d"
    cat <<EOF | incus file push --uid 1000 --gid 100 --mode 0600 - "$c$CONTAINER_USER_HOME/.ssh/config.d/diag-grant-self.conf"
Host $host $host.yjpark.headscale self
  HostName $SELF_GATEWAY
  User yjpark
  IdentityFile $CONTAINER_USER_HOME/.ssh/yolo_diag
  IdentitiesOnly yes
  ForwardAgent no
  StrictHostKeyChecking accept-new
EOF
  done < <(for_each_running_agent)

  systemctl stop diag-grant-self-expire.timer >/dev/null 2>&1 || true
  systemd-run --quiet --collect \
    --unit="diag-grant-self-expire" --on-active="$secs" \
    /run/current-system/sw/bin/diag-grant expire self

  info "granted local agent containers ($SELF_SUBNET) access to $host until $(date -d @"$expiry" '+%Y-%m-%d %H:%M %Z')"
  info "from the container:  ssh $host   (or: diag $host)"
  info "revoke with:         sudo diag-grant revoke self"
}

expire_self() {
  rm -f "$GRANTS_DIR/self"
  if command -v firewall-cmd >/dev/null; then
    firewall-cmd --zone=incus --remove-rich-rule="$SELF_RICH_RULE" >/dev/null 2>&1 || true
  fi
  # Stop only the timer here: when invoked BY the timer's transient service,
  # stopping that service would kill this cleanup mid-run (--collect reaps it).
  systemctl stop diag-grant-self-expire.timer >/dev/null 2>&1 || true

  local c
  while IFS= read -r c; do
    incus exec "$c" -- rm -f \
      "$CONTAINER_USER_HOME/.ssh/config.d/diag-grant-self.conf" >/dev/null 2>&1 || true
  done < <(for_each_running_agent)

  info "revoked self grant"
}

cmd_allow() {
  [ $# -ge 1 ] || die "usage: diag-grant [allow] <hostname-or-ip|self> [duration]"
  local target=$1
  local secs
  secs=$(duration_seconds "${2:-1h}")
  if [ "$target" = "self" ]; then
    allow_self "$secs"
    return 0
  fi
  local ip expiry tmp
  ip=$(resolve_ip "$target")
  [ -n "$ip" ] || die "cannot resolve '$target' to a tailscale peer (use its tailscale IP directly if it is offline)"
  expiry=$(( $(date +%s) + secs ))
  tmp="$GRANTS_DIR/.tmp.$$"
  printf '%s\nfrom="%s" %s\n' "$expiry" "$ip" "$AGENT_PUB" > "$tmp"
  chmod 644 "$tmp"
  mv "$tmp" "$GRANTS_DIR/$ip"
  info "granted $(reverse_name "$ip") ($ip) diagnosis access until $(date -d @"$expiry" '+%Y-%m-%d %H:%M %Z')"
  info "revoke with: sudo diag-grant revoke $ip"
}

cmd_revoke() {
  [ $# -ge 1 ] || die "usage: diag-grant revoke <hostname-or-ip|self>"
  if [ "$1" = "self" ]; then
    [ -f "$GRANTS_DIR/self" ] || die "no self grant found"
    expire_self
    return 0
  fi
  local ip
  ip=$(resolve_ip "$1")
  if [ -n "$ip" ] && [ -f "$GRANTS_DIR/$ip" ]; then
    rm -f "$GRANTS_DIR/$ip"
    info "revoked $(reverse_name "$ip") ($ip)"
  else
    die "no grant found for '$1'"
  fi
}

cmd_expire() {
  local target=$1
  if [ "$target" = "self" ]; then
    expire_self
  elif [[ $target =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    rm -f "$GRANTS_DIR/$target"
  else
    die "usage: diag-grant expire <ipv4|self>"
  fi
}

cmd_list() {
  [ -d "$GRANTS_DIR" ] || { info "no grants directory"; exit 0; }
  local found=0 f key expiry
  for f in "$GRANTS_DIR"/*; do
    [ -f "$f" ] || continue
    found=1
    key=$(basename "$f")
    expiry=$(head -n 1 "$f" || true)
    if [[ $expiry =~ ^[0-9]+$ ]] && [ "$(date +%s)" -lt "$expiry" ]; then
      if [ "$key" = "self" ]; then
        printf '  self (local containers %s): valid until %s\n' "$SELF_SUBNET" "$(date -d @"$expiry" '+%Y-%m-%d %H:%M %Z')"
      else
        printf '  %s (%s): valid until %s\n' "$(reverse_name "$key")" "$key" "$(date -d @"$expiry" '+%Y-%m-%d %H:%M %Z')"
      fi
    else
      if [ "$key" = "self" ]; then
        printf '  self (local containers %s): EXPIRED (removing)\n' "$SELF_SUBNET"
        expire_self >/dev/null
      else
        printf '  %s (%s): EXPIRED (removing)\n' "$(reverse_name "$key")" "$key"
        rm -f "$f"
      fi
    fi
  done
  [ "$found" -eq 1 ] || info "no grants"
}

[ $# -ge 1 ] || die "usage: diag-grant [<hostname-or-ip|self> [duration]] | list | revoke ..."

cmd=$1; shift

case $cmd in
  allow)
    [ "$EUID" -eq 0 ] || die "must run as root (use sudo)"
    cmd_allow "$@"
    ;;
  list)
    cmd_list
    ;;
  revoke)
    [ "$EUID" -eq 0 ] || die "must run as root (use sudo)"
    cmd_revoke "$@"
    ;;
  expire)
    [ "$EUID" -eq 0 ] || die "must run as root"
    [ $# -eq 1 ] || die "usage: diag-grant expire <ipv4|self>"
    cmd_expire "$1"
    ;;
  *)
    [ "$EUID" -eq 0 ] || die "must run as root (use sudo)"
    cmd_allow "$cmd" "$@"
    ;;
esac
