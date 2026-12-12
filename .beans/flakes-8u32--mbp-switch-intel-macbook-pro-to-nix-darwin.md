---
# flakes-8u32
title: 'mbp: switch Intel MacBook Pro to nix-darwin'
status: in-progress
type: feature
priority: normal
created_at: 2026-12-12T03:33:13Z
updated_at: 2026-12-12T13:34:02Z
---

Migrate the Intel MacBook Pro (x86_64-darwin, macOS 15.8.3) from standalone Home Manager to nix-darwin, using the nix-darwin-26.05 release branch matched to nixpkgs-darwin-intel (nixos-26.05, since nixpkgs 26.11 dropped x86_64-darwin). Relates to [[flakes-46vk]] (sora nix-darwin setup).

## State
_as of 2026-12-12 21:33 CST_
state:       active — mbp nix-darwin config pushed and evaluated (e729e0e, darwin-system-26.05); streamed cached 219MB nixpkgs source from edger, set http2=false in /etc/nix/nix.conf, proxied nix-daemon via launchd plist (10.0.4.2:21102), build + switch running (b7kf2hl9t)
where:       commit e729e0e on yjpark/main
next_action: verify darwin-rebuild switch completes on mbp, then verify system defaults and integrated Home Manager

## Progress (2026-12-12)
- Added nix-darwin-intel input (github:nix-darwin/nix-darwin/nix-darwin-26.05 following nixpkgs-darwin-intel / nixos-26.05).
- Refactored shared config into darwin/common.nix with darwin/hosts/{sora,mbp}.nix; added darwinConfigurations.mbp (x86_64-darwin) in flake/darwin-configs.nix.
- Verified nix eval of .#darwinConfigurations.mbp.system.drvPath (darwin-system-26.05).

- Fixed repeated HTTP/2 framing-layer stream resets from cache.nixos.org by setting http2 = false and http-connections = 8 in /etc/nix/nix.conf on mbp (restricted settings are ignored from CLI for untrusted users).

- Added https_proxy/http_proxy (http://10.0.4.2:21102) to /Library/LaunchDaemons/org.nixos.nix-daemon.plist and reloaded via launchctl bootout/bootstrap (kickstart alone keeps the cached plist).
