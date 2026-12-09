---
# flakes-hs7x
title: Deploy Headscale and domestic DERP for all NixOS hosts
status: in-progress
type: feature
created_at: 2026-12-09T14:51:20Z
updated_at: 2026-12-09T14:51:20Z
---

## Approved design

- Run native NixOS Headscale on hub.yjpark.org behind the existing Caddy, using https://headscale.yjpark.org:443 and the existing public TCP 443 access.
- Use a DNS-only Cloudflare A record: headscale.yjpark.org -> 47.104.160.83. Cloudflare MCP is not exposed in the current agent session, so DNS must be added separately or MCP access enabled.
- Enable the embedded DERP with client verification and STUN on UDP 3478. Open UDP 3478 in the Alibaba Cloud security group and NixOS firewall. Disable official Tailscale DERP maps after verifying the embedded relay.
- Allocate Tailscale IPv4 addresses from 100.127.0.0/16 to avoid Alibaba DNS at 100.100.x.x. Keep the standard Tailscale IPv6 prefix.
- Enable MagicDNS with base domain yjpark.ts and do not override clients normal DNS servers.
- Configure all six physical NixOS hosts: edger, a13, g1, p2, pc, and hub. Incus containers are excluded.
- Enroll with a short-lived reusable Headscale pre-authentication key distributed via SOPS; revoke and remove it after enrollment.
- Trust the new overlay subnet in firewalld and allow Tailscale UDP 41641 for improved P2P connectivity.
- Keep ZeroTier and existing 172.22.1.x names/addresses active during migration.

## Verification

- Build every physical NixOS host configuration.
- Check Headscale HTTPS health and embedded DERP connectivity.
- Verify tailscale status/netcheck, tailscale ping, P2P or domestic relay paths, SSH, MagicDNS, and continued ZeroTier connectivity.
- Revoke and remove the bootstrap key after all hosts enroll.

## Deployment note

Remote hosts currently unreachable through ZeroTier may require running the updated flake locally; do not disrupt the existing access paths during rollout.
