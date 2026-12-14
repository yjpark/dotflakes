#!/usr/bin/env bash

# Host-only backend / compatibility wrapper for outbound ephemeral SSH proxy
# grants from agent containers to unmanaged hosts (e.g. a fresh VPS on a public
# IP). Prefer the unified `diag-grant` entrypoint:
#
#   sudo diag-grant <user>@<ip>[:port] [duration]
#   diag-grant                                     (or: diag-grant list)
#   sudo diag-grant revoke <user>@<ip>             (or: <proxy-port> / all)
#
# `diag-ssh` continues to work directly for muscle memory and existing systemd
# expiry timers (`diag-ssh expire <port>`). See default.nix and bean flakes-huje.
#
# Inside the container, the agent just runs: ssh <user>@<ip>
#
# Pieces per grant (state in /run/diag-ssh/<proxy_port>/, tmpfs):
#   key / key.pub       ephemeral ed25519 keypair (private half pushed to yolo)
#   env                 TARGET_IP / TARGET_PORT read by diag-ssh@<port>.service
#   meta                grant metadata + expiry epoch (0644; read by list/revoke)
#   known_hosts         pinned target host key, keyed by HostKeyAlias
#   diag-ssh@<port>.socket + .service   10.100.0.1:<port> -> <ip>:22
#   diag-ssh-expire-<port>.timer        fires 'diag-ssh expire <port>'

set -euo pipefail

# Invoked from sshd/systemd contexts may have a minimal PATH.
export PATH="${PATH:-/usr/bin:/bin}:/run/current-system/sw/bin"

GRANTS_ROOT="${DIAG_SSH_GRANTS_DIR:-/run/diag-ssh}"
PORT_MIN=22220
PORT_MAX=22229
AGENT_CONTAINERS=(yolo)
CONTAINER_USER_HOME=/home/yj

is_root() { [ "${DIAG_GRANT_TEST_EUID:-$EUID}" -eq 0 ]; }

info() { printf 'INFO: %s\n' "$*"; }
warn() { printf 'WARN: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage:
  diag-ssh                                  List active outbound SSH grants
  diag-ssh list                             List active outbound SSH grants
  sudo diag-ssh <user>@<host>[:port] [dur]  Grant outbound SSH proxy (default 1h)
  sudo diag-ssh revoke <user>@<host>[:port] | <proxy-port>
  diag-ssh -h | --help | help               Show this help

Note: prefer the unified `diag-grant` command (handles both inbound and outbound grants).
EOF
}

duration_seconds() {
  local d="${1:-3600}"
  case $d in
    ''|*[!0-9smhd]*) die "bad duration '$d' (use seconds or Ns/Nm/Nh/Nd)" ;;
  esac
  local n="${d%[smhd]}"
  local u="${d##*[0-9]}"; u="${u:-s}"
  case $u in
    s) echo "$n" ;;
    m) echo $(( n * 60 )) ;;
    h) echo $(( n * 3600 )) ;;
    d) echo $(( n * 86400 )) ;;
  esac
}

# Parse <user>@<host>[:port] (user defaults to root). Prints: user host port.
parse_target() {
  local spec=$1 user host port rest
  case $spec in
    *@*) user=${spec%%@*}; rest=${spec#*@} ;;
    *)   user=root;        rest=$spec ;;
  esac
  [ -n "$user" ] || die "empty user in '$spec'"
  case $rest in
    *:*) host=${rest%:*}; port=${rest##*:} ;;
    *)   host=$rest;      port=22 ;;
  esac
  [ -n "$host" ] || die "empty host in '$spec'"
  case $port in
    ''|*[!0-9]*) die "bad ssh port '$port' in '$spec'" ;;
  esac
  [ "$port" -ge 1 ] && [ "$port" -le 65535 ] || die "ssh port out of range in '$spec'"
  # Resolve hostnames once on the host so the proxy and known_hosts agree.
  local ip
  if [[ $host =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    ip=$host
  else
    ip=$(getent ahostsv4 "$host" 2>/dev/null | awk 'NR==1 {print $1}') || true
    [ -n "${ip:-}" ] || die "cannot resolve '$host' to an IPv4 address"
  fi
  printf '%s %s %s\n' "$user" "$ip" "$port"
}

# Pick a free proxy port not used by another grant or bound on the host.
pick_port() {
  local p
  for p in $(seq "$PORT_MIN" "$PORT_MAX"); do
    [ -e "$GRANTS_ROOT/$p" ] && continue
    if ss -H -ltn "sport = :$p" 2>/dev/null | grep -q .; then
      continue
    fi
    echo "$p"; return 0
  done
  return 1
}

# Set SSH_OPTS for talking to the target using the ephemeral key.
target_ssh() {
  local port=$1; shift
  local d="$GRANTS_ROOT/$port"
  local user host ssh_port
  read -r user host ssh_port <<< "$(awk -F= '/^(user|host|ssh_port)=/{printf "%s ", $2}' "$d/meta")"
  ssh -i "$d/key" -o IdentitiesOnly=yes -o BatchMode=yes \
      -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new \
      -p "$ssh_port" "${user}@${host}" "$@"
}

cmd_allow() {
  [ $# -ge 1 ] || die "usage: diag-ssh allow <user>@<ip>[:port] [duration]"
  local user host ssh_port secs port id dir expiry
  read -r user host ssh_port <<< "$(parse_target "$1")"
  secs=$(duration_seconds "${2:-1h}")
  port=$(pick_port) || die "no free proxy port in $PORT_MIN-$PORT_MAX"
  id="diag-$(date +%Y%m%d%H%M%S)-$RANDOM"
  dir="$GRANTS_ROOT/$port"
  expiry=$(( $(date +%s) + secs ))

  mkdir -p "$GRANTS_ROOT"
  chmod 755 "$GRANTS_ROOT"
  mkdir -p "$dir"
  chmod 755 "$dir"
  # From here on, any failure/abort cleans up partial state. Expand $port
  # now: when die unwinds cmd_allow's local scope, an EXIT trap referencing
  # the local $port would fail with "port: unbound variable" under set -u.
  trap "warn 'allow aborted/failed; cleaning up'; cmd_expire '$port' >/dev/null 2>&1 || true" EXIT

  info "Generating ephemeral key for $user@$host:$ssh_port ..."
  ssh-keygen -q -t ed25519 -N "" -C "diag-ssh:$id" -f "$dir/key"
  chmod 600 "$dir/key"

  info "Pinning host key from $host:$ssh_port ..."
  ssh-keyscan -T 5 -p "$ssh_port" "$host" > "$dir/scan" 2>/dev/null \
    || die "could not reach $host:$ssh_port for host key scan"
  [ -s "$dir/scan" ] || die "no host keys returned by $host:$ssh_port"
  while read -r _ type blob; do
    printf 'diag-ssh-%s %s %s\n' "$port" "$type" "$blob" >> "$dir/known_hosts"
  done < "$dir/scan"
  rm -f "$dir/scan"

  info "Installing ephemeral public key on $user@$host (trying existing agent/keys first) ..."
  if ssh -o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new \
      -p "$ssh_port" "${user}@${host}" \
      'umask 077; mkdir -p ~/.ssh; touch ~/.ssh/authorized_keys; cat >> ~/.ssh/authorized_keys' \
      < "$dir/key.pub" 2>/dev/null; then
    :
  else
    info "Key auth unavailable; prompting for password via ssh-copy-id ..."
    ssh-copy-id -i "$dir/key.pub" -p "$ssh_port" "${user}@${host}"
  fi

  printf 'TARGET_IP=%s\nTARGET_PORT=%s\n' "$host" "$ssh_port" > "$dir/env"
  {
    printf 'id=%s\n' "$id"
    printf 'user=%s\n' "$user"
    printf 'host=%s\n' "$host"
    printf 'ssh_port=%s\n' "$ssh_port"
    printf 'proxy_port=%s\n' "$port"
    printf 'expiry=%s\n' "$expiry"
  } > "$dir/meta"
  chmod 644 "$dir/meta"

  info "Starting bridge proxy 10.100.0.1:$port -> $host:$ssh_port ..."
  systemctl start "diag-ssh@$port.socket"
  systemd-run --quiet --collect \
    --unit="diag-ssh-expire-$port" --on-active="$secs" \
    /run/current-system/sw/bin/diag-ssh expire "$port"

  for c in "${AGENT_CONTAINERS[@]}"; do
    if incus list --format json 2>/dev/null | jq -e --arg n "$c" \
        '.[] | select(.name == $n) | select(.status == "Running")' >/dev/null 2>&1; then
      info "Injecting ephemeral key and SSH config into $c ..."
      incus exec "$c" -- mkdir -p "$CONTAINER_USER_HOME/.ssh/config.d"
      incus file push --uid 1000 --gid 100 --mode 0600 \
        "$dir/key" "$c$CONTAINER_USER_HOME/.ssh/diag-$port"
      incus file push --uid 1000 --gid 100 --mode 0600 \
        "$dir/known_hosts" "$c$CONTAINER_USER_HOME/.ssh/known_hosts.diag-$port"
      cat <<EOF | incus file push --uid 1000 --gid 100 --mode 0600 - "$c$CONTAINER_USER_HOME/.ssh/config.d/diag-$port.conf"
Host $host diag-$port
  HostName 10.100.0.1
  Port $port
  User $user
  HostKeyAlias diag-ssh-$port
  IdentityFile $CONTAINER_USER_HOME/.ssh/diag-$port
  IdentitiesOnly yes
  ForwardAgent no
  UserKnownHostsFile $CONTAINER_USER_HOME/.ssh/known_hosts.diag-$port
EOF
    else
      warn "container $c not running; skipped"
    fi
  done

  trap - EXIT
  info "Granted $user@$host:$ssh_port until $(date -d "@$expiry" '+%Y-%m-%d %H:%M %Z')"
  info "Inside the container:  ssh $user@$host"
  info "Revoke with:           sudo diag-grant revoke $user@$host"
}

cmd_expire() {
  local port=$1
  local dir="$GRANTS_ROOT/$port"
  [ -d "$dir" ] || return 0
  local id user host ssh_port expiry
  id=$(awk -F= '$1=="id"{print $2}' "$dir/meta" 2>/dev/null || true)
  user=$(awk -F= '$1=="user"{print $2}' "$dir/meta" 2>/dev/null || true)
  host=$(awk -F= '$1=="host"{print $2}' "$dir/meta" 2>/dev/null || true)
  ssh_port=$(awk -F= '$1=="ssh_port"{print $2}' "$dir/meta" 2>/dev/null || true)

  if [ -n "${id:-}" ] && [ -n "${host:-}" ] && [ -f "$dir/key" ]; then
    info "Removing ephemeral key from $user@$host:$ssh_port ..."
    target_ssh "$port" \
      "umask 077; if [ -f ~/.ssh/authorized_keys ]; then grep -v 'diag-ssh:$id' ~/.ssh/authorized_keys > ~/.ssh/authorized_keys.diag-tmp || true; cat ~/.ssh/authorized_keys.diag-tmp > ~/.ssh/authorized_keys; rm -f ~/.ssh/authorized_keys.diag-tmp; fi" \
      >/dev/null 2>&1 || warn "could not reach $user@$host to remove key (it is inert without the private key)"
  fi

  systemctl stop "diag-ssh@$port.socket" "diag-ssh@$port.service" >/dev/null 2>&1 || true
  # Only stop the timer here: when invoked BY the timer's transient service,
  # stopping that service would kill this cleanup mid-run (--collect reaps it).
  systemctl stop "diag-ssh-expire-$port.timer" >/dev/null 2>&1 || true

  for c in "${AGENT_CONTAINERS[@]}"; do
    if incus list --format json 2>/dev/null | jq -e --arg n "$c" \
        '.[] | select(.name == $n) | select(.status == "Running")' >/dev/null 2>&1; then
      incus exec "$c" -- rm -f \
        "$CONTAINER_USER_HOME/.ssh/diag-$port" \
        "$CONTAINER_USER_HOME/.ssh/config.d/diag-$port.conf" \
        "$CONTAINER_USER_HOME/.ssh/known_hosts.diag-$port" >/dev/null 2>&1 || true
    fi
  done

  rm -rf "$dir"
  info "Revoked grant on proxy port $port ($user@$host:$ssh_port)"
}

cmd_revoke() {
  [ $# -ge 1 ] || die "usage: diag-ssh revoke <user>@<ip>[:port] | <proxy-port>"
  local q=$1 rest user host ssh_port
  if [[ $q =~ ^[0-9]+$ ]] && [ -d "$GRANTS_ROOT/$q" ]; then
    cmd_expire "$q"; return 0
  fi
  read -r user host ssh_port <<< "$(parse_target "$q")"
  rest=$host
  for dir in "$GRANTS_ROOT"/*; do
    [ -f "$dir/meta" ] || continue
    local h p
    h=$(awk -F= '$1=="host"{print $2}' "$dir/meta")
    p=$(awk -F= '$1=="ssh_port"{print $2}' "$dir/meta")
    if [ "$h" = "$rest" ] && [ "$p" = "$ssh_port" ]; then
      cmd_expire "$(basename "$dir")"; return 0
    fi
  done
  die "no active grant found for $q"
}

cmd_list() {
  [ -d "$GRANTS_ROOT" ] || { info "no grants"; return 0; }
  [ -r "$GRANTS_ROOT" ] || die "cannot read $GRANTS_ROOT (try sudo diag-ssh list)"
  local found=0 dir user host ssh_port port expiry now
  now=$(date +%s)
  for dir in "$GRANTS_ROOT"/*; do
    [ -f "$dir/meta" ] && [ -r "$dir/meta" ] || continue
    found=1
    user=$(awk -F= '$1=="user"{print $2}' "$dir/meta")
    host=$(awk -F= '$1=="host"{print $2}' "$dir/meta")
    ssh_port=$(awk -F= '$1=="ssh_port"{print $2}' "$dir/meta")
    port=$(basename "$dir")
    expiry=$(awk -F= '$1=="expiry"{print $2}' "$dir/meta")
    if [[ $expiry =~ ^[0-9]+$ ]] && [ "$now" -ge "$expiry" ]; then
      if is_root; then
        printf '  %s@%s:%s via 10.100.0.1:%s: EXPIRED (removing)\n' \
          "$user" "$host" "$ssh_port" "$port"
        cmd_expire "$port" >/dev/null
      else
        printf '  %s@%s:%s via 10.100.0.1:%s: EXPIRED\n' \
          "$user" "$host" "$ssh_port" "$port"
      fi
    else
      printf '  %s@%s:%s via 10.100.0.1:%s: valid until %s\n' \
        "$user" "$host" "$ssh_port" "$port" "$(date -d "@$expiry" '+%Y-%m-%d %H:%M %Z')"
    fi
  done
  [ "$found" -eq 1 ] || info "no grants"
}

[ "${DIAG_SSH_LIB_ONLY:-0}" = "1" ] && return 0

if [ $# -eq 0 ]; then
  cmd_list
  exit 0
fi

cmd=$1; shift
case $cmd in
  -h|--help|help)
    usage
    ;;
  allow)
    is_root || die "must run as root (use sudo)"
    cmd_allow "$@"
    ;;
  list)
    cmd_list
    ;;
  revoke)
    is_root || die "must run as root (use sudo)"
    cmd_revoke "$@"
    ;;
  expire)
    is_root || die "must run as root"
    [ $# -eq 1 ] || die "usage: diag-ssh expire <port>"
    cmd_expire "$1"
    ;;
  *)
    is_root || die "must run as root (use sudo)"
    cmd_allow "$cmd" "$@"
    ;;
esac
