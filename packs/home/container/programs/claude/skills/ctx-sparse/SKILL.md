---
name: ctx-sparse
description: Put this session in ctx-guard sparse mode for sessions used in short bursts with long idle gaps — no keep-warm pings at all (they'd be pure noise), no 200k/350k handoff warnings, no AUTO WRAP-UP. The cache goes cold between uses; the statusline shows a quiet "💤 ctx … · sparse" segment. Use on "/ctx-sparse", "this session is sparsely used", "stop the keep-warm pings", "let this session go cold". Undo with /ctx-auto; /clear ends it too (new session).
---

# ctx-sparse — this session is used in bursts; silence between them

The prompt hook has usually switched sparse mode on already when it saw `/ctx-sparse`. Make sure, in one call:

```bash
python3 ~/.claude/scripts/ctx-guard.py set sparse
```

(It reads `$CLAUDE_CODE_SESSION_ID`. If `~/.claude/scripts/ctx-guard.py` is missing on this machine, say so
and stop: the hook-side switch may still have worked, and the statusline shows `💤 ctx … · sparse` when it did.)

Then reply with the one line the script printed, and continue with whatever else the user asked in the same
prompt. Do not run `handoff`, do not suggest `/clear`.

While sparse mode is on, no `[ctx-guard]` wake of any kind arrives: no pings, no checkpoint, no wrap-up. If
one does, answer `.` only.