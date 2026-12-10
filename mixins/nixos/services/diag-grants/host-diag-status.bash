#!/usr/bin/env bash

# host-diag-status: which mesh hosts currently grant diagnosis access to THIS
# host's agent containers — and the runbook for getting a grant.
#
# Runs on the kudo host nodes (pc, edger). For each peer it asks the peer's
# grants-ro account, which answers from the peer's own /run/diag-grants.d.
# Read-only everywhere; ssh access as yjpark is still gated by the grants.

set -u

# All NixOS hosts in the mesh (nixos/hosts/; MagicDNS base yjpark.headscale).
HOSTS="a13 edger g1 hub p2 pc"

me=$(hostname)

printf 'host-diag: grants for agent containers of %s\n\n' "$me"

for h in $HOSTS; do
  [ "$h" = "$me" ] && continue
  out=$(ssh -i ~/.ssh/diag_query_ed25519 -o IdentitiesOnly=yes \
             -o BatchMode=yes -o ConnectTimeout=4 \
             -o StrictHostKeyChecking=accept-new \
             "grants-ro@$h.yjpark.headscale" 2>/dev/null)
  if [ -z "$out" ]; then
    printf '== %s: unreachable (offline or not on headscale yet)\n\n' "$h"
  else
    printf '== %s\n%s\n\n' "$h" "$out"
  fi
done

cat << EOF
runbook:
  1. YJ runs, ON THE TARGET HOST:   sudo diag-grant allow $me 1h
  2. agent connects from a container on $me:
       ssh -i ~/.ssh/yolo_diag -o IdentitiesOnly=yes yjpark@<target>
  3. when done, ON THE TARGET HOST: sudo diag-grant revoke $me
  grants live in /run (tmpfs) on the target: a reboot revokes them all.
EOF
