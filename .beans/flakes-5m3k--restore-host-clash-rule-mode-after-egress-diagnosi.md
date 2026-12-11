---
# flakes-5m3k
title: Restore host clash rule mode after egress diagnosis
status: in-progress
type: bug
priority: normal
created_at: 2026-11-30T15:23:44Z
updated_at: 2026-12-11T16:19:36Z
---

While diagnosing failed GitHub egress from yolo, the host pc clash was switched to global mode and its OKCloud node cannot reach anything. All container egress is now down. A kudo ad-hoc job on pc::pc to PATCH 127.0.0.1:21109/configs back to rule mode is pending approval.

## State

- GitHub egress works again (verified `git fetch` and remote `yjpark/main` = `8571d3e`).
- The host pc clash controller still answers 502 through its own proxy, which means it is still in global mode (rule mode routes 10.100.0.1:21109 DIRECT and answers 200).
- Pending kudo job on `pc::pc`: `1796052058335-1458544-29`, argv `["curl","-sS","-X","PATCH","http://127.0.0.1:21109/configs","-H","Content-Type: application/json","-d","{\"mode\":\"rule\"}"]`.

## Recovery options

- Approve the pending job in the kudo console (allow once).
- Or set Mode back to Rule at `https://clash.pc.yjpark.org/ui/`.
- Or from a pc host shell: `curl -X PATCH http://127.0.0.1:21109/configs -H "Content-Type: application/json" -d '{"mode":"rule"}'`.

## Related finding (2026-12-12)
During the Tailscale 1.106.4 rollout, OKCloud delay tests on edger returned 'all proxies timeout' and a13's OKCloud selector pointed to an expired-subscription placeholder ('官网:okyun01.com 如果没有节点请更新软件'). Shadowsocks is healthy on both hosts and is the MATCH target. OKCloud subscription/provider needs renewal or removal from clash config.
