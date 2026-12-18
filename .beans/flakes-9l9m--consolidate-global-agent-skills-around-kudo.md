---
# flakes-9l9m
title: Consolidate global agent skills around kudo
status: completed
type: task
priority: normal
created_at: 2026-12-18T05:45:17Z
updated_at: 2026-12-18T06:22:28Z
---

## State
_as of 2026-12-18 14:21 CST_
state:       wrapped — implemented, activated on yolo, and audited across harnesses
what:        Consolidate global agent skills around kudo and incubate optional skills in irori.
where:       Kudo cc20bb8 is locked in flakes; irori c34fe73 holds the four unregistered skills.
decided:     Kudo owns the generic case workflow and its kinora + transitional beans backends; GitHub Issues can use the same contract later.
open:        Unrelated kudo-waker storage error; pre-existing rustfmt and flakes docs-check failures.
next_action: none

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

- [x] Add the four unregistered skills to irori's `skills/` library.
- [x] Prune global general skills, brainstorming, and stale staging configuration.
- [x] Remove the session-summary bundle and unused statusline script.
- [x] Define and implement kudo's generic case/handoff/wrapup/pickup interface.
- [x] Port kinora and beans behavior behind that interface, including relevant hooks.
- [x] Build and activate affected profiles; audit the skill set exposed by each remaining harness.
- [x] Verify normal statusline context indicators and DeepSeek auto-compaction still work.

## Summary of Changes

- Added brainstorming, internalize, tinker-plan, and wander-chat to irori's unregistered `skills/` library (`c34fe73`, pushed).
- Moved case/handoff/wrapup/pickup into kudo with beans + kinora read backends, generic context/pickup hooks, documentation, and eight fixture tests. Fixed YAML frontmatter that hid wrapup and kudo-puppet-prompt from Kimi (`cc20bb8`, pushed).
- Removed global general skills, brainstorming, the session-summary recorder/fish brief, SessionEnd hook, and unused statusline script. Claude's remaining case hooks now source kudo's scripts; Codex staging prunes retired copies.
- Locked flakes to kudo `cc20bb8`, built `yj@yolo` and `yjpark@pc`, activated yolo, and verified 12 skills in the live Kimi catalog and Antigravity tree. Claude has only SessionStart/UserPromptSubmit case hooks; kudo remains the only global MCP.
- Verified eight kudo helper tests, full cargo workspace tests, Clippy, mdbook, packs-shareable, and 42 diag-grants tests. Real beans and kinora lookups pass.

Known pre-existing issues:
- Kudo rustfmt reports formatting drift in unrelated Rust files; this change has no Rust edits.
- `nix flake check` stops at `packages.x86_64-linux.docs` because pure evaluation forbids `/nix/store/docs`.
- After activation, kudo-node is active but kudo-waker restart-loops on `context store: version event id must differ from hash`; this is a separate context-store issue.
