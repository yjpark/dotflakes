---
name: ctx-keep
description: Put this session in ctx-guard keep mode for work that needs a big context — no 200k/350k handoff warnings, no AUTO WRAP-UP after 15 idle minutes, no "prefer /clear" nag. While idle the cache is kept warm for 60 min with one quiet State checkpoint at 15 min, then it goes cold. Use on "/ctx-keep", "keep this context", "don't wrap this session up", "I need the big context". Undo with /ctx-auto; /clear ends it too (new session).
---

# ctx-keep — this session stays big on purpose

The prompt hook has usually switched keep mode on already when it saw `/ctx-keep`. Make sure, in one call:

```bash
python3 ~/.claude/scripts/ctx-guard.py set keep
```

(It reads `$CLAUDE_CODE_SESSION_ID`. If `~/.claude/scripts/ctx-guard.py` is missing on this machine, say so
and stop: the hook-side switch may still have worked, and the statusline shows `🔒 ctx … · keep` when it did.)

Then reply with the one line the script printed, and continue with whatever else the user asked in the same
prompt. Do not run `handoff`, do not suggest `/clear`.

While keep mode is on, a `[ctx-guard] CHECKPOINT (keep mode)` message means: rewrite the `## State` of each
case this session changed whose State is older than the change (`case` skill), commit and push only those
files, no stage note, then reply `.`. A `[ctx-guard] keep-warm ping` is answered with `.` only.
