---
# flakes-84s2
title: 'diag-grant: add ''self'' target for local agent containers and make ''allow'' optional'
status: completed
type: feature
priority: normal
created_at: 2026-12-11T14:35:03Z
updated_at: 2026-12-11T14:46:14Z
---

Allow an agent container on a NixOS host to SSH back into its own host via diag-grant, using the special target name 'self' (e.g. 'sudo diag-grant self 1h' or 'sudo diag-grant allow self 1h'), and make the 'allow' verb optional in diag-grant just like diag-ssh.

## Why
Cross-host diag-grant relies on tailscale0 masquerade so the target sees the source host's mesh IP. Same-host container -> host fails because:
1. container -> host mesh IP hairpins do not route;
2. connections to the bridge/LAN IP arrive with source 10.100.0.x, failing from=<mesh-ip>;
3. firewalld's incus zone rejects TCP 22 on incusbr0 (only 22220-22229 are open).

## Spec
- 'sudo diag-grant self [duration]' (or 'allow self'):
  - Write /run/diag-grants.d/self with expiry + from="10.100.0.0/24" <yolo_diag pubkey> (CIDR supported by OpenSSH from=).
  - Add a runtime-only firewalld rich rule accepting TCP 22 from 10.100.0.0/24 on incusbr0 (vanishes on reboot/firewalld restart; removed on revoke/expire).
  - Push ~/.ssh/config.d/diag-grant-self.conf into running agent containers (yolo) mapping 'Host <hostname> <hostname>.yjpark.headscale self' to HostName 10.100.0.1, User yjpark, IdentityFile ~/.ssh/yolo_diag, IdentitiesOnly yes — so both 'ssh <host>' and the 'diag <host>' fish helper work transparently.
  - Schedule a transient systemd timer (diag-grant-self-expire.timer) calling 'diag-grant expire self'.
- 'sudo diag-grant revoke self' / 'diag-grant expire self': remove grant file, remove runtime rich rule, remove container drop-in, stop timer.
- Make 'allow' optional: unknown first arg is treated as the target of allow (must be root), matching diag-ssh UX.
- [x] 'diag-grant list' displays the self grant clearly alongside IP grants.

## Summary of Changes
- Added 'self' target to diag-grant (mixins/nixos/services/diag-grants/diag-grant.bash): writes /run/diag-grants.d/self scoped from="10.100.0.0/24", applies a runtime-only firewalld rich rule allowing TCP 22 from the bridge subnet, pushes a Host <hostname> <hostname>.yjpark.headscale self drop-in into running agent containers pointing at 10.100.0.1, and schedules a transient diag-grant-self-expire timer. Revoke/expire removes all three.
- Made the 'allow' verb optional (unknown subcommand is treated as an allow target, matching diag-ssh) and added an 'expire' verb for timers.
- Updated default.nix usage comments.
- Verified with bash -n, a mocked lifecycle test (allow -> list -> revoke, including drop-in cleanup), and nix eval of edger toplevel.

Relates to [[flakes-z6d6]] and [[flakes-huje]].

## Fix (2026-12-11)
Live test on edger showed 'ssh edger' returned 'No route to host' because firewall-cmd without --zone adds the rich rule to the default (public) zone rather than incus. Added --zone=incus to both --add-rich-rule and --remove-rich-rule; verified 'ssh edger' from yolo succeeds.
