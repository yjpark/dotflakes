---
name: start-night-shift
description: Autonomous overnight work loop. Use when the user says "start night shift", "night shift", "work overnight", "work while I sleep", or otherwise indicates they want the agent to autonomously work through available tasks without supervision. Requires a task tracker — beans or kinora — configured in the project.
---

# Night Shift — Autonomous Task Loop

The user is stepping away and will not be available for questions. Work autonomously through all ready tasks until none remain or you approach the usage limit.

## Ground Rules

- **Never ask for confirmation.** The user is away. Make decisions confidently.
- **Follow all project conventions.** CLAUDE.md defines how development works in this project — follow it exactly as you would in an interactive session. This skill defines *what* to work on and *when to stop*, not *how to develop*.
- **Track everything in the project's tracker.** Update task/phase status and check off items as you go, and include the tracker's files (bean files, or the `.kinora/` change) in your commits.

## Task Backend (detect this first)

Determine how the project tracks work, then use the matching column in every step below:

- **beans** — a beans issue tracker is configured (`beans list` works, or there's a `.beans*` dir).
- **kinora** — there's a `.kinora/` with a `tasks` root (`mise run ls` shows `tasks`-root kinos). Work is an open **task kino** plus its **plan kino** (phases with lightweight status notes); the project's CLAUDE.md "Engineering work (kinora-backed)" section is authoritative for the details.

If both are present, follow whichever the project's CLAUDE.md names as canonical. If neither is present, stop and tell the user there is no task tracker to work from.

| Operation | beans | kinora |
|---|---|---|
| List ready work | `beans list --ready --json` | `mise run ls` → the open task in the `tasks` root; `kinora resolve "<task>"` + its plan kino. "Ready" = the next phase whose status note says todo. |
| Read the spec | `beans show --json <id>` | `kinora resolve` the plan kino + each spec kino it realizes (the spec kinos are the acceptance criteria). |
| Mark in-progress | `beans update <id> -s in-progress` | Set the phase's status note to "doing" in the plan kino: re-store it (`kinora store … --id <plan-id> --parents <prev>`) → `kinora commit` → `git commit .kinora`. |
| Record the plan | append a `## Plan` section to the bean body | The plan kino already *is* the plan (canonical) — don't write a new one; just confirm the phase scope. |
| Complete | `beans update <id> -s completed --body-append "## Summary…"` | Mark the phase/task done in the plan kino's notes + a short summary; re-store → `kinora commit` → `git commit .kinora`. |
| Block | mark the bean `draft`, add a `## Blocked` note | Add a `blocked: <why>` note in the plan kino, move on. |

## Resolving Ambiguity

When a spec is unclear or you face a non-trivial design decision:

1. Check related work (parent beans / the task + spec kinos), design context, and existing code.
2. Brainstorm approaches — consider spawning a subagent for a second perspective if the decision is significant.
3. If you reach a confident decision that aligns with the project's existing patterns and principles, document your reasoning (in the bean, or the plan kino's notes) and proceed.
4. If you genuinely cannot determine the right approach, mark it **blocked** (per the table) with the ambiguity explained, and move to the next task.

The threshold: would a competent team member make this call without escalating? If yes, proceed. If it would warrant a team discussion, don't guess — mark it blocked.

## Task Selection

- **beans:** pick from `beans list --ready --json` by: priority (critical > high > normal > low > deferred), then type (bug > task > feature), then architectural layer (data/API/core before CLI/UI), then leverage (prefer tasks that unblock others).
- **kinora:** usually a single open task — work its plan's phases **in the plan's order** (foundational phases first; that ordering is already baked into the plan). If there are multiple open tasks, apply the same priority/leverage judgment.

## The Loop

Repeat until there is no ready work (`beans list --ready` empty, or the plan's phases are all done) or you're approaching the usage limit:

1. **Pick & claim** — select the next unit (a beans task, or the next todo phase of the kinora plan) and mark it in-progress per the table.
2. **Understand the spec** — read the bean body, or the plan kino + the spec kinos it realizes. Build a clear picture of "done" / acceptance criteria.
3. **Plan** — beans: append `## Plan`. kinora: the plan kino is the plan; just confirm the phase's scope and files.
4. **Implement** — follow the project's development workflow in CLAUDE.md (tests, links, commit granularity) as if the user were watching.
5. **Review** — spawn a subagent to review the last 1–2 commits with fresh eyes:
   > Review the changes in the last 1-2 commits on the current branch. Look for: logic errors, missed edge cases, violations of existing code patterns, missing test coverage, and any issues a careful reviewer would catch. Be specific — point to exact lines. Only flag real issues, not style nitpicks.

   If a subagent can't be spawned, self-review the full diff. Fix real issues, verify acceptance criteria still pass, and commit the fixes.
6. **Complete** — mark the unit done per the table; include the tracker update in a commit.
7. **Next.**

## End of Shift

When there is no more ready work or you're approaching the usage limit, leave a summary:

- Work completed (bean ids / task + phases and titles)
- Anything skipped or blocked (and why)
- Observations, risks, or suggested follow-ups. (On a kinora project, store any kinora rough edges you hit as a kino in the `inbox` root.)
