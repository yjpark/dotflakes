---
name: ctx-auto
description: Turn ctx-guard keep or sparse mode off for this session and go back to the normal guard — warnings at 200k/350k, the AUTO WRAP-UP after 15 idle minutes, 30-min keep-warm below 200k. Use on "/ctx-auto", "back to normal context guard", "stop keeping the context", "resume the pings", when the big-context or sparse-use work is done. Counterpart of /ctx-keep and /ctx-sparse.
---

# ctx-auto — back to the normal ctx-guard

The prompt hook has usually switched keep/sparse mode off already when it saw `/ctx-auto`. Make sure, in one call:

```bash
python3 ~/.claude/scripts/ctx-guard.py set auto
```

(It reads `$CLAUDE_CODE_SESSION_ID`; if the script is missing on this machine, say so and stop.)

Reply with the one line the script printed. If the context is already over 200k and the big-context work is
finished, add one short line suggesting `/handoff`, then `/clear`. Nothing else.
