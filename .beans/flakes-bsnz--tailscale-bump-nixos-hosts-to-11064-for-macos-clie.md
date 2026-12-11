---
# flakes-bsnz
title: 'tailscale: bump NixOS hosts to 1.106.4 for macOS client compatibility'
status: in-progress
type: bug
priority: normal
created_at: 2026-12-11T15:59:44Z
updated_at: 2026-12-11T16:00:52Z
---

NixOS hosts run tailscale 1.96.5 from the repo's April 2026 nixpkgs pin, which cannot complete WireGuard handshakes with tailscale 1.106.4 clients (mbp, sora, and nixos-unstable userspace test). Proven via controlled A/B test on p2 (see flakes-z6d6): 1.106.4 <-> 1.106.4 works, 1.96.5 <-> 1.96.5 works, 1.106.4 <-> 1.96.5 drops handshakes (rx 0).

## Plan
- Add a pinned nixpkgs-tailscale input (rev a349d4b3ce421fa2a68b233bf13609665ebf0884, nixos-unstable with tailscale 1.106.4) to flake.nix, with a comment to drop the extra input once the main nixpkgs pin reaches >= 1.106.
- Set services.tailscale.package in packs/nixos/host/tailscale.nix to that input's tailscale package.
- [x] Verified nix eval of edger and p2 toplevels with services.tailscale.package.version = 1.106.4
- [ ] Build + switch p2 and edger, confirm 'tailscale version' = 1.106.4 on both, and test mesh SSH to sora (100.127.0.6:22) from the yolo container.
