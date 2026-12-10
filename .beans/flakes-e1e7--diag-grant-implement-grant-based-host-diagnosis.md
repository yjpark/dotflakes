---
# flakes-e1e7
title: 'diag-grant: implement grant-based host diagnosis'
status: in-progress
type: feature
priority: normal
created_at: 2026-12-10T08:53:20Z
updated_at: 2026-12-10T10:58:10Z
---

Implement the approved design in flakes-uo8k: sshd AuthorizedKeysCommand grants, diag-grant script, grants-ro query account, kudo host-diag recipe, container diag function. Roll out to all hosts.

Spec: see parent design [[design-grant-based-host-diagnosis-for-agent-contai]] (flakes-uo8k).

- [x] sshd: AuthorizedKeysCommand for yjpark (static keys + unexpired grants with from= scope)
- [x] diag-grant script (allow/list/revoke) + /run/diag-grants.d tmpfiles (sudo: yjpark already has NOPASSWD ALL)
- [x] grants-ro forced-command query account (source-IP identification, accept-any-key AKC scoped to the mesh range)
- [x] kudo host-diag recipe (status + runbook + leftover reminder), informational only
- [x] container `diag` fish function (grant-gated shared key at ~/.ssh/yolo_diag)
- [x] import mixin on all hosts; eval check (all 6 hosts); script unit tests; commit
- [ ] live verification on edger/p2 (deploy: rebuild hosts, real grant, real diagnosis, revoke, reboot-safety)

## Container-side live check (2026-12-10, edger's yolo)

- /etc/incus-hostname stamp = edger, ~/.ssh/yolo_diag present and 0600
- diag fish function installed and loads
- ssh with yolo_diag to edger BEFORE any grant: denied (Connection closed) — gating observed live
