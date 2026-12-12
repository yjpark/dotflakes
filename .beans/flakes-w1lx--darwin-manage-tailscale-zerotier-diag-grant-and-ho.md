---
# flakes-w1lx
title: 'darwin: manage Tailscale, ZeroTier, diag-grant, and Homebrew via nix-darwin'
status: todo
type: feature
created_at: 2026-12-12T13:50:02Z
updated_at: 2026-12-12T13:50:02Z
---

Expand nix-darwin coverage on sora (Apple Silicon) and mbp (Intel) so host-level services and settings currently configured manually are declarative. Relates to [[flakes-46vk]] (sora nix-darwin) and [[flakes-8u32]] (mbp nix-darwin).

## Current state
nix-darwin already manages hostnames, basic system.defaults (Dock autohide, Finder extensions, key repeat), mtr/nmap/iperf3, and the integrated Home Manager profile (home/yjpark.nix). The Nix daemon is left to the existing installers (nix.enable = false: Determinate Nixd on sora, official Nix on mbp).

## Scope
1. Tailscale / Headscale:
   - Evaluate running tailscaled as a nix-darwin launchd.daemons service (or services.tailscale if available) against https://headscale.yjpark.org with MagicDNS via scutil, vs. keeping the official Tailscale.app NetworkExtension (which handles macOS DNS/VPN permissions natively). Document the trade-off and pick one.
   - Enroll both Macs declaratively or via a one-time documented bootstrap; resolve the ZeroTier/Tailscale coexistence cleanly.
2. ZeroTier:
   - Declaratively install the moon (packs/nixos/host/zerotier/0000007a6ad99c17.moon) into /Library/Application Support/ZeroTier/One/moons.d/, join 565799d8f6457a8a, and manage /etc/hosts entries for *.yjpark.zerotier (networking.hosts / environment.etc).
3. diag-grant / SSH diagnosis on macOS:
   - Port diag-grant to macOS: stage yjpark-grants-akc + AuthorizedKeysCommand in /etc/ssh/sshd_config (via nix-darwin programs.sshd / openssh options), store grant state under root-owned /var/db/diag-grants with a boot-time cleanup (macOS /var/run persists across reboots), and open Remote Login / sshd access for mesh peers.
4. System defaults & security:
   - Expand system.defaults (screenshot location, trackpad tap-to-click, menu bar clock, software update behavior) and enable Touch ID for sudo (security.pam.services.sudo_local.touchIdAuth) if desired over passwordless sudo.
   - Manage system DNS / proxy bypass if needed (avoiding the Clash Verge TUN conflict seen on mbp).
5. Homebrew (optional):
   - Add nix-darwin's homebrew module (or nix-homebrew) for GUI casks / Mac App Store apps not packaged in nixpkgs.

## Verification
- [ ] darwin-rebuild switch on sora and mbp applies new settings without breaking mesh SSH or the Nix daemon
- [ ] tailscale status + MagicDNS + diag-grant verified on both Macs
- [ ] ZeroTier moon + peers reachable on both Macs
