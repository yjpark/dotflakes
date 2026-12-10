---
# flakes-wm7z
title: Integrate grant-based host diagnosis and temporary SSH into kudo
status: draft
type: feature
priority: low
created_at: 2026-12-10T15:11:57Z
updated_at: 2026-12-10T15:11:57Z
---

Follow-up to flakes-e1e7 (diag-grants) and flakes-huje (diag-ssh), which proved the model with host-only bash scripts. Eventually move the grant lifecycle into kudo so the console provides visibility/control and the mirrored context log provides an immutable audit trail.

## Motivation
Today YJ runs sudo diag-grant / sudo diag-ssh on the host; grants live in tmpfs (/run/diag-grants.d, /run/diag-ssh) and audit history is split across local sudo/journald logs. kudo already has governed recipes (Styx verdicts), a web console, and an R2-mirrored context/event log.

## Proposed design
- New kudo recipes (e.g. host-diag / host-shell): an agent requests temporary access to a target (mesh host or unmanaged IP, user, duration, read-only vs full root).
- Approval flow in kudo-console: shows requester node, target, TTL, and requested privilege; YJ approves/denies in the GUI (Styx rule: status checks auto-allowed; shell/root grants require human approval).
- Host-side kudo node executes the approved grant using the proven diag-grants / diag-ssh mechanics (ephemeral ed25519 key, bridge-local systemd-socket-proxyd on 10.100.0.1:22220-22229 for unmanaged IPs, authorized_keys AKC for mesh hosts), pushing only the ephemeral key + pinned HostKeyAlias config into yolo.
- Console dashboard: active grants across all hosts with countdown timers and a one-click Revoke button; auto-expiry at TTL.
- Immutable audit: log grant_requested, grant_approved/denied (approver identity), key_injected, session_opened/closed, commands_run (where captured), and grant_revoked/expired into kudo's context log mirrored to R2.

- [ ] Design kudo recipe + Styx approval rules for host diagnosis vs root shell
- [ ] Implement host-node grant executor in kudo (porting diag-grants/diag-ssh)
- [ ] kudo-console grants view (request approval, active TTLs, revoke)
- [ ] Structured audit events in the mirrored kudo log
- [ ] Retire/deprecate standalone bash entrypoints once kudo parity is verified

Relates to [[diag-grant-implement-grant-based-host-diagnosis]] (flakes-e1e7) and [[diag-ssh-temporary-root-access-to-unmanaged-hosts]] (flakes-huje).
