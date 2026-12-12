---
# flakes-8u32
title: 'mbp: switch Intel MacBook Pro to nix-darwin'
status: in-progress
type: feature
priority: normal
created_at: 2026-12-12T03:33:13Z
updated_at: 2026-12-12T03:34:10Z
---

Migrate the Intel MacBook Pro (x86_64-darwin, macOS 15.8.3) from standalone Home Manager to nix-darwin, using the nix-darwin-26.05 release branch matched to nixpkgs-darwin-intel (nixos-26.05, since nixpkgs 26.11 dropped x86_64-darwin). Relates to [[flakes-46vk]] (sora nix-darwin setup).

## Progress (2026-12-12)
- Added nix-darwin-intel input (github:nix-darwin/nix-darwin/nix-darwin-26.05 following nixpkgs-darwin-intel / nixos-26.05).
- Refactored shared config into darwin/common.nix with darwin/hosts/{sora,mbp}.nix; added darwinConfigurations.mbp (x86_64-darwin) in flake/darwin-configs.nix.
- Verified nix eval of .#darwinConfigurations.mbp.system.drvPath (darwin-system-26.05).
