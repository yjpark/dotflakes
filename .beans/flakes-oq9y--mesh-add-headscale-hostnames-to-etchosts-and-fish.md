---
# flakes-oq9y
title: 'mesh: add headscale hostnames to /etc/hosts and fish diag completions'
status: completed
type: feature
priority: normal
created_at: 2026-12-12T14:45:36Z
updated_at: 2026-12-12T15:46:11Z
---

Headscale MagicDNS names (*.yjpark.headscale) resolve via DNS only, so fish's ssh/scp/diag tab-completion misses them (unlike *.yjpark.zerotier which are in /etc/hosts via packs/nixos/host/zerotier/zerotier.nix), and the 'diag' fish function has no custom completions.

## Plan
- Add a shared list of mesh headscale hosts (hub, edger, a13, p2, mbp, sora -> 100.127.0.1..6, FQDNs under yjpark.headscale) to /etc/hosts on NixOS hosts (networking.extraHosts in packs/nixos/host/tailscale.nix) and on nix-darwin hosts (networking.extraHosts in packs/darwin/default.nix, if supported).
- Add fish completions for 'diag' (programs.fish.completions.diag) in packs/home/container/diag.nix so 'diag <TAB>' lists mesh host short names.

## Summary of Changes
- Added headscale mesh FQDNs (hub/edger/a13/p2/mbp/sora.yjpark.headscale) to networking.extraHosts in packs/nixos/host/tailscale.nix.
- Added idempotent marked /etc/hosts block in packs/darwin/default.nix activation script (preserves existing ZeroTier entries).
- Added programs.fish.completions.diag in packs/home/container/diag.nix for mesh short names.
Verified evaluation of nixosConfigurations.edger and darwinConfigurations.sora.

## Follow-up
On nix-darwin, system.activationScripts.headscaleHosts ran before 'networking' (which restores /etc/hosts.before-nix-darwin), so the block was overwritten on mbp. Add deps = [ "networking" "etc" ]; to the Darwin activation script.
