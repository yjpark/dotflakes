---
# flakes-z6d6
title: 'mbp: enroll macOS laptop into headscale and manage via .flakes'
status: in-progress
type: feature
priority: normal
created_at: 2026-12-11T11:52:33Z
updated_at: 2026-12-11T15:58:39Z
---

Enroll YJ's MacBook Pro (Intel, macOS 15.8.3; reached via LAN IP 10.0.4.39 through diag-ssh) into the headscale mesh (https://headscale.yjpark.org, 100.127.0.0/16, MagicDNS *.yjpark.headscale) and manage its user environment with standalone Home Manager from this flake.

Relates to [[flakes-hs7x]] (headscale rollout), [[flakes-uo8k]] (grant-based host diagnosis), and [[flakes-huje]] (diag-ssh).

## State
_as of 2026-12-11 23:05 CST_
state:       parked — MBP went to sleep mid-build (2026-12-11 23:10 CST); resume 2026-12-12 with MBP awake (`caffeinate`)
where:       commits 260b44a, 6694d57, 5e81efe, b6140e7, 65e3f21, 8802ec9, 3f31a5a on `yjpark/main`
next_action: finish testing Tailscale 1.96.5 on MBP (background build `b1ho9h66d` may still be running) to confirm the 1.96.5 vs 1.106.4 hypothesis
open:        whether Nix tailscaled 1.96.5 on MBP completes a WireGuard handshake with edger (1.96.5); if not, suspect macOS 15.8.3 Intel NetworkExtension / headscale netmap

## Handover
- **Working**: `ssh edger` from `yolo` via `sudo diag-grant self` (runtime firewalld rule in `incus` zone + `diag-grant-self.conf` drop-in). On MBP, `yjpark@mbp` Home Manager is active (`~/.flakes`, CLI `nix run .#default`; binaries incl. `mtr`, `nmap`, `iperf3`). ZeroTier moon `0000007a6ad99c17` installed at `/Library/Application Support/ZeroTier/One/moons.d/` (`172.22.1.11` ONLINE). Passwordless sudo is enabled on both `edger` and `mbp` for their users.
- **Access**: `diag-22221` (`yjpark@10.0.4.39` via `10.100.0.1:22221`, 2h grant until ~00:28 CST) reaches the MBP; `ssh edger` reaches `edger` (`yjpark`, fish login shell — wrap loops in `bash -lc`). From `edger`, hub admin works via `ssh -o IdentitiesOnly=yes -i ~/.ssh/hub-deploy-ed25519 root@100.127.0.1`.
- **Established on headscale**: node `mbp` (ID 5, NodeKey `[QZYT6]`) is `online`, not expired, no duplicates. `edger ↔ hub` WireGuard works (both 1.96.5). MBP Tailscale.app **1.106.4** gets disco pongs (2ms direct to `edger:41641`) but **never completes a WireGuard handshake** (`LastHandshake` zero for all peers, `rx 0`).
- **Packet captures**: MBP sends 1348-byte UDP packets every 5s to `10.0.4.2:41641` (vs 124/110-byte disco ping/pong). `edger`'s `enp37s0` **receives** them (and raw 1348-byte test UDP packets arrive fine), but `edger`'s `tailscaled` **1.96.5** drops them without replying. Clash Verge TUN was turned off (`utun1024` gone), macOS firewall off, clocks in sync, no proxies.
- **Build ready**: flake Tailscale 1.96.5 is already in the MBP Nix store at `/nix/store/3j68af9674lx2i8w001kx6fw85ssqv1n-tailscale-1.96.5` (fetched from cache.nixos.org just before the MBP slept). A single-use 1h preauth key was minted on hub (~22:47 CST, expires ~23:47 CST if unused). At 23:05 CST `diag-22221` timed out during banner exchange — check if the MBP is awake.
- **Next steps**:
  1. Check `b1ho9h66d` / `pgrep -fl nix` on MBP (`diag-22221`, renew via `sudo diag-ssh yjpark@10.0.4.39 2h` on `edger` if expired).
  2. Once built (`<store-path>`), run: `sudo <store-path>/bin/tailscaled --tun=userspace-networking --socks5-server=localhost:11080 --state=/tmp/ts196.state --socket=/tmp/ts196.sock --port=41642 --statedir=/tmp/ts196 &`
  3. `sudo <store-path>/bin/tailscale --socket=/tmp/ts196.sock up --login-server=https://headscale.yjpark.org --auth-key=<fresh-key> --hostname=mbp-ts196 --accept-dns=false`
  4. Check `tailscale --socket=/tmp/ts196.sock status --json` (`LastHandshake` on `edger`) and `curl --socks5-hostname localhost:11080 -m 5 telnet://100.127.0.2:22` (expect `SSH-2.0-OpenSSH...`).
  5. Clean up: kill test tailscaled, `rm -rf /tmp/ts196*`, delete `mbp-ts196` on hub (`headscale nodes delete -i <id>`), expire preauth key.

## Stages
### 2026-12-11 23:05 CST · implement + diagnose
done:     MBP Home Manager (`yjpark@mbp`) + mtr/nmap/iperf3 deployed; ZeroTier moon configured; `diag-grant self` + optional `allow` shipped (with `--zone=incus` fix); host diag tools shipped; packet captures isolated Tailscale drop to `edger` 1.96.5 dropping MBP 1.106.4 handshakes.
decided:  Use official Tailscale.app on macOS + standalone Home Manager (no nix-darwin for now); `diag-grant self` uses runtime firewalld rich rule on `incus` + container SSH drop-in; test 1.96.5 in userspace mode on MBP to isolate version gap.
ruled out: Clash TUN conflict (TUN off, still `rx 0`); headscale expired/duplicate node (clean); host firewall on `edger` port 22 for mesh peers (`edger ↔ hub` works); kudo for interactive diag (approval UI unstable).
where:    mixins/home/hosts/mbp.nix, packs/nixos/host/packages/diag.nix, mixins/nixos/services/diag-grants/{diag-grant,diag-ssh}.bash; background build `b1ho9h66d`.
session:  84c93699-2295-4bf6-9c69-7a8b184da8da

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
- [x] MBP enrolled and visible in 'headscale nodes list' on hub with a 100.127.0.x IP (`mbp`, 100.127.0.5)
- [ ] MagicDNS resolution + SSH from yolo container to yjpark@mbp.yjpark.headscale (blocked on WireGuard handshake issue)
- [x] Home Manager 'yjpark@mbp' evaluates and activates on x86_64-darwin (Intel MBP, macOS 15.8.3; deployed via diag-ssh)
- [ ] Expire the temporary MBP preauth key on hub after enrollment

## Progress (2026-12-11)
- MBP enrolled in headscale as `mbp` (`100.127.0.5`, macOS). MagicDNS `mbp.yjpark.headscale` resolves from the yolo container.
- Tailscale.app standalone zip installed; CLI is available at `/usr/local/bin/tailscale` (interactive shell) and `/Applications/Tailscale.app/Contents/MacOS/Tailscale`.
- Active diag-ssh grant from edger: `yjpark@10.0.4.39` via `10.100.0.1:22221` (`diag-22221` in yolo).

## Blocker found during verification
- Mesh WireGuard data plane on the MBP is not passing traffic: `tailscale status` shows `tx >0 rx 0` for ALL peers (both edger and hub), and TCP to mesh IPs (`100.127.0.1:22`, `100.127.0.2:22`) times out, while `tailscale ping` (disco) succeeds and container -> `100.127.0.5:22` times out.
- MBP routing table correctly sends `100.64/10` to Tailscale's `utun9`, and macOS Application Firewall is disabled.
- Clash Verge TUN mode was disabled and `utun1024` disappeared, but `rx 0` persisted; packet captures on both ends then showed `edger` 1.96.5 dropping the MBP 1.106.4 handshake packets.

## Progress (2026-12-11 — .flakes)
- Added `mixins/home/hosts/mbp.nix` (`home-configs.nix` auto-generates `yjpark@mbp`, `activate-home.nix` matches `hostname -s = mbp`).
- Activated `yjpark@mbp` on the MBP (`/Users/yjpark`, 102 packages + mtr/nmap/iperf3). Existing `/Users/yjpark/.ssh/config` matched the Home Manager target and was left untouched.

## Root cause confirmed (2026-12-11 23:58 CST)
Controlled A/B test on p2 with a temporary userspace node `p2-ts110` (100.127.0.7, deleted after test):
- **1.106.4 ↔ 1.96.5 fails on Linux too**: `p2-ts110` (nixos-unstable tailscale 1.106.4 on p2) got a 23ms direct disco pong from edger (1.96.5), but `tx 8136 rx 0` and SOCKS5 to `100.127.0.2:22` timed out — identical to mbp and sora.
- **1.106.4 ↔ 1.106.4 works**: `p2-ts110` ↔ sora (1.106.4) established live WireGuard traffic (`tx 1980 rx 1788`).
- **1.96.5 ↔ 1.96.5 works**: p2 ↔ edger (18 MB+ transferred).
Conclusion: NOT macOS, Clash Verge, firewalld, or headscale config. The repo's pinned nixpkgs ships tailscale 1.96.5, which cannot complete WireGuard handshakes with tailscale 1.106.4 clients (handshake packets padded to 1348 bytes are silently dropped).
Fix direction: upgrade tailscale on NixOS hosts to 1.106.4 (either targeted package override in packs/nixos/host/tailscale.nix or a full nixpkgs flake update).
