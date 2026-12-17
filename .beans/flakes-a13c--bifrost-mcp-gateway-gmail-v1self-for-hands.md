---
# flakes-a13c
title: Bifrost MCP gateway + Gmail v1self for hands
status: in-progress
type: task
created_at: 2026-12-17T15:56:00Z
updated_at: 2026-12-17T15:56:00Z
---

## State
_as of 2026-12-17 23:55 CST_
state:       parked — waiting on YJ's Google OAuth client ID/secret
what:        Bifrost MCP gateway in flakes + hands repo entry for Gmail v1self, shared across agy/Claude/Codex
where:       Bifrost seeded and VK bridge working on edger/yolo; only Google OAuth creds + consent remain; timer change built but not yet switched
decided:     hands uses stdio shim `bifrost-mcp` → local http://10.100.0.4:8080/mcp with VK from ~/.config/bifrost/vk.env; Bifrost manages Gmail OAuth upstream → no secrets in repo and host-agnostic (edger/pc use same local IP)
             Host OAuth callback is `https://bifrost.<host>.yjpark.org/api/oauth/callback` (host-derived in flakes); add both edger and pc URIs to one Google OAuth client
open:        Google OAuth Web client creation + consent; activate staged timer build on edger
next_action: YJ provides Google OAuth client ID/secret (or runs sops edit) then rebuild/switch edger and run bifrost-verify-mcp gmail

## Handover
_as of 2026-12-17 23:55 CST · 01a28439-60d3-7ee0-bbc9-ce289cc29cf2_
stopped:     Bifrost config/admin/VK/Gmail client seeded and verified on edger (v2.9.1); yolo switched and bifrost-mcp initialize/tools/list works. New timer change built to /nix/store/5dv58dp328wmgbc875pb062gmfixnp5m-nixos-system-edger-27.05.20261209.a349d4b but not yet switched.
do next:     1) `ssh edger 'sudo nixos-rebuild switch --store-path /nix/store/5dv58dp328wmgbc875pb062gmfixnp5m-nixos-system-edger-27.05.20261209.a349d4b'`; verify `bifrost-seed.timer` active and `bifrost-seed-yolo.timer` gone.
             2) Create Google OAuth Web client (AI-powered agent on, redirect URIs `https://bifrost.edger.yjpark.org/api/oauth/callback` + `https://bifrost.pc.yjpark.org/api/oauth/callback`, scopes gmail.readonly/compose/modify/settings.basic) and set `google_oauth_client_id`/`google_oauth_client_secret` in `mixins/nixos/services/secrets/bifrost.yaml` via sops.
             3) Rebuild edger offline as yjpark, `sudo nixos-rebuild switch --store-path <out>`, run `ssh edger bifrost-verify-mcp gmail`, open printed URL, approve; verify Bifrost gmail state healthy and `bifrost-mcp` tools/list has gmail tools.
established: Bifrost admin auth works; `/api/mcp/clients` shows gmail pending_verification with OAuth scopes/resource set; `/api/governance/virtual-keys` shows active `hands` VK with gmail mcp_config. `bifrost-verify-mcp` currently fails only on empty Google client_id.
gotchas:     Root `sudo nixos-rebuild switch --flake .#edger` stalls fetching a GitHub flake input (~20KB/s); build as yjpark with `nix build --offline --no-link --print-out-paths`, then switch with `--store-path`. Never write host_home from a missing `getent` (fixed with pkgs.getent + guard); stray `/.config` was cleaned. Bifrost config path is `/var/lib/bifrost/config.json` in container; restart unit `podman-bifrost`.
read-next:   /home/yj/agents/flakes/mixins/nixos/services/bifrost-seed.nix, packs/home/common/bifrost-mcp.nix, /home/yj/agents/hands/servers.json

## Stages
### 2026-12-17 23:55 CST · implement + verify
done:     Added Bifrost seed service/config, hands VK bridge, NO_PROXY, pc import, and hands MCP entry; switched edger/yolo; verified initialize/tools/list and Claude/Codex wiring.
decided:  Use a stdio shim with local Bifrost URL and Bifrost-managed Gmail OAuth; add a reconciliation timer for sops-only changes; keep all secrets in sops.
ruled out: Direct Gmail MCP URL with harness OAuth (harness-specific, doesn't share auth across agy/Claude/Codex); putting client secret in hands repo.
where:    flakes: mixins/nixos/services/bifrost-seed.nix, packs/home/common/bifrost-mcp.nix, mixins/nixos/services/secrets/bifrost.yaml; hands: servers.json + generated configs.
session:  01a28439-60d3-7ee0-bbc9-ce289cc29cf2

## Summary

Set up Bifrost (edger, v2.9.1) as the shared MCP auth gateway for Gmail v1self and exposed it to the hands workspace through a stdio shim (`bifrost-mcp`) configured in `servers.json` and generated into Claude Code, Codex, and Antigravity project configs. Bifrost admin auth, the `hands` virtual key, and the Gmail MCP client are seeded from sops secrets by a NixOS service; the host/yolo bridge is live. Google Cloud OAuth client creation and browser consent remain the only manual steps.
