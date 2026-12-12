---
# flakes-8u32
title: 'mbp: switch Intel MacBook Pro to nix-darwin'
status: completed
type: feature
priority: normal
created_at: 2026-12-12T03:33:13Z
updated_at: 2026-12-12T15:45:59Z
---

Migrate the Intel MacBook Pro (x86_64-darwin, macOS 15.8.3) from standalone Home Manager to nix-darwin, using the nix-darwin-26.05 release branch matched to nixpkgs-darwin-intel (nixos-26.05, since nixpkgs 26.11 dropped x86_64-darwin). Relates to [[flakes-46vk]] (sora nix-darwin setup).

## State
_as of 2026-12-12 23:46 CST_
state:       wrapped — mbp switched to nix-darwin (darwin-system-26.05.d31953c) and verified
where:       commits e729e0e, a9a8ab6 on yjpark/main
next_action: none
open:        expanded nix-darwin coverage tracked in flakes-w1lx; shortcuts/browser in flakes-ey47

## Stages
### 2026-12-12 23:46 CST · wrapup
done:     switched Intel MBP to nix-darwin (26.05 pair) and verified system defaults + integrated Home Manager.
decided:  use nix-darwin-26.05 + nixos-26.05 for Intel Mac (26.11 dropped x86_64-darwin); drop kitty imagemagick dep on Darwin.
ruled out: HTTP/2 downloads (framing resets) and unproxied nix-daemon (slow direct CN fetches).
where:    darwin/common.nix, darwin/hosts/mbp.nix, packs/darwin/default.nix, packs/home/gui/common/kitty.nix

## Progress (2026-12-12)
- Added nix-darwin-intel input (github:nix-darwin/nix-darwin/nix-darwin-26.05 following nixpkgs-darwin-intel / nixos-26.05).
- Refactored shared config into darwin/common.nix with darwin/hosts/{sora,mbp}.nix; added darwinConfigurations.mbp (x86_64-darwin) in flake/darwin-configs.nix.
- Verified nix eval of .#darwinConfigurations.mbp.system.drvPath (darwin-system-26.05).

- Fixed repeated HTTP/2 framing-layer stream resets from cache.nixos.org by setting http2 = false and http-connections = 8 in /etc/nix/nix.conf on mbp (restricted settings are ignored from CLI for untrusted users).

- Added https_proxy/http_proxy (http://10.0.4.2:21102) to /Library/LaunchDaemons/org.nixos.nix-daemon.plist and reloaded via launchctl bootout/bootstrap (kickstart alone keeps the cached plist).

## Summary of Changes
Added nix-darwin-intel input (nix-darwin-26.05 + nixos-26.05 for Intel Mac support), factored shared darwin/common.nix, and added darwinConfigurations.mbp. Deployed and verified live on mbp (/run/current-system -> darwin-system-26.05.d31953c; AppleShowAllExtensions = 1; Home Manager profile active).
