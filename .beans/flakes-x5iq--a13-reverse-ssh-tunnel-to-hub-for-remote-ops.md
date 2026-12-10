---
# flakes-x5iq
title: 'a13: reverse SSH tunnel to hub for remote ops'
status: completed
type: task
priority: normal
created_at: 2026-12-10T05:49:43Z
updated_at: 2026-12-10T06:30:06Z
---

Wire a13 into the hub reverse-tunnel setup (option 2: reachability only, no kudo node). Port 22024. Also seed irori drafts/ops-index.md.

- [x] Add a13 to ssh-reverse-hub mixin (port 22024) and import it on a13 — committed (5da7289), eval-verified
- [x] Seed irori drafts/ops-index.md with proxy/upgrade/tunnel/hub facts
- [x] Get a13 /etc/ssh/ssh_host_ed25519_key.pub → hub tunnel user authorizedKeys + knownHosts.a13 + Host a13 block (26e5502)
- [x] Switch a13 + hub, tunnel verified working

## Summary of Changes

a13 joins the hub reverse-tunnel setup via the common mixin (mixins/nixos/services/ssh-reverse-hub.nix), port 22024. Commits 5da7289 (a13 side) and 26e5502 (hub side: host key, knownHosts.a13, Host a13 block). Reachability only — no kudo node/hub/onecli on a13, per decision (battery-powered laptop).
