---
# flakes-r2mx
title: Route kudo context mirror through host proxy
status: completed
type: bug
created_at: 2026-11-28T14:30:00Z
updated_at: 2026-11-28T17:34:42Z
---

Direct TLS connections to the R2 endpoint fail from yolo, while the host mihomo proxy at `10.100.0.1:21102` reaches R2 successfully. Deploy kudo's mirror-specific `KINORA_MIRROR_PROXY` support without setting general proxy variables or changing OneCLI policy. Done when edger and pc Home Manager configurations build and activate, the waker and workers synchronize with R2 without TLS errors, a cross-machine context write becomes visible, and ordinary OneCLI behavior remains unchanged.

The mirror-only client path is proven with kudo `faa82acd33be730209a392a0ddb4ed9f8cad529c`: pc created context `71b61e4ae1b1fcb1c057c052b344b2c92d214ebb2e48774d7c74e598f20d048e`, which edger's console read through R2, and OneCLI behavior remains unchanged. A dedicated OKCloud listener was tested but failed R2 TLS setup, so it was removed; the default host proxy on 21102 passed five consecutive real proxy requests and the real kudo A/B call. Edger's DisplayLink service is disabled as no longer needed. NixOS switches run successfully on the hosts, whose stores already contain the Caddy source that cannot currently be rebuilt in yolo.
