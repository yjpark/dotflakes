---
# flakes-sra3
title: Use KIMI_API_KEY via OneCLI for claude-kimi
status: in-progress
type: task
priority: normal
created_at: 2026-11-30T15:54:59Z
updated_at: 2026-11-30T16:03:36Z
---

Replace the kimi-code OAuth apiKeyHelper in claude-kimi with a KIMI_API_KEY seeded into OneCLI, so the launcher no longer depends on the kimi CLI login.

## Design

Decisions (brainstorming):
- Secret name: `KIMI_API_KEY`.
- Routing: per-launcher `NO_PROXY` override. The container-wide `NO_PROXY` keeps
  `kimi.com`/`.kimi.com` direct so the kimi CLI's own OAuth login keeps working;
  `claude-kimi` strips those two entries for its process only, so its
  `api.kimi.com` traffic hits OneCLI and gets `KIMI_API_KEY` injected.
- OAuth path: remove `kimi-auth-token`; claude-kimi authenticates only through
  OneCLI.

## Changes

1. `mixins/nixos/services/secrets/onecli-secrets.txt` (SOPS binary): add
   `KIMI_API_KEY=<key>`. Requires a host age key; cannot be done from yolo.
2. `mixins/nixos/services/onecli/onecli-reseed.bash`: add a `SECRET_CONFIG`
   entry — hostPattern `api.kimi.com`, headerName `Authorization`,
   valueFormat `Bearer {value}`.
3. `packs/home/container/scripts/claude-kimi.bash`: set
   `ANTHROPIC_AUTH_TOKEN="onecli-managed"` (same pattern as
   `claude-deepseek`), drop the apiKeyHelper/settings and TTL env, and scrub
   `kimi.com`/`.kimi.com` from `NO_PROXY`/`no_proxy` for this process.
4. Delete `packs/home/container/scripts/kimi-auth-token.bash`.
5. `packs/nixos/container/onecli-proxy.nix`: update the stale kimi comment
   (no functional change).

## Rollout order

Add the key to SOPS and reseed OneCLI first, then deploy the yolo config and
run `claude-kimi`; otherwise the launcher reaches OneCLI with no credential for
`api.kimi.com` and is refused.

## Todos

- [ ] Add `KIMI_API_KEY` to the SOPS onecli secrets file (needs host age key)
- [ ] Add the `KIMI_API_KEY` injection config to `onecli-reseed.bash`
- [ ] Switch `claude-kimi` to the OneCLI-managed token with per-launcher NO_PROXY
- [ ] Delete `kimi-auth-token.bash` and refresh the NO_PROXY comment
- [x] Evaluate/build the affected Nix outputs
- [ ] Reseed OneCLI on the host and verify `claude-kimi`

## Implementation Notes

- `onecli-reseed.bash`: added the `KIMI_API_KEY` config
  (host `api.kimi.com`, `Authorization: Bearer {value}`); the secret-config
  heredoc validates as JSON.
- `claude-kimi.bash`: now sets `ANTHROPIC_AUTH_TOKEN="onecli-managed"`, sources
  `/etc/onecli-proxy-auth` when `HTTPS_PROXY` is unset, and strips
  `kimi.com`/`.kimi.com` from `NO_PROXY`/`no_proxy` for its own process
  (falling back to the Anthropic bypass list when neither is inherited).
- `kimi-auth-token.bash` deleted; no remaining references.
- `onecli-proxy.nix`: comment refreshed; the container-wide `NO_PROXY` and its
  behavior are unchanged.
- Verified: `bash -n` on both scripts, NO_PROXY scrub simulated (kimi entries
  removed, others preserved, empty case handled), `nix fmt` clean,
  `nix build .#nixosConfigurations.yolo.config.system.build.toplevel`
  succeeds, `nix eval .#nixosConfigurations.edger...toplevel.drvPath` evaluates,
  and the built yolo closure contains `claude-kimi` but no `kimi-auth-token`.

Remaining deployment step (on the host): reseed OneCLI, then activate the yolo
home config and run `claude-kimi`.
