---
# flakes-46vk
title: 'sora: bootstrap Mac mini with nix-darwin and Home Manager'
status: completed
type: feature
priority: normal
created_at: 2026-12-11T15:20:52Z
updated_at: 2026-12-12T04:29:23Z
---

Set up YJ's new Mac mini declaratively using nix-darwin integrated with Home Manager, reusing the existing Home Manager packs. Planning only — hostname chosen ('sora', 空); do not implement until the design is confirmed.

Relates to [[flakes-z6d6]] (MBP standalone Home Manager + Tailscale findings), [[flakes-84s2]] (diag-grant), and [[flakes-hs7x]] (headscale mesh).

## State
_as of 2026-12-12 11:49 CST_
state:       active — nix-darwin config pushed (878cb53, refactored in e729e0e); darwin-rebuild build + switch running on sora (b8odron10), downloading 1.7 GiB closure with live cache.nixos.org connections
where:       commits 2b353db, 878cb53, e729e0e on yjpark/main
next_action: verify darwin-rebuild switch completes on sora (system defaults + integrated HM), then pull e729e0e (no-op rebuild) and test optional ZeroTier
open:        GitHub tarballs need a13 proxy (10.0.1.13:21102) on sora; ZeroTier on sora (172.22.1.4) still unanswered on ARP from p2

## Hostname (decided)
Avoid hardware-model names (e.g. 'macmini', 'mbp') so a second Mac mini or a hardware replacement doesn't force awkward names. Keep the existing names (edger, pc, mbp, a13, g1, p2, hub) unchanged.

DECIDED (2026-12-11): **`sora`** (空, "sky") — Japanese romaji codename theme (3–7 lowercase ASCII letters, no macrons/hyphens; avoid English homographs like 'take' and ambiguous long-vowel spellings). Record the Japanese word/meaning alongside the hardware model in `darwin/hosts/sora.nix`.

## Architecture / Spec
1. Flake wiring:
   - Add nix-darwin input to flake.nix: nix-darwin.url = "github:nix-darwin/nix-darwin/master"; nix-darwin.inputs.nixpkgs.follows = "nixpkgs".
   - Add flake/darwin-configs.nix (mirroring flake/nixos-configs.nix and flake/home-configs.nix) exposing darwinConfigurations.sora, with per-host modules under darwin/hosts/sora.nix (or mixins/darwin/) and shared system config under packs/darwin/.
   - Integrate Home Manager via inputs.home-manager.darwinModules.home-manager so the Mac mini reuses home/yjpark.nix / home/yjpark-cli.nix.
   - Add packs/home/darwin/ (alongside packs/home/gui/linux/) for macOS GUI app configs (e.g. ~/Library/Application Support/<app>/, Darwin-only packages).
   - Add mise task _switch-darwin (darwin-rebuild build + switch --flake .#sora) and update activate-home / AGENTS.md.

2. System configuration via nix-darwin:
   - macOS defaults (system.defaults): Dock, Finder (show extensions/path bar), keyboard repeat rate, trackpad, screenshot directory, appearance.
   - Touch ID for sudo (verify current nix-darwin option name, e.g. security.pam.services.sudo_local.touchIdAuth).
   - Shared diagnostic tools (tcpdump, mtr, nmap, iperf3, lsof, strace where Darwin-compatible) — see flakes-vubs.
   - Optional declarative Homebrew (nix-darwin homebrew module / nix-homebrew) for GUI casks not packaged in nixpkgs.

3. Mesh & diagnosis:
   - Headscale/Tailscale: evaluate running tailscaled via a nix-darwin launchd.daemons service against https://headscale.yjpark.org (with MagicDNS via scutil) vs. keeping the official Tailscale.app NetworkExtension. Note the open 1.96.5 vs 1.106.4 handshake issue from flakes-z6d6.
   - ZeroTier: install 0000007a6ad99c17.moon into /Library/Application Support/ZeroTier/One/moons.d/, join 565799d8f6457a8a, and manage /etc/hosts entries for *.yjpark.zerotier declaratively via nix-darwin networking.hosts / etc.
   - diag-grant on macOS: stage yjpark-grants-akc + /etc/ssh/sshd_config Match block (nix-darwin programs.sshd / openssh options where available), storing grant state under a root-owned /var/db/diag-grants with a boot-time cleanup since macOS /var/run persists across reboots.

## Verification
- [x] Hostname chosen and recorded (`sora`)
- [x] nix build .#darwinConfigurations.sora.system succeeds on the Mac mini
- [x] darwin-rebuild switch activates system + Home Manager generation cleanly (/run/current-system -> darwin-system-27.05.6aeca6d; AppleShowAllExtensions = 1)
- [x] Headscale enrollment, MagicDNS, and diag-ssh access from yolo container verified
- [ ] ZeroTier moon + *.yjpark.zerotier resolution verified (moon installed; ARP unanswered — check Clash TUN / macOS firewall)

## Summary of Changes
Added nix-darwin input, flake/darwin-configs.nix (darwinConfigurations.sora), packs/darwin/default.nix (nix.enable = false for Determinate Nixd, system.defaults, diag tools), darwin/common.nix + darwin/hosts/sora.nix (integrated Home Manager), and mise task _switch-darwin. Deployed and activated live on sora.

## Mesh note (2026-12-11)
- `sora` enrolled in headscale as 100.127.0.6 (ID 6) and Remote Login is enabled; LAN SSH from p2 (10.0.1.185:22) works.
- Same WireGuard block as mbp: `sora` (Tailscale.app 1.106.4) gets disco pongs from p2/edger (1.96.5) but `rx 0` on mesh TCP. Proven to be a tailscale 1.96.5 ↔ 1.106.4 incompatibility (see flakes-z6d6) — will be resolved once NixOS hosts upgrade tailscale to 1.106.4.
- ZeroTier on `sora`: authorized as 172.22.1.4 in console, moon installed, but ARP from p2 (172.22.1.5) still goes unanswered (`INCOMPLETE`) — check for Clash Verge TUN / macOS firewall on `sora` during setup.

## Progress (2026-12-12)
- Added nix-darwin input, flake/darwin-configs.nix (darwinConfigurations.sora), packs/darwin/default.nix (Determinate Nixd kept via nix.enable = false; system.defaults + mtr/nmap/iperf3), darwin/hosts/sora.nix (integrated Home Manager importing home/yjpark.nix), and mise task _switch-darwin.
- Verified nix eval of .#darwinConfigurations.sora.system.drvPath.
- sora initial standalone Home Manager activation (yjpark@sora) in progress via a13 proxy before switching to nix-darwin.
