---
# flakes-9l9m
title: Consolidate global agent skills around kudo
status: todo
type: task
created_at: 2026-12-18T05:45:17Z
updated_at: 2026-12-18T05:45:17Z
---

## State
_as of 2026-12-18 13:44 CST_
state:       parked — approved design, implementation pending
what:        Consolidate global agent skills around kudo and incubate optional skills in irori.
where:       Ownership, scope, and cleanup decisions approved; detailed adapter implementation remains to be designed with the code.
decided:     Kudo owns the generic case workflow and its kinora + transitional beans backends; four optional skills live unregistered in irori.
open:        Concrete backend command/discovery contract and the later explicit invocation mechanism for irori skills.
next_action: Implement the migration in small phases, starting with global cleanup and the irori skill library.

## Handover
_as of 2026-12-18 13:44 CST · design session_
stopped:     Current skills, hooks, summary machinery, and context leftovers inventoried; target ownership approved.
do next:     Create the irori skills library; prune global skills and summary machinery; implement kudo's generic case workflow and backends; activate and audit each harness.
established: Claude/Codex/Kimi currently share 8 kudo + 8 general skills, with brainstorming installed separately. Antigravity already has kudo only. ctx-guard and ctx-* skills were removed in d0ff763. statusline.py is unreferenced.
gotchas:     session-touched.py also auto-commits touched beans; preserve that behavior in the beans backend only if still wanted. Keep model auto-compaction and ordinary context statusline indicators.

## Approved design

### Global ownership: kudo

- Keep the existing kudo skills global.
- Move the generic `case`, `handoff`, `wrapup`, and `pickup` workflow into kudo, including the shared `State` / `Handover` / `Stages` contract.
- Kudo owns the tracker backend interface. Initial backends are kinora and beans.
- Beans support is transitional and may be deprecated after kinora matures.
- A future GitHub Issues backend should fit the same interface if kudo gains a collaborative development workflow.
- Keep backend operations small: detect the tracker, list ready cases, read a case, update State/Handover, append a stage, create, and close.
- Tracker-specific hooks and scripts belong behind the relevant backend.

### Irori skill library

Store these under an unregistered `skills/` folder in irori:

- `brainstorming-skill`
- `internalize`
- `tinker-plan`
- `wander-chat`

Do not link them into a harness skills directory by default. A later change can define explicit, on-demand invocation.

### Global removals

- Remove `start-night-shift` and the old globally installed general skills.
- Remove global brainstorming installation for Claude, Codex, and Kimi.
- Remove `session-touched.py`, `cc-brief.fish`, the Claude `SessionEnd` hook, and the associated `.claude/state/` ignore entry once unused.
- Remove the unreferenced Claude `scripts/statusline.py`.
- Replace global `case-context.py` / `pickup-list.py` hooks with backend-owned behavior; supersede flakes-fm07 with the shared backend design.
- The older `~/agents/skills/backlog-summary` and `beans-summary` skills are outside the current global wiring and need no migration.

### Runtime configuration retained

- Context percentage and token indicators in harness statuslines.
- DeepSeek auto-compaction settings in Claude and Codex profiles.
- Repo-local `beans prime` hooks until their ownership is revisited separately.

## Implementation checklist

- [ ] Add the four unregistered skills to irori's `skills/` library.
- [ ] Prune global general skills, brainstorming, and stale staging configuration.
- [ ] Remove the session-summary bundle and unused statusline script.
- [ ] Define and implement kudo's generic case/handoff/wrapup/pickup interface.
- [ ] Port kinora and beans behavior behind that interface, including relevant hooks.
- [ ] Build and activate affected profiles; audit the skill set exposed by each remaining harness.
- [ ] Verify normal statusline context indicators and DeepSeek auto-compaction still work.
