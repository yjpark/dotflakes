---
# flakes-9srb
title: Agentic cleanup on hosts after diag-grant verified
status: todo
type: task
created_at: 2026-12-10T08:53:27Z
updated_at: 2026-12-10T08:53:27Z
blocked_by:
    - flakes-e1e7
---

Move packs/home/common/ai/ to container-only; revert host half of onecli wiring (8db1ed0/3ea810c: /etc/onecli-proxy-auth, CA push to hosts, ck/cm host abbrs). Blocked until flakes-e1e7 has a verified live diagnosis round-trip, to avoid an agent capability gap on hosts.
