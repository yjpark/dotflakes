---
# flakes-tzir
title: 'flake: full input update (nixpkgs, home-manager, tools) and host rebuilds'
status: in-progress
type: task
priority: normal
created_at: 2026-12-11T16:02:14Z
updated_at: 2026-12-12T14:48:26Z
---

Run 'nix flake update' across all inputs (long overdue; main nixpkgs is pinned to April 2026) and rebuild/switch reachable hosts. Follow-up to flakes-bsnz (targeted tailscale 1.106.4 bump).

## State
_as of 2026-12-12 05:37 CST_
state:       active — full update pushed; edger, a13, and p2 ALL boot-staged for 27.05 on next reboot (non-disruptive); hub built & closure copied, awaiting live-switch or reboot; sora switched to nix-darwin; mbp building nix-darwin
where:       commits f2d706f, fea5d32, d5c3e9a on yjpark/main
next_action: verify hub switch, apply boot-stage or NIXOS_NO_CHECK=1 per user choice on edger/a13/p2, then finish sora HM
open:        desktop hosts (edger/a13/p2) hit dbus->broker pre-switch inhibitor on 27.05; edger <-> sora DERP rx 0; p2 local mihomo broken (using a13 proxy)

## Plan
- [x] Run 'nix flake update' across all inputs
- [x] Fix breaking changes from updated nixpkgs / home-manager / nixvim / Podman 6
- [x] Remove temporary nixpkgs-tailscale pin (main nixpkgs is 27.05 with tailscale 1.106.4); drop solaar flake input for native programs.solaar
- [x] Pin nixpkgs-darwin-intel to nixos-26.05 for Intel MBP (26.11 dropped x86_64-darwin)
- [x] Evaluate all NixOS host configs (edger, p2, a13, hub) + homeConfigurations (yjpark@sora aarch64-darwin, yjpark@mbp x86_64-darwin)
- [ ] Build and switch reachable hosts (edger, p2, a13, hub, sora) and verify core services

## Migration notes
- programs.solaar replaced Solaar-Flake (removed solaar input).
- Podman 6: migrated registries.search/insecure to registries.settings (V2 registries.conf).
- GNOME extensions: dropped pano, hibernate-status-button, panel-to-bottom (removed upstream).
- Unfree: replaced per-module allowUnfreePredicate (overwritten by HM mergeConfig) with additive nixpkgs.config.allowUnfreePackages (+ discord-unwrapped, vim-plugin-AnsiEsc).
- nixvim: set programs.nixvim.nixpkgs.useGlobalPackages = true (new nixvim defaults to false, ignoring host allowUnfreePackages).
- Standalone HM (flake/home-configs.nix): instantiate pkgs with allowUnfreePackages so nixvim/unfree work on Darwin.
- jjui / mdbook-beans: skip on x86_64-darwin (dropped upstream).

## Build fixes during rollout
- Fixed caddyWithCloudflare FOD hash in mixins/nixos/services/incus-ingress/default.nix for Go/Caddy 2.11.9 (sha256-4Y3JgKVCpB5BD9bh3g3Q70o/hbK7uU53QUR1meu+EeA=).
- a13 hit ENOSPC on / (6G ZFS dataset, 1.5G old journals) and /nix/store (157G, pool 96% full): vacuumed journals to 200M and ran nix-collect-garbage -d on a13 and edger.

- Removed unused pkgs.displaylink from nixos/hosts/p2/hardware-configuration.nix (videoDrivers was commented out; Synaptics blocks automated 6.3.0 zip downloads).

- edger: staged 27.05 system for next boot via nixos-rebuild boot (bhlgevbxc); a13 (bjecmotjm) and p2 (bnpu0w0h7) boot-staging in progress.

- yolo container eval fails on 27.05: Node.js 25 support was removed (EOL 2026-06-01) — needs a container package bumped to Node 24/26.
