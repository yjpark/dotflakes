---
# flakes-zxny
title: Disable ctx-guard keep-warm pings and auto wrap-up
status: completed
type: task
priority: normal
created_at: 2026-12-02T17:51:37Z
updated_at: 2026-12-02T17:53:31Z
---

The ctx-guard Stop hook (asyncRewake) keeps the prompt cache warm with periodic pings and, at a large context after the user goes idle, orders an automatic `handoff`. Both are unwanted on this machine for now, while the handoff/pickup/wrapup skills stay installed and usable manually.

Disable by removing only the `Stop` hook entry from the Home Manager-managed `packs/home/common/programs/claude/files/settings.json`. Keep the `UserPromptSubmit` ctx-guard prompt (context warnings) and the statusline. `ctx-guard.py` itself stays for a later re-enable.

## Todo

- [x] Create this bean
- [x] Remove the `Stop` hook block from `files/settings.json`; keep `UserPromptSubmit` and the skills
- [x] Validate the JSON and activate home; confirm the deployed settings have no Stop hook
- [x] Commit

## Summary of Changes

- Removed only the `Stop` hook entry (ctx-guard `stop`, asyncRewake) from `packs/home/common/programs/claude/files/settings.json`. This turns off both keep-warm pings and the AUTO WRAP-UP, because both are emitted by `mode_stop`.
- Kept the `UserPromptSubmit` ctx-guard prompt (context warnings), the statusline, `ctx-guard.py`, and all skills (`case`, `handoff`, `pickup`, `wrapup`) so handoffs can still be run manually.
- Validated the JSON, activated home, and confirmed the deployed `~/.claude/settings.json` has no `Stop` hook while the skills and `~/.claude/scripts/ctx-guard.py` remain.

Notes:
- A session that started before this change (including this one) keeps the old hook until it restarts, so pings may still arrive here; a new session or `/hooks` reload picks up the new config.
- The `UserPromptSubmit` warning text still mentions keeping the cache warm / wrapping up automatically, and the statusline still has a keep-warm segment; neither can happen now. Follow-up: trim that wording (or disable the prompt hook too) if the stale references are unwanted.
