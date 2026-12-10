---
# flakes-bvqa
title: 'fix: claude-kimi/claude-deepseek auth on hosts'
status: completed
type: bug
priority: normal
created_at: 2026-12-10T07:25:55Z
updated_at: 2026-12-10T07:25:57Z
---

Wrappers sent the onecli-managed placeholder direct on hosts — OneCLI proxy auth and CA were container-only.

## Summary of Changes

Root cause: OneCLI credential injection only existed in the container path. push scripts now write /etc/onecli-proxy-auth + /var/lib/onecli/ca.crt on the host too; wrappers source/set NODE_EXTRA_CA_CERTS per-process when unset. Syntax-checked and eval-verified. To activate on edger: run onecli-push-proxy-auth + onecli-push-ca once, re-activate home (or switch), then cm/ck.
