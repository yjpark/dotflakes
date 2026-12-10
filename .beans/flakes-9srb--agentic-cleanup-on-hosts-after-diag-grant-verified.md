---
# flakes-9srb
title: Agentic cleanup on hosts after diag-grant verified
status: completed
type: task
priority: normal
created_at: 2026-12-10T08:53:27Z
updated_at: 2026-12-10T14:18:04Z
blocked_by:
    - flakes-e1e7
---

Move packs/home/common/ai/ to container-only; revert host half of onecli wiring (8db1ed0/3ea810c: /etc/onecli-proxy-auth, CA push to hosts, ck/cm host abbrs). Blocked until flakes-e1e7 has a verified live diagnosis round-trip, to avoid an agent capability gap on hosts.

## Summary of Changes

- Moved packs/home/common/ai/ -> packs/home/container/ai/
- Also moved packs/home/common/programs/claude/ and packs/home/common/packages/zeroclaw.nix into the container pack (they also installed agentic CLIs on hosts: claude-code and zeroclaw/zerocode)
- Moved claude-kimi / claude-deepseek launchers back to packs/home/container/scripts/ and removed their host-only proxy/CA/NO_PROXY fallbacks
- Reverted host half of onecli wiring: onecli-push-ca and onecli-push-proxy-auth no longer write /var/lib/onecli/ca.crt or /etc/onecli-proxy-auth on the host
- Removed packs/home/host/common/abbrs.nix (every abbr invoked an AI CLI)
- Eval-verified: yjpark@edger, yjpark@pc, yjpark no longer contain claude/codex/opencode/kimi/antigravity-cli/agy/zeroclaw/nodejs/bun (GUI claude-desktop / google-antigravity IDE remain on desktop hosts); yj@yolo retains all agentic CLIs; edger NixOS config evaluates.

Follow-up on edger: activate home config, switch NixOS, and remove leftover /etc/onecli-proxy-auth and /var/lib/onecli/ca.crt written by the old push scripts.
