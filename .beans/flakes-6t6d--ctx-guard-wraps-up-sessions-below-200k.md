---
# flakes-6t6d
title: ctx-guard wraps up sessions below 200k
status: completed
type: bug
priority: normal
created_at: 2026-12-01T09:58:10Z
updated_at: 2026-12-01T09:58:16Z
---

## State
_as of 2026-12-01 · from office-personal message_
state:       fixed — verified with small knobs, pushed
where:       Reproduced with small knobs: a 60k tracked session emitted AUTO WRAP-UP. Root cause is mode_stop's bare 'if idle >= IDLE:'.
next_action: gate wrap-up on big, verify, push, activate

## Tasks
- [x] Reproduce the bug
- [x] Gate the wrap-up on tracked+WARN
- [x] Verify all three cases
- [x] Commit, push, activate
- [x] Reply to office-personal session

## Summary of Changes

One-line gate in mode_stop: `if big and idle >= IDLE:` (big = ctx >= WARN and a tracker exists). Verified with PING_SEC=1/IDLE_SEC=2: 60k tracked now pings instead of wrapping; 210k tracked still wraps; 210k untracked stops quietly. Claimed fix 02ff7a7/f730cc0 was not in this repo, ~/.flakes, or their reflogs/dangling commits, and not on GitHub.
