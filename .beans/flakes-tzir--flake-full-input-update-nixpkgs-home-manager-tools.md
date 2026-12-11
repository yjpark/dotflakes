---
# flakes-tzir
title: 'flake: full input update (nixpkgs, home-manager, tools) and host rebuilds'
status: in-progress
type: task
priority: normal
created_at: 2026-12-11T16:02:14Z
updated_at: 2026-12-11T17:50:16Z
---

Run 'nix flake update' across all inputs (long overdue; main nixpkgs is pinned to April 2026) and rebuild/switch reachable hosts. Follow-up to flakes-bsnz (targeted tailscale 1.106.4 bump).

## State
_as of 2026-12-12 01:20 CST_
state:       active — full nix flake update pushed (f2d706f), all 6 configs evaluate cleanly; builds running on edger (bfnlnu4mk) and a13 (bp9ps5egm)
where:       commit f2d706f on yjpark/main
next_action: switch edger, a13, p2, and hub to f2d706f when builds finish, verify core services (tailscale, sops, firewalld, home-manager), then update sora HM
open:        edger <-> sora DERP relay rx 0 (needs Tailscale reconnect on sora)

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
