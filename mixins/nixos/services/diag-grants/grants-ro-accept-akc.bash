#!/usr/bin/env bash

# AuthorizedKeysCommand for grants-ro: accept ANY offered key.
#
# This is safe because the account is otherwise inert:
#   - sshd only applies this command inside `Match User grants-ro Address
#     100.127.0.0/16`, so mesh-external clients never reach it;
#   - the account's shell/ForceCommand (grants-ro-command) answers only the
#     CALLER's own grant status, derived from SSH_CONNECTION's source IP —
#     the key material carries no authority whatsoever.
#
# sshd needs an authorized_keys line whose type matches the offered blob, so
# each known type is probed with ssh-keygen -l (which validates that the
# claimed type matches the blob) until one parses.

set -u

[ $# -ge 2 ] || exit 0
blob=$2

tmp=$(mktemp "${TMPDIR:-/tmp}/grants-ro-akc.XXXXXX") || exit 0
trap 'rm -f "$tmp"' EXIT

for type in ssh-ed25519 ssh-rsa \
            ecdsa-sha2-nistp256 ecdsa-sha2-nistp384 ecdsa-sha2-nistp521; do
  if printf '%s %s\n' "$type" "$blob" > "$tmp" \
     && ssh-keygen -lf "$tmp" >/dev/null 2>&1; then
    printf '%s %s\n' "$type" "$blob"
    exit 0
  fi
done

exit 0
