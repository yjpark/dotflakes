---
# flakes-z6d6
title: 'mbp: enroll macOS laptop into headscale and manage via .flakes'
status: in-progress
type: feature
priority: normal
created_at: 2026-12-11T11:52:33Z
updated_at: 2026-12-11T13:42:23Z
---

Enroll YJ's MacBook Pro (currently reached via LAN IP 10.0.4.39 through diag-ssh) into the headscale mesh (https://headscale.yjpark.org, 100.127.0.0/16, MagicDNS *.yjpark.headscale) and manage its user environment with standalone Home Manager from this flake.

Relates to [[flakes-hs7x]] (headscale rollout), [[flakes-uo8k]] (grant-based host diagnosis), and [[flakes-huje]] (diag-ssh).

## Context
- MBP currently has no NixOS system config; flake.nix already enables aarch64-darwin/x86_64-darwin, packs/home/common/options.nix sets /Users/<user> on Darwin, and packs/home/host/default.nix skips Linux-only modules.
- Standalone Home Manager cannot manage root system daemons on macOS (only user LaunchAgents). tailscaled needs root for utun + MagicDNS.
- Decision: use the official Tailscale macOS app (Network Extension) as the root service, configured against headscale; keep .flakes for user-level config. (Alternative if full system-level Nix management is later desired: add nix-darwin and run pkgs.tailscale as a launchd.daemons service.)

## Plan / Spec
1. Enroll MBP into headscale (manual one-time bootstrap on the MBP):
   - Install Tailscale for macOS: https://pkgs.tailscale.com/stable/Tailscale-latest-macos.zip (or https://tailscale.com/download/mac).
   - Mint a fresh reusable/short-lived preauth key on hub (do NOT reuse bootstrap key ID 2 slated for revocation in flakes-hs7x):
     ssh root@hub.yjpark.headscale 'headscale preauthkeys create --user 1 --reusable --expiration 24h'
   - On the MBP, launch Tailscale.app once (grants Network Extension permission), then run:
     sudo tailscale up --login-server=https://headscale.yjpark.org --auth-key=<key> --accept-dns=true
     (or log in via the headscale node-register URL printed by tailscaled if not using an auth key).
   - Verify from edger/yolo: tailscale status, ping <mbp>.yjpark.headscale, tailscale netcheck on the MBP (domestic DERP / P2P).
2. Add standalone Home Manager config for the MBP:
   - Add mixins/home/hosts/<mbp-hostname>.nix (or a dedicated headless entry like yjpark@wsl if the MBP hostname collides) importing home/yjpark-cli.nix, keeping GUI-only packages out.
   - Ensure Darwin activation works cleanly from a fresh checkout (first run: nix run .#activate-home or nix run home-manager -- switch --flake .#yjpark@<mbp>).
   - Confirm packs/home/common packages/programs evaluate and build on aarch64-darwin (gate any Linux-only programs that slip past the host pack).
3. (Follow-up / optional) Port diag-grant to macOS so 'diag <mbp>' works without diag-ssh:
   - Today mixins/nixos/services/diag-grants uses systemd tmpfiles (/run/diag-grants.d), sshd AuthorizedKeysCommand staging into /run, and sops-nix system secrets — all NixOS-specific.
   - A macOS port would need: a launchd/bootstrap script staging the AKC + grant dir under a root-owned path (e.g. /var/db/diag-grants + a boot-time cleanup since macOS /var/run persists across reboots), an /etc/ssh/sshd_config Match block for yjpark, and the shared yolo_diag public key scoped from= the source host's mesh IP.
   - Until then, diag-ssh remains the working path for the MBP.

## Verification
- [ ] MBP enrolled and visible in 'headscale nodes list' on hub with a 100.127.0.x IP
- [ ] MagicDNS resolution + SSH from yolo container to yjpark@<mbp>.yjpark.headscale (once granted)
- [x] Home Manager 'yjpark@mbp' evaluates and activates on x86_64-darwin (Intel MBP, macOS 15.8.3; deployed via diag-ssh)
- [ ] Expire the temporary MBP preauth key on hub after enrollment

## Progress (2026-12-11)
- MBP enrolled in headscale as `yjpark-mbp` (`100.127.0.5`, macOS). MagicDNS `yjpark-mbp.yjpark.headscale` resolves from the yolo container.
- Tailscale.app standalone zip installed; CLI is available at `/usr/local/bin/tailscale` (interactive shell) and `/Applications/Tailscale.app/Contents/MacOS/Tailscale`.
- Active diag-ssh grant from edger: `yjpark@10.0.4.39` via `10.100.0.1:22221` (`diag-22221` in yolo).

## Blocker found during verification
- Mesh WireGuard data plane on the MBP is not passing traffic: `tailscale status` shows `tx >0 rx 0` for ALL peers (both edger and hub), and TCP to mesh IPs (`100.127.0.1:22`, `100.127.0.2:22`) times out, while `tailscale ping` (disco) succeeds and container -> `100.127.0.5:22` times out.
- MBP routing table correctly sends `100.64/10` to Tailscale's `utun9`, and macOS Application Firewall is disabled.
- Prime suspect: Clash Verge (`verge-mihomo`) TUN mode (`utun1024`, `198.18.0.1`, prefix routes `1/8`, `2/7`, `4/6`, `8/5`, `16/4`, `32/3`...) and/or ZeroTier running concurrently, interfering with Tailscale's Network Extension UDP traffic.
- Next check: temporarily disable Clash Verge TUN mode (or quit ZeroTier) on the MBP and verify `rx` counters increase / `nc -vz 100.127.0.1 22` succeeds.

## Progress (2026-12-11 — .flakes)
- Added `mixins/home/hosts/mbp.nix` (headless host mixin; `home-configs.nix` auto-generates `yjpark@mbp`, `activate-home.nix` matches `hostname -s = mbp`).
- Verified `nix eval` of `.#legacyPackages.aarch64-darwin.homeConfigurations."yjpark@mbp"` (/Users/yjpark, 102 packages) and `activationPackage.drvPath`; formatted with `nix fmt`.
- Requested kudo job `1796991514676-2304649-49` on edger to list headscale nodes on hub for renaming `yjpark-mbp` -> `mbp` (pending approval at time of writing).

## Deployment (2026-12-11)
- Pulled `260b44a` into `/Users/yjpark/.flakes` on the MBP via the renewed `diag-ssh` grant and ran `nix run .#default`.
- `yjpark@mbp` activated successfully; fish, starship, kitty, alacritty, nvim, jj, beans are in `~/.nix-profile/bin/` (Zed installed under Home Manager Apps).
- Note: existing `/Users/yjpark/.ssh/config` matched the Home Manager target and was left untouched by activation.

## ZeroTier moon & Tailscale debugging (2026-12-11)
- ZeroTier on MBP: installed `packs/nixos/host/zerotier/0000007a6ad99c17.moon` into `/Library/Application Support/ZeroTier/One/moons.d/` and restarted `com.zerotier.one`. Moon root `47.104.160.83:9993` active (`listmoons` waiting=false); node `de2bea9b01` ONLINE on `yjpark` (`172.22.1.11`). `/etc/hosts` on the MBP already had the `*.yjpark.zerotier` names. Note: passwordless sudo enabled on MBP for yjpark.
- Headscale data plane still blocked: restarted the macOS Tailscale Network Extension, disabled Clash Verge TUN (`utun1024` gone), macOS firewall off, clocks in sync, no system proxies. `LastHandshake` is zero for all peers.
- MBP packet capture (`udp port 41641`): `edger` (`10.0.4.2:41641`) answers 124-byte disco pings from the MBP in ~3ms (110-byte pong), but drops/ignores the MBP's 1348-byte handshake packets. Next step: check/restart `tailscaled` on `edger` (NixOS tailscale 1.96.5 vs MBP 1.106.4).
