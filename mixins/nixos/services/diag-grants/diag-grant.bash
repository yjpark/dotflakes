#!/usr/bin/env bash

# Unified host-only operator command for temporary diagnosis SSH grants:
#
#   diag-grant                                   List all active grants (default)
#   diag-grant list                              List all active grants
#   sudo diag-grant self [duration]              Grant local containers SSH to this host (1h)
#   sudo diag-grant <user>@<host>[:port] [dur]   Grant outbound SSH proxy from local containers
#   sudo diag-grant revoke <target|port|all>     Revoke one or all active grants
#   diag-grant -h | --help | help                Show help
#
# Every grant uses a fresh ephemeral ed25519 keypair stored under /run (tmpfs;
# reboot revokes all) and fails loudly if the target cannot be reached or
# authenticated. Bare `<host>` inbound peer grants are rejected.
#
# `allow` is accepted as a silent alias; `expire` is an internal entrypoint
# invoked by systemd expiry timers.
#
# Durations: bare seconds or with an s/m/h/d suffix (e.g. 90m, 12h; default 1h).

set -euo pipefail

# Invoked from systemd/sshd contexts may have a minimal PATH.
export PATH="${PATH:-/usr/bin:/bin}:/run/current-system/sw/bin"

GRANTS_DIR="${DIAG_GRANTS_DIR:-/run/diag-grants.d}"
SSH_GRANTS_DIR="${DIAG_SSH_GRANTS_DIR:-/run/diag-ssh}"
SSH_PORT_MIN=22220
SSH_PORT_MAX=22229
AGENT_CONTAINERS=(yolo)
CONTAINER_USER_HOME=/home/yj
SELF_SUBNET="${DIAG_GRANT_SELF_SUBNET:-10.100.0.0/24}"
SELF_GATEWAY="${DIAG_GRANT_SELF_GATEWAY:-10.100.0.1}"
SELF_RICH_RULE="rule family=\"ipv4\" source address=\"$SELF_SUBNET\" port port=\"22\" protocol=\"tcp\" accept"

is_root() { [ "${DIAG_GRANT_TEST_EUID:-$EUID}" -eq 0 ]; }

info() { printf 'INFO: %s\n' "$*"; }
warn() { printf 'WARN: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

resolve_diag_ssh() {
  if [ -n "${DIAG_SSH_BIN:-}" ]; then
    printf '%s\n' "$DIAG_SSH_BIN"
  elif command -v diag-ssh >/dev/null 2>&1; then
    command -v diag-ssh
  else
    printf '%s/diag-ssh.bash\n' "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  fi
}

usage() {
  cat <<'EOF'
Usage:
  diag-grant                                   List all active grants
  diag-grant list                              List all active grants
  sudo diag-grant self [duration]              Grant local containers SSH to this host (default 1h)
  sudo diag-grant <user>@<host>[:port] [dur]   Grant outbound SSH proxy from local containers (default 1h)
  sudo diag-grant revoke <target|port|all>     Revoke a grant (self, user@host, host, port, or all)
  diag-grant -h | --help | help                Show this help

Target dispatch:
  self                   Local container bridge grant (10.100.0.0/24 -> 10.100.0.1:22, ephemeral key)
  <user>@<host>[:port]   Outbound ephemeral SSH proxy (works for both mesh and external hosts)

Durations: bare seconds or with s/m/h/d suffix (e.g. 90m, 12h; default 1h).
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
    s) echo $(( n )) ;;
    m) echo $(( n * 60 )) ;;
    h) echo $(( n * 3600 )) ;;
    d) echo $(( n * 86400 )) ;;
  esac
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
  local host expiry id self_dir pub c
  host=$(hostname)
  expiry=$(( $(date +%s) + secs ))
  id="diag-self-$(date +%Y%m%d%H%M%S)-$RANDOM"
  self_dir="$GRANTS_DIR/self.d"
  command -v firewall-cmd >/dev/null || die "firewall-cmd not found (self grant requires firewalld)"

  mkdir -p "$GRANTS_DIR"
  chmod 755 "$GRANTS_DIR"

  rm -rf "$self_dir"
  mkdir -p "$self_dir"
  chmod 700 "$self_dir"
  ssh-keygen -q -t ed25519 -N "" -C "$id" -f "$self_dir/key"
  chmod 600 "$self_dir/key"
  pub=$(cat "$self_dir/key.pub")

  local tmp="$GRANTS_DIR/.tmp.self.$$"
  printf '%s\nfrom="%s" %s\n' "$expiry" "$SELF_SUBNET" "$pub" > "$tmp"
  chmod 644 "$tmp"
  mv "$tmp" "$GRANTS_DIR/self"

  # Runtime-only rule in the incus zone: a reboot or firewalld restart
  # revokes bridge SSH too. Without --zone=incus firewalld adds the rule to
  # the default (public) zone, where it never matches incusbr0.
  firewall-cmd --zone=incus --add-rich-rule="$SELF_RICH_RULE" >/dev/null 2>&1 || true

  while IFS= read -r c; do
    info "Injecting ephemeral self key and SSH config into $c ..."
    incus exec "$c" -- mkdir -p "$CONTAINER_USER_HOME/.ssh/config.d"
    incus file push --uid 1000 --gid 100 --mode 0600 \
      "$self_dir/key" "$c$CONTAINER_USER_HOME/.ssh/diag-self"
    cat <<EOF | incus file push --uid 1000 --gid 100 --mode 0600 - "$c$CONTAINER_USER_HOME/.ssh/config.d/diag-grant-self.conf"
Host $host $host.yjpark.headscale self
  HostName $SELF_GATEWAY
  User yjpark
  IdentityFile $CONTAINER_USER_HOME/.ssh/diag-self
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
  rm -rf "$GRANTS_DIR/self.d"
  if command -v firewall-cmd >/dev/null; then
    firewall-cmd --zone=incus --remove-rich-rule="$SELF_RICH_RULE" >/dev/null 2>&1 || true
  fi
  # Stop only the timer here: when invoked BY the timer's transient service,
  # stopping that service would kill this cleanup mid-run (--collect reaps it).
  systemctl stop diag-grant-self-expire.timer >/dev/null 2>&1 || true

  local c
  while IFS= read -r c; do
    incus exec "$c" -- rm -f \
      "$CONTAINER_USER_HOME/.ssh/diag-self" \
      "$CONTAINER_USER_HOME/.ssh/config.d/diag-grant-self.conf" >/dev/null 2>&1 || true
  done < <(for_each_running_agent)

  info "revoked self grant"
}

is_proxy_port() {
  local q=$1
  [[ $q =~ ^[0-9]+$ ]] || return 1
  if [ "$q" -ge "$SSH_PORT_MIN" ] && [ "$q" -le "$SSH_PORT_MAX" ]; then
    return 0
  fi
  [ -d "$SSH_GRANTS_DIR/$q" ]
}

cmd_allow() {
  [ $# -ge 1 ] || die "usage: diag-grant <self|user@host[:port]> [duration]"
  local target=$1
  case $target in
    self)
      local secs
      secs=$(duration_seconds "${2:-1h}")
      allow_self "$secs"
      return 0
      ;;
    *@*)
      "$(resolve_diag_ssh)" allow "$@"
      return 0
      ;;
  esac

  cat >&2 <<EOF
ERROR: inbound peer grants ('diag-grant $target') have been removed.
Run SSH-style from an agent host (verifies connectivity immediately):
  sudo diag-grant <user>@<host>[:port] [duration]
Or grant local containers access to this host itself:
  sudo diag-grant self [duration]
EOF
  exit 1
}

revoke_all() {
  local revoked=0 dir port
  if [ -f "$GRANTS_DIR/self" ] || [ -d "$GRANTS_DIR/self.d" ]; then
    revoked=1
    expire_self
  fi
  if [ -d "$SSH_GRANTS_DIR" ]; then
    for dir in "$SSH_GRANTS_DIR"/*; do
      [ -d "$dir" ] || continue
      port=$(basename "$dir")
      [[ $port =~ ^[0-9]+$ ]] || continue
      revoked=1
      "$(resolve_diag_ssh)" expire "$port"
    done
  fi
  [ "$revoked" -eq 1 ] || info "no active grants to revoke"
}

cmd_revoke() {
  [ $# -ge 1 ] || die "usage: diag-grant revoke <target|port|all>"
  local target=$1
  case $target in
    all)
      revoke_all
      return 0
      ;;
    self)
      [ -f "$GRANTS_DIR/self" ] || [ -d "$GRANTS_DIR/self.d" ] || die "no self grant found"
      expire_self
      return 0
      ;;
    *@*)
      "$(resolve_diag_ssh)" revoke "$target"
      return 0
      ;;
  esac

  if is_proxy_port "$target"; then
    "$(resolve_diag_ssh)" revoke "$target"
    return 0
  fi

  # Also allow revoking an outbound grant by bare host/IP (e.g. `revoke pc`).
  "$(resolve_diag_ssh)" revoke "$target"
}

cmd_expire() {
  local target=$1
  if [ "$target" = "self" ]; then
    expire_self
  else
    die "usage: diag-grant expire self"
  fi
}

list_self() {
  printf 'Self (local containers -> this host):\n'
  if [ ! -f "$GRANTS_DIR/self" ]; then
    printf '  (none)\n'
    return 0
  fi
  if [ ! -r "$GRANTS_DIR/self" ]; then
    printf '  (unreadable: %s/self)\n' "$GRANTS_DIR"
    return 0
  fi
  local expiry now
  now=$(date +%s)
  expiry=$(head -n 1 "$GRANTS_DIR/self" || true)
  if [[ $expiry =~ ^[0-9]+$ ]] && [ "$now" -lt "$expiry" ]; then
    printf '  self (local containers %s): valid until %s\n' "$SELF_SUBNET" "$(date -d @"$expiry" '+%Y-%m-%d %H:%M %Z')"
  else
    if is_root; then
      printf '  self (local containers %s): EXPIRED (removing)\n' "$SELF_SUBNET"
      expire_self >/dev/null
    else
      printf '  self (local containers %s): EXPIRED\n' "$SELF_SUBNET"
    fi
  fi
}

list_outbound() {
  printf 'Outbound SSH (from local containers):\n'
  if [ ! -d "$SSH_GRANTS_DIR" ]; then
    printf '  (none)\n'
    return 0
  fi
  if [ ! -r "$SSH_GRANTS_DIR" ]; then
    printf '  (unreadable: %s)\n' "$SSH_GRANTS_DIR"
    return 0
  fi
  local found=0 dir user host raw_host ssh_port port expiry now label
  now=$(date +%s)
  for dir in "$SSH_GRANTS_DIR"/*; do
    [ -f "$dir/meta" ] && [ -r "$dir/meta" ] || continue
    found=1
    user=$(awk -F= '$1=="user"{print $2}' "$dir/meta")
    host=$(awk -F= '$1=="host"{print $2}' "$dir/meta")
    raw_host=$(awk -F= '$1=="raw_host"{print $2}' "$dir/meta")
    ssh_port=$(awk -F= '$1=="ssh_port"{print $2}' "$dir/meta")
    port=$(basename "$dir")
    expiry=$(awk -F= '$1=="expiry"{print $2}' "$dir/meta")
    if [ -n "${raw_host:-}" ] && [ "$raw_host" != "$host" ]; then
      label="$user@$raw_host ($host:$ssh_port)"
    else
      label="$user@$host:$ssh_port"
    fi
    if [[ $expiry =~ ^[0-9]+$ ]] && [ "$now" -ge "$expiry" ]; then
      if is_root; then
        printf '  %s via 10.100.0.1:%s: EXPIRED (removing)\n' "$label" "$port"
        "$(resolve_diag_ssh)" expire "$port" >/dev/null
      else
        printf '  %s via 10.100.0.1:%s: EXPIRED\n' "$label" "$port"
      fi
    else
      printf '  %s via 10.100.0.1:%s: valid until %s\n' \
        "$label" "$port" "$(date -d "@$expiry" '+%Y-%m-%d %H:%M %Z')"
    fi
  done
  [ "$found" -eq 1 ] || printf '  (none)\n'
}

cmd_list() {
  list_self
  printf '\n'
  list_outbound
}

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
    [ $# -eq 1 ] || die "usage: diag-grant expire self"
    cmd_expire "$1"
    ;;
  *)
    is_root || die "must run as root (use sudo)"
    cmd_allow "$cmd" "$@"
    ;;
esac
