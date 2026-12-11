---
# flakes-w38a
title: 'fish: set-proxy still exempts cache.nixos.org in no_proxy, bypassing clash'
status: completed
type: bug
priority: normal
created_at: 2026-12-11T16:19:19Z
updated_at: 2026-12-11T16:19:36Z
---

packs/home/common/programs/fish/functions/set-proxy.fish hardcoded no_proxy with mirrors.tuna.tsinghua.edu.cn,cache.nixos.org from the retired tuna-mirror setup. Running set-proxy + sync-proxy_nix-daemon pushed that bypass into /run/systemd/system/nix-daemon.service.d/override.conf on edger and a13, forcing cache.nixos.org downloads direct from CN (~20 KB/s) instead of through Shadowsocks (~330 KB/s). Fixed by matching no_proxy to mixins/nixos/cn/proxy-env.nix. Also observed OKCloud provider timing out / subscription placeholder on edger and a13 (Shadowsocks healthy).

## Summary of Changes
Removed the stale mirrors.tuna.tsinghua.edu.cn,cache.nixos.org exemption from no_proxy in packs/home/common/programs/fish/functions/set-proxy.fish (commit 5c669b2), matching mixins/nixos/cn/proxy-env.nix. Also cleaned the live /run nix-daemon override.conf on edger and a13.
