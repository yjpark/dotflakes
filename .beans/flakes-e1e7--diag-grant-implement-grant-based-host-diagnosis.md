---
# flakes-e1e7
title: 'diag-grant: implement grant-based host diagnosis'
status: completed
type: feature
priority: normal
created_at: 2026-12-10T08:53:20Z
updated_at: 2026-12-10T14:05:10Z
---

Implement the approved design in flakes-uo8k: sshd AuthorizedKeysCommand grants, diag-grant script, grants-ro query account, kudo host-diag recipe, container diag function. Roll out to all hosts.

Spec: see parent design [[design-grant-based-host-diagnosis-for-agent-contai]] (flakes-uo8k).

- [x] sshd: AuthorizedKeysCommand for yjpark (static keys + unexpired grants with from= scope)
- [x] diag-grant script (allow/list/revoke) + /run/diag-grants.d tmpfiles (sudo: yjpark already has NOPASSWD ALL)
- [x] grants-ro forced-command query account (source-IP identification, accept-any-key AKC scoped to the mesh range)
- [x] kudo host-diag recipe (status + runbook + leftover reminder), informational only
- [x] container `diag` fish function (grant-gated shared key at ~/.ssh/yolo_diag)
- [x] import mixin on all hosts; eval check (all 6 hosts); script unit tests; commit
- [x] live verification on edger/p2 (deploy: rebuild hosts, real grant, real diagnosis, revoke, reboot-safety via /run tmpfs)

## Container-side live check (2026-12-10, edger's yolo)

- /etc/incus-hostname stamp = edger, ~/.ssh/yolo_diag present and 0600
- diag fish function installed and loads
- ssh with yolo_diag to edger BEFORE any grant: denied (Connection closed) — gating observed live

## Summary of Changes

Live round-trip verified 2026-12-10 from edger's yolo container to p2 (grant -> real SSH diagnosis as yjpark@p2 -> grants-ro status -> revoke -> immediate denial). Issues found and fixed during live testing:

- diag-grant jq peer concatenation crashed on stream + array (cb176a8)
- egress-proxy nftables redirect hijacked 100.127.0.0/16 into mihomo/upstream HTTP proxy (7e8bb58)
- host needed incus->tailscale0 masquerade so peers see the host's mesh IP and tailscaled accepts the traffic (e81586b)
- yjparkDiagKey wrote to default ~/.ssh/id_ed25519, hijacking check-ssh-agent's bare ssh-add; moved to diag_query_ed25519 (6806ba4)
- sshd auth_secure_path rejects 1775 root:nixbld /nix/store: AKCs are staged as real copies in /run/diag-grants via sshd.preStart (c6070ce)
- AuthorizedKeysCommand needs explicit %u / %k tokens (eb68048)
- staged AKCs need a store-backed PATH because sshd runs them with /usr/bin:/bin (34ddc2d)

Reboot-safety: grants live in /run/diag-grants.d (tmpfs), wiped on reboot.

Follow-up: edger and remaining hosts should pull + switch to pick up the final AKC staging fixes; temporary live nft table incus-ts-nat on edger can be deleted after switch. Unblocks flakes-9srb.
