---
# flakes-wd2p
title: Port pickup banner + session-touched recorder to home dotflakes
status: completed
type: feature
priority: normal
created_at: 2026-12-01T10:50:17Z
updated_at: 2026-12-01T11:00:05Z
---

## State
_as of 2026-12-01 18:59 CST_
state:       done — ported, tested, activated on yj@yolo
where:       Porting plan below; sources (session-touched.py, pickup-list.py, case-context.py) were not attached to the message.
next_action: none — kinora banner listing is a separate follow-up
established: 
  - ctx-guard.py and case/pickup/wrapup skills are already in step between home and work side (276bfcd, 11b8b64).
  - Home scripts dir is autowired .py: packs/home/common/programs/claude/scripts/ → ~/.claude/scripts/.
  - User-level hooks live in packs/home/common/programs/claude/files/settings.json (static file; programs.claude-code.settings would collide on the same path).
  - Repo-level .claude/settings.json already has SessionStart/PreCompact 'beans prime'; user and project hooks both run.
  - .gitignore has no .claude/state/ entry yet.
open:
  - Exact argv/flag names of the work-side scripts (assumed --banner, --waiting, --shelved, --all).
  - Whether work-side scripts share a helper module.

## Porting plan

### 1. Sources
Get session-touched.py, pickup-list.py, case-context.py from the office-personal keep session (they exist only there). Port by diff; keep logic identical unless the points below force a change.

### 2. Placement (global, per the message)
- packs/home/common/programs/claude/scripts/session-touched.py
- packs/home/common/programs/claude/scripts/pickup-list.py
- packs/home/common/programs/claude/scripts/case-context.py
Autowiring installs all three to ~/.claude/scripts/.
- Resolve the repo root from the hook payload cwd; act only where .beans.yml or .kinora/config.styx exists at or above it.

### 3. Hooks (user level, files/settings.json)
- SessionStart, matcher startup|clear, timeout 5: python3 "$HOME/.claude/scripts/pickup-list.py" --banner
- SessionEnd, timeout 5: python3 "$HOME/.claude/scripts/session-touched.py"
- Banner prints {"systemMessage": ...}; recorder prints nothing, exits 0 on any error.
- Add .claude/state/ to .gitignore (dotflakes now; other repos with hooks need the same line).

### 4. Recorder behavior (verify against source)
- Scan transcript_path assistant tool_use entries, skip isSidechain.
- A case is touched only on a concrete write: Edit/Write to beans/<id>--*.md, or a Bash command that is beans update|create, a checks command, or git commit naming the id. Never a mention of hook-injected State.
- Append one JSON line {session, reason, start, end, touched:{id: last ts}} to .claude/state/touched.jsonl.

### 5. Banner behavior (verify against source)
- Columns: not handed off / last handoffs / ready / waiting/shelved count; fixed-width id and status; /pickup once in the header; local time (PICKUP_TZ default Asia/Shanghai; convert git %aI with zoneinfo).
- A touched case drops off on: a handoff:|wrapup: <id> or "<id>: park" commit, a State _as of_ stamp later than the touch, closed status, or 7 days. Use 5 min slack on both comparisons.
- State stamp regex: _as of_?\s+(\d{4}-\d{2}-\d{2})(?:\s+(\d{2}:\d{2}))? ; free-form stamp shows as plain State.
- Order: overdue first; titles cut at a word boundary, dangling '(' dropped.

### 6. Kinora
A case is a plans kino: the touch rule is a write to that kino's file; closing signal is the handoff/wrapup commit; adapt the id regex. Only where .kinora/config.styx exists.

### 7. Test and ship
- Craft SessionEnd payloads (write / beans update / git commit / mention only) and check the log.
- Run the banner in this repo against real beans; check columns, times, drop-off rules.
- Backfill last week's transcripts once (reason: backfill) to surface real misses.
- Activate, then verify the banner in a fresh session (startup and clear).
- Update skills/pickup/SKILL.md to call the lister where installed instead of reading every State.

## Tasks
- [x] Request the three scripts from office-personal
- [x] Port scripts (global paths, repo-root + tracker detection, TZ, slack)
- [x] Wire SessionStart + SessionEnd hooks and .gitignore
- [x] Test recorder and banner; backfill one week
- [x] Update pickup skill to use the lister
- [x] Activate and verify in a fresh session

## Summary of Changes

Ported the work-side bundle verbatim where possible. pickup-list.py, session-touched.py and case-context.py are now global in packs/home/common/programs/claude/scripts/ (autowired to ~/.claude/scripts/); each resolves the repo root from the hook cwd (nearest .beans.yml or .kinora/config.styx) instead of from its own path. Hooks: SessionStart startup|clear runs pickup-list.py --banner, SessionEnd runs session-touched.py, and UserPromptSubmit also runs case-context.py (the script is a UserPromptSubmit hook on the work side). .claude/state/ added to .gitignore; pickup skill now calls the lister where installed.

Adaptations: bean id regex uses prefix/id_length from .beans.yml; the bean edit path regex accepts `/.beans/` as well as `/beans/`; checks.py is read from <repo>/.claude/scripts/checks.py; --banner stays silent outside tracker repos and on kinora-only repos.

Tested: synthetic transcript (Edit on a bean file, beans update, git commit, a mention-only) recorded exactly the three real ids; banner showed completed beans dropped and real ones listed; state stamps, TZ conversion and the non-tracker silence checked. Backfilled 14 transcripts from the last week (3 log lines, surfaced flakes-sra3 no State and flakes-5m3k free-form State). Activated on yj@yolo; live banner returns the expected JSON.

Known gap: the banner/listing is beans-only; kinora repos record touches but show no banner yet (follow-up bean). Work done only in another repo stays invisible, as noted.
