---
# flakes-5eca
title: Add handoff + case skills and ctx-guard hook to dotflakes
status: in-progress
type: task
priority: normal
created_at: 2026-12-01T08:12:05Z
updated_at: 2026-12-01T08:15:11Z
---

## State
_as of 2026-12-01 · from office-personal message_
state:       active — implementing
where:       Message received on kudo hub from hub::office-personal; no personal/claude/ in repo yet, so no duplicate source.
next_action: add files, wire hooks, eval/build

## Tasks
- [x] Add skills/handoff/SKILL.md
- [x] Add skills/case/SKILL.md
- [x] Add scripts/ctx-guard.py
- [x] Register UserPromptSubmit + Stop hooks in settings.json
- [x] Evaluate/build to verify
- [ ] Reply to office-personal session

## Notes
- Statusline: personal container uses a claude-statusline wrapper; this repo uses ccline, which already has a context_window segment. Decide whether to wrap.

## Notes

- Statusline: this repo uses ccline, not the personal container's claude-statusline wrapper. Added files/statusline.sh that runs ccline and appends ctx-guard's segment on the same line; falls back to plain ccline if the guard is missing.
- Hooks live in the static files/settings.json (the repo's existing pattern); programs.claude-code.settings would also write ~/.claude/settings.json and would collide with it.
