---
# flakes-hs7x
title: Deploy Headscale and domestic DERP for all NixOS hosts
status: in-progress
type: feature
priority: normal
created_at: 2026-12-09T14:51:20Z
updated_at: 2026-12-10T07:29:26Z
---

## Approved design

- Run native NixOS Headscale on hub.yjpark.org behind the existing Caddy, using https://headscale.yjpark.org:443 and the existing public TCP 443 access.
- Use a DNS-only Cloudflare A record: headscale.yjpark.org -> 47.104.160.83. Cloudflare MCP is not exposed in the current agent session, so DNS must be added separately or MCP access enabled.
- Enable the embedded DERP with client verification and STUN on UDP 3478. Open UDP 3478 in the Alibaba Cloud security group and NixOS firewall. Disable official Tailscale DERP maps after verifying the embedded relay.
- Allocate Tailscale IPv4 addresses from 100.127.0.0/16 to avoid Alibaba DNS at 100.100.x.x. Keep the standard Tailscale IPv6 prefix.
- Enable MagicDNS with base domain yjpark.headscale and do not override clients normal DNS servers. The earlier yjpark.ts suffix is replaced, not retained.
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

## Progress (2026-12-09)

- DNS-only headscale.yjpark.org A record and Alibaba UDP 3478 access confirmed.
- Hub Headscale/Caddy health and DERP upgrade endpoint verified; STUN listens on UDP 3478.
- All six physical host configurations build successfully with the shared Tailscale client module.
- hub enrolled as 100.127.0.1 and edger as 100.127.0.2. MagicDNS and SSH work; domestic DERP latency is about 11-13 ms and a direct P2P path was also established successfully.
- ZeroTier remains enabled with its existing addresses and trusted firewall source. Its moon remains reachable.
- a13, g1, and p2 are unreachable through existing LAN/ZeroTier/SSH paths; pc is offline. Their built configurations still need activation from an updated local checkout.

## DNS update (2026-12-10)

- Replaced the yjpark.ts MagicDNS suffix with yjpark.headscale as approved; static and public per-host DNS records are unnecessary.
- Deployed the hub configuration successfully. Headscale health remains passing.
- edger resolves edger.yjpark.headscale to 100.127.0.2 and hub.yjpark.headscale to 100.127.0.1.
- SSH to root@hub.yjpark.headscale succeeds. Headscale and ZeroTier remain active, and hub has a direct Tailscale path to edger.

## a13 enrollment (2026-12-10)

- The initially running a13 generation had no Tailscale units or CLI even though the current checkout evaluated with Tailscale enabled. Rerunning mise run _switch-host through the reverse SSH tunnel activated the correct configuration; no repository configuration fix was needed.
- a13 enrolled as 100.127.0.3. MagicDNS and SSH over a13.yjpark.headscale work.
- a13 netcheck reports UDP and domestic DERP connectivity at about 10 ms. Direct P2P to edger works; hub pings currently use the domestic DERP relay.
- ZeroTier remains active on a13.

## Remaining

1. Activate the updated configuration on g1, p2, and pc when accessible (mise run _switch-host from the updated flakes checkout).
2. Verify each node with tailscale status, tailscale netcheck, tailscale ping hub, and tailscale ping edger.
3. After all nodes enroll, expire bootstrap preauth key ID 2, remove its SOPS secret and authKeyFile wiring, rebuild, and close this bean.
