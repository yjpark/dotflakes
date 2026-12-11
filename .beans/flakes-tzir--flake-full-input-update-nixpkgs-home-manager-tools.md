---
# flakes-tzir
title: 'flake: full input update (nixpkgs, home-manager, tools) and host rebuilds'
status: todo
type: task
created_at: 2026-12-11T16:02:14Z
updated_at: 2026-12-11T16:02:14Z
---

Run 'nix flake update' across all inputs (long overdue; main nixpkgs is pinned to April 2026) and rebuild/switch reachable hosts. Follow-up to flakes-bsnz (targeted tailscale 1.106.4 bump).

## Plan
- [ ] Run 'mise run flake-update' (nix flake update) on a clean checkout
- [ ] Review major input bumps (nixpkgs, home-manager, jig, kudo, llm-agents, sops-nix, nixvim) for breaking changes / removed options
- [ ] If main nixpkgs now ships tailscale >= 1.106, remove the temporary nixpkgs-tailscale input from flake.nix and packs/nixos/host/tailscale.nix (flakes-bsnz)
- [ ] Evaluate all NixOS host configs + homeConfigurations (yjpark@mbp on x86_64-darwin, yolo container)
- [ ] Build and switch reachable hosts (p2, edger) and verify core services (tailscale/headscale, firewalld, incus, sops, home-manager, kudo)
