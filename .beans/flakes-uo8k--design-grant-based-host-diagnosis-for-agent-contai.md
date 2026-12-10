---
# flakes-uo8k
title: 'Design: grant-based host diagnosis for agent containers'
status: completed
type: task
created_at: 2026-12-10T08:53:05Z
updated_at: 2026-12-10T08:53:05Z
---

Approved design for how agent sessions in containers get short-lived, explicit, host-scoped diagnosis access to NixOS hosts. Captured in body.

## Approved design (2026-12-10)

Goal: agent sessions run only in containers; hosts hold no agentic tooling and no
standing proxy/AI wiring. When an agent needs host-level diagnosis, YJ grants
short-lived access explicitly. Sudo stays in YJ's hands; kudo is informational
runbook/status only.

### Principles
- No standing tunnels, no special diag user, no container sshd, no per-yolo keys.
- Trust unit = the yolo's **host** (host key is the credential); containers hold nothing secret.
- Transport host↔host = headscale (tailscale0, 100.127.0.0/16, MagicDNS
  `*.yjpark.headscale`); yolo exits via its own host (`ssh -J 10.100.0.1`).
  ZeroTier (kudo peering) and hub reverse tunnels stay untouched.
- Grants are local files in `/run/diag-grants.d/` (tmpfs → reboot revokes all),
  expiry checked at login time. Single source of truth, no mirrors.

### Mechanism (per host)
1. `yjpark` sshd auth via `AuthorizedKeysCommand`: static laptop keys
   (`/etc/ssh/yjpark-authorized-keys`, declarative) + every unexpired grant,
   each emitted with `from="<granted host tailscale IP>"`.
2. `diag-grant` script (installed declaratively, run via sudo, NOPASSWD for this
   command only): `allow <host> [duration]` resolves the granted host's tailscale
   IP via `tailscale status --json`, `ssh-keyscan`s its host key over the mesh,
   writes `/run/diag-grants.d/<host>` (expiry + key). `list`, `revoke <host>`.
3. `grants-ro` account: key-only, forced command, no shell. From a mesh source
   IP (`Match Address 100.127.0.0/16`) any key is accepted; the forced command
   identifies the caller via `tailscale whois`/`status --json` on the source IP
   and prints only the caller's own grant status (exists / expiry). Read-only,
   answers self-status only, no host-key registry file needed.
4. kudo `host-diag` recipe on every host node (informational):
   - granted: target list + expiry + ready-made `ssh -J 10.100.0.1 yjpark@<target>` commands
   - not granted: exact runbook — run `sudo diag-grant allow <this-host> 1h` **on the target**
   - after work: reminder of still-open grants (`diag-grant list` equivalent)
5. Container: `diag <host>` fish function = `ssh -J 10.100.0.1 yjpark@<host>`.

### Security properties
- Default state: only YJ's laptop keys authenticate; nothing for agents.
- Compromised mesh host can reach sshd but not authenticate without a grant.
- Grant answers only the caller's own status → the query channel leaks nothing.
- Registry-free: no hub dependency, nothing to go stale; enforcement is solely
  the target's grant file.

### Follow-up (separate bean, after live verification)
Agentic cleanup on hosts: move `packs/home/common/ai/` → container-only; revert
host half of onecli wiring (8db1ed0 / 3ea810c host parts: /etc/onecli-proxy-auth,
CA push, ck/cm host abbrs). Land only after a real diagnosis round-trip works.
