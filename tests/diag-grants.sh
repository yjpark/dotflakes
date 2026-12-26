#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPTS_DIR="${DIAG_GRANTS_SCRIPTS:-$ROOT_DIR/mixins/nixos/services/diag-grants}"
DIAG_GRANT="$SCRIPTS_DIR/diag-grant.bash"
DIAG_SSH="$SCRIPTS_DIR/diag-ssh.bash"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0

assert_eq() {
  local name=$1 expected=$2 actual=$3
  if [ "$expected" = "$actual" ]; then
    PASS=$((PASS + 1))
  else
    printf 'FAIL [%s]: expected %q, got %q\n' "$name" "$expected" "$actual" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_contains() {
  local name=$1 needle=$2 haystack=$3
  if grep -Fq -- "$needle" <<< "$haystack"; then
    PASS=$((PASS + 1))
  else
    printf 'FAIL [%s]: expected output to contain %q\n--- actual ---\n%s\n--------------\n' \
      "$name" "$needle" "$haystack" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_not_contains() {
  local name=$1 needle=$2 haystack=$3
  if ! grep -Fq -- "$needle" <<< "$haystack"; then
    PASS=$((PASS + 1))
  else
    printf 'FAIL [%s]: expected output NOT to contain %q\n--- actual ---\n%s\n--------------\n' \
      "$name" "$needle" "$haystack" >&2
    FAIL=$((FAIL + 1))
  fi
}

# Create stub binaries for host tools (firewall-cmd, incus, systemctl, systemd-run, getent, hostname, ssh-keygen)
STUB_BIN="$TMP/bin"
mkdir -p "$STUB_BIN"
BASH_BIN=$(command -v bash)

cat > "$STUB_BIN/hostname" <<EOF
#!$BASH_BIN
echo "edger"
EOF

cat > "$STUB_BIN/ssh-keygen" <<EOF
#!$BASH_BIN
out=""
comment="test"
while [ \$# -gt 0 ]; do
  case "\$1" in
    -f) out="\$2"; shift 2 ;;
    -C) comment="\$2"; shift 2 ;;
    -t|-N) shift 2 ;;
    *) shift ;;
  esac
done
printf 'PRIVATE-KEY-%s\n' "\$comment" > "\$out"
printf 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITestKey %s\n' "\$comment" > "\$out.pub"
EOF

cat > "$STUB_BIN/firewall-cmd" <<EOF
#!$BASH_BIN
exit 0
EOF

cat > "$STUB_BIN/incus" <<EOF
#!$BASH_BIN
if [ "\${1:-}" = "list" ]; then
  echo '[]'
fi
exit 0
EOF

cat > "$STUB_BIN/systemctl" <<EOF
#!$BASH_BIN
exit 0
EOF

cat > "$STUB_BIN/systemd-run" <<EOF
#!$BASH_BIN
exit 0
EOF

cat > "$STUB_BIN/getent" <<EOF
#!$BASH_BIN
if [ "\${1:-}" = "ahostsv4" ]; then
  case "\${2:-}" in
    pc.yjpark.headscale) echo "100.127.0.2     STREAM pc.yjpark.headscale" ;;
    p2.yjpark.headscale) echo "100.127.0.3     STREAM p2.yjpark.headscale" ;;
    *) exit 2 ;;
  esac
fi
EOF

# Stub diag-ssh that logs calls and handles expire by removing the port dir
DIAG_SSH_LOG="$TMP/diag-ssh.log"
cat > "$STUB_BIN/diag-ssh-stub" <<EOF
#!$BASH_BIN
printf '%s\n' "\$*" >> "$DIAG_SSH_LOG"
if [ "\${1:-}" = "expire" ] && [ -n "\${2:-}" ]; then
  rm -rf "\${DIAG_SSH_GRANTS_DIR}/\$2"
fi
exit 0
EOF

chmod +x "$STUB_BIN"/*
export PATH="$STUB_BIN:$PATH"

export DIAG_GRANTS_DIR="$TMP/diag-grants.d"
export DIAG_SSH_GRANTS_DIR="$TMP/diag-ssh"
mkdir -p "$DIAG_GRANTS_DIR" "$DIAG_SSH_GRANTS_DIR"

# 1. Help flags work without sudo and hide internal expire
for flag in -h --help help; do
  out=$(DIAG_GRANT_TEST_EUID=1000 bash "$DIAG_GRANT" "$flag")
  assert_contains "help ($flag) shows usage" "Usage:" "$out"
  assert_contains "help ($flag) mentions revoke all" "revoke <target|port|all>" "$out"
  assert_not_contains "help ($flag) hides expire" "expire" "$out"
done

# 2. No-arg diag-grant defaults to list and shows both sections
out=$(DIAG_GRANT_TEST_EUID=1000 bash "$DIAG_GRANT")
assert_contains "no-arg shows self header" "Self (local containers -> this host):" "$out"
assert_contains "no-arg shows outbound header" "Outbound SSH (from local containers):" "$out"
assert_contains "no-arg shows (none)" "(none)" "$out"

# 3. Ephemeral self grant creates keypair + grant file, and revoke removes both
out=$(DIAG_GRANT_TEST_EUID=0 DIAG_SSH_BIN="$STUB_BIN/diag-ssh-stub" bash "$DIAG_GRANT" self 1h)
assert_contains "self grant created" "granted local agent containers" "$out"
assert_eq "self grant file exists" "1" "$([ -f "$DIAG_GRANTS_DIR/self" ] && echo 1 || echo 0)"
assert_eq "self ephemeral key exists" "1" "$([ -f "$DIAG_GRANTS_DIR/self.d/key" ] && echo 1 || echo 0)"
assert_contains "self grant uses ephemeral key" "diag-self-" "$(cat "$DIAG_GRANTS_DIR/self")"

# Populate active & expired outbound grants + expired self check
FUTURE=$(( $(date +%s) + 3600 ))
PAST=$(( $(date +%s) - 60 ))

mkdir -p "$DIAG_SSH_GRANTS_DIR/22220" "$DIAG_SSH_GRANTS_DIR/22221"
cat > "$DIAG_SSH_GRANTS_DIR/22220/meta" <<EOF
id=diag-1
user=yjpark
raw_host=pc.yjpark.headscale
host=100.127.0.2
ssh_port=22
proxy_port=22220
expiry=$FUTURE
EOF
cat > "$DIAG_SSH_GRANTS_DIR/22221/meta" <<EOF
id=diag-2
user=admin
raw_host=203.0.113.11
host=203.0.113.11
ssh_port=2222
proxy_port=22221
expiry=$PAST
EOF

# Non-root list shows active self + active/expired outbound without pruning
out=$(DIAG_GRANT_TEST_EUID=1000 DIAG_SSH_BIN="$STUB_BIN/diag-ssh-stub" bash "$DIAG_GRANT" list)
assert_contains "non-root list shows self active" "self (local containers" "$out"
assert_contains "non-root list shows active outbound with hostname" "yjpark@pc.yjpark.headscale (100.127.0.2:22) via 10.100.0.1:22220: valid until" "$out"
assert_contains "non-root list shows expired outbound" "admin@203.0.113.11:2222 via 10.100.0.1:22221: EXPIRED" "$out"
assert_not_contains "non-root list does not say removing" "(removing)" "$out"
assert_eq "non-root did not delete expired outbound" "1" "$([ -d "$DIAG_SSH_GRANTS_DIR/22221" ] && echo 1 || echo 0)"

# Root list prunes expired outbound grants
out=$(DIAG_GRANT_TEST_EUID=0 DIAG_SSH_BIN="$STUB_BIN/diag-ssh-stub" bash "$DIAG_GRANT" list)
assert_contains "root list removes expired outbound" "admin@203.0.113.11:2222 via 10.100.0.1:22221: EXPIRED (removing)" "$out"
assert_eq "root deleted expired outbound" "0" "$([ -d "$DIAG_SSH_GRANTS_DIR/22221" ] && echo 1 || echo 0)"

# 4. Auto-dispatch allow & reject bare peer grants (e.g. sora, pc)
: > "$DIAG_SSH_LOG"
DIAG_GRANT_TEST_EUID=0 DIAG_SSH_BIN="$STUB_BIN/diag-ssh-stub" bash "$DIAG_GRANT" root@203.0.113.9:2200 30m
assert_eq "implicit @ dispatches to diag-ssh allow" "allow root@203.0.113.9:2200 30m" "$(cat "$DIAG_SSH_LOG")"

: > "$DIAG_SSH_LOG"
DIAG_GRANT_TEST_EUID=0 DIAG_SSH_BIN="$STUB_BIN/diag-ssh-stub" bash "$DIAG_GRANT" allow ops@198.51.100.5 2h
assert_eq "silent allow alias @ dispatches to diag-ssh allow" "allow ops@198.51.100.5 2h" "$(cat "$DIAG_SSH_LOG")"

for bad_target in sora pc 100.127.0.2; do
  set +e
  out=$(DIAG_GRANT_TEST_EUID=0 DIAG_SSH_BIN="$STUB_BIN/diag-ssh-stub" bash "$DIAG_GRANT" "$bad_target" 1h 2>&1)
  rc=$?
  set -e
  assert_eq "bare target ($bad_target) rejected" "1" "$rc"
  assert_contains "bare target ($bad_target) hints SSH-style" "<user>@<host>[:port]" "$out"
done

# 5. Unified revoke dispatch
: > "$DIAG_SSH_LOG"
DIAG_GRANT_TEST_EUID=0 DIAG_SSH_BIN="$STUB_BIN/diag-ssh-stub" bash "$DIAG_GRANT" revoke yjpark@pc
assert_eq "revoke user@host dispatches to diag-ssh" "revoke yjpark@pc" "$(cat "$DIAG_SSH_LOG")"

: > "$DIAG_SSH_LOG"
DIAG_GRANT_TEST_EUID=0 DIAG_SSH_BIN="$STUB_BIN/diag-ssh-stub" bash "$DIAG_GRANT" revoke pc
assert_eq "revoke bare host dispatches to diag-ssh" "revoke pc" "$(cat "$DIAG_SSH_LOG")"

: > "$DIAG_SSH_LOG"
DIAG_GRANT_TEST_EUID=0 DIAG_SSH_BIN="$STUB_BIN/diag-ssh-stub" bash "$DIAG_GRANT" revoke 22220
assert_eq "revoke proxy port dispatches to diag-ssh" "revoke 22220" "$(cat "$DIAG_SSH_LOG")"

# revoke all clears self and outbound
: > "$DIAG_SSH_LOG"
out=$(DIAG_GRANT_TEST_EUID=0 DIAG_SSH_BIN="$STUB_BIN/diag-ssh-stub" bash "$DIAG_GRANT" revoke all)
assert_contains "revoke all revokes self" "revoked self grant" "$out"
assert_eq "revoke all expired outbound 22220" "expire 22220" "$(cat "$DIAG_SSH_LOG")"
assert_eq "self grant file removed" "0" "$([ -f "$DIAG_GRANTS_DIR/self" ] && echo 1 || echo 0)"
assert_eq "self ephemeral key dir removed" "0" "$([ -d "$DIAG_GRANTS_DIR/self.d" ] && echo 1 || echo 0)"
assert_eq "outbound removed" "0" "$([ -d "$DIAG_SSH_GRANTS_DIR/22220" ] && echo 1 || echo 0)"

# revoke all when empty exits 0
out=$(DIAG_GRANT_TEST_EUID=0 DIAG_SSH_BIN="$STUB_BIN/diag-ssh-stub" bash "$DIAG_GRANT" revoke all)
assert_contains "revoke all when empty" "no active grants to revoke" "$out"

# 6. diag-ssh standalone compatibility, DIAG_SSH_LIB_ONLY=1, hostname resolution & aliases
out=$(DIAG_GRANT_TEST_EUID=1000 bash "$DIAG_SSH" --help)
assert_contains "diag-ssh --help works" "Usage:" "$out"

mkdir -p "$DIAG_SSH_GRANTS_DIR/22222"
cat > "$DIAG_SSH_GRANTS_DIR/22222/meta" <<EOF
id=diag-3
user=root
raw_host=203.0.113.22
host=203.0.113.22
ssh_port=22
proxy_port=22222
expiry=$PAST
EOF
out=$(DIAG_GRANT_TEST_EUID=1000 bash "$DIAG_SSH")
assert_contains "diag-ssh non-root no-arg list shows EXPIRED" "root@203.0.113.22:22 via 10.100.0.1:22222: EXPIRED" "$out"
assert_eq "diag-ssh non-root did not prune" "1" "$([ -d "$DIAG_SSH_GRANTS_DIR/22222" ] && echo 1 || echo 0)"

parsed=$(bash -c "DIAG_SSH_LIB_ONLY=1 source '$DIAG_SSH'; parse_target 'ops@203.0.113.5:2222'")
assert_eq "DIAG_SSH_LIB_ONLY parse_target IP" "ops 203.0.113.5 203.0.113.5 2222" "$parsed"

parsed_mesh=$(bash -c "DIAG_SSH_LIB_ONLY=1 source '$DIAG_SSH'; parse_target 'yjpark@pc'")
assert_eq "DIAG_SSH_LIB_ONLY parse_target short mesh fallback" "yjpark pc.yjpark.headscale 100.127.0.2 22" "$parsed_mesh"

aliases=$(bash -c "DIAG_SSH_LIB_ONLY=1 source '$DIAG_SSH'; host_aliases 'pc.yjpark.headscale' '100.127.0.2' '22220'")
assert_eq "host_aliases includes short, fqdn, ip, diag-port" "pc pc.yjpark.headscale 100.127.0.2 diag-22220" "$aliases"

# Real diag-ssh revoke matches by short mesh name (without needing target SSH when no key file)
mkdir -p "$DIAG_SSH_GRANTS_DIR/22223"
cat > "$DIAG_SSH_GRANTS_DIR/22223/meta" <<EOF
id=diag-4
user=yjpark
raw_host=p2.yjpark.headscale
host=100.127.0.3
ssh_port=22
proxy_port=22223
expiry=$FUTURE
EOF
out=$(DIAG_GRANT_TEST_EUID=0 bash "$DIAG_SSH" revoke p2)
assert_contains "diag-ssh revoke by short mesh name" "Revoked grant on proxy port 22223" "$out"
assert_eq "revoked grant dir removed" "0" "$([ -d "$DIAG_SSH_GRANTS_DIR/22223" ] && echo 1 || echo 0)"

printf 'diag-grants tests: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
