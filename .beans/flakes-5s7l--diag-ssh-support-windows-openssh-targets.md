---
# flakes-5s7l
title: 'diag-ssh: support Windows OpenSSH targets'
status: todo
type: feature
created_at: 2026-12-10T15:18:54Z
updated_at: 2026-12-10T15:18:54Z
---

Extend diag-ssh (flakes-huje) to work against Windows hosts running the built-in OpenSSH Server. The edger-side transport (ephemeral ed25519 key, systemd-socket-proxyd on 10.100.0.1:22220-22229, TTL timer, container drop-in) is OS-agnostic and unchanged; only remote key install/removal needs a Windows path.

## Why current code fails on Windows
- Remote commands assume POSIX sh ('umask 077; mkdir -p ~/.ssh; cat >> ~/.ssh/authorized_keys', and 'grep -v' on revoke); default Windows OpenSSH sessions land in cmd.exe or PowerShell.
- ssh-copy-id does not work against Windows targets.
- Stock Windows sshd_config has 'Match Group administrators' -> AuthorizedKeysFile __PROGRAMDATA__/ssh/administrators_authorized_keys, so admin users ignore ~/.ssh/authorized_keys, and that file must have ACLs restricted to Administrators + SYSTEM or sshd rejects it.

## Proposed design
- Detect target OS automatically (e.g. probe 'ssh ... echo %OS%' / PowerShell check) or accept an explicit --windows / --os=windows flag on 'diag-ssh <user>@<ip>[:port]'.
- Windows install path (PowerShell over ssh):
  - Standard user: ensure $HOME\.ssh exists and append the ephemeral key + 'diag-ssh:<id>' marker to $HOME\.ssh\authorized_keys.
  - Admin user: append to $env:ProgramData\ssh\administrators_authorized_keys and set ACLs (icacls /inheritance:r /grant 'Administrators:F' /grant 'SYSTEM:F') so sshd accepts it.
  - If key auth fails, prompt for password on the host and pipe the PowerShell snippet over ssh (stdin) rather than ssh-copy-id.
- Windows revoke/expire path: run PowerShell over ssh to filter out lines containing 'diag-ssh:<id>' from whichever authorized_keys file was used (preserve the original if not found).
- Record os=windows in /run/diag-ssh/<port>/meta so expire/revoke picks the right cleanup path without re-probing.
- Optional follow-up: same bridge proxy pattern can tunnel RDP (TCP 3389) if desired, out of scope here.

- [ ] Implement Windows detection / --windows flag + PowerShell install & ACL handling
- [ ] Implement Windows revoke/expire cleanup
- [ ] Unit-test PowerShell snippet generation / OS dispatch; eval-check edger
- [ ] Live test against a Windows host with OpenSSH Server (admin + non-admin user, grant, container ssh, revoke)

Relates to [[diag-ssh-temporary-root-access-to-unmanaged-hosts]] (flakes-huje).
