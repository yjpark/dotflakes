---
# flakes-20vs
title: 'diag-ssh: EXIT trap fails with ''port: unbound variable'' when allow aborts'
status: completed
type: bug
priority: normal
created_at: 2026-12-11T14:19:54Z
updated_at: 2026-12-11T14:20:43Z
---

When `diag-ssh allow <target>` fails mid-setup (e.g. ssh-copy-id connection closed), the EXIT trap in cmd_allow references $port, which was declared `local` inside cmd_allow. By the time the EXIT trap runs after `die` unwinds the function scope, $port is unset under `set -u`, printing `line 1: port: unbound variable` instead of cleanly revoking the partial grant.

Observed on edger when running `sudo diag-ssh yjpark@10.0.4.2` (2026-12-11).

Fix: expand $port into the trap command when installing the trap (after pick_port succeeds), so the EXIT trap does not depend on cmd_allow's local variable scope. Verify with bash -n and a mocked failing allow run.

## Summary of Changes
Expanded $port into the EXIT trap command string at trap-install time in cmd_allow (mixins/nixos/services/diag-grants/diag-ssh.bash), so cleanup still receives the allocated proxy port after die unwinds cmd_allow's local scope under set -u. Verified with bash -n and a simulated failing-allow trap test.
