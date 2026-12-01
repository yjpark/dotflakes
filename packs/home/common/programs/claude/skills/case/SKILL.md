---
name: case
description: Keep a case's `## State` block (its resume block, in a bean or, in a kinora repo, a task/plan kino) current so any fresh session can pick the case up cold, and so one session can mix several cases without losing anything. Use when the user says "switch to <id>" (e.g. yj-xxxx, flakes-xxxx), "move on to …", "wrap up", "park <id>", "flush state", "hand this over", or "/case"; when work on a bean stops (parked, handed off, waiting on a check); when the injected case context says a bean has no State block; or before ending a session that changed any bean or case kino. Where a hook injects State for a bean named in the prompt, starting a case needs no skill. This skill is for everything else, and for switching between cases.
---

# case: the bean is the memory, the session can be thrown away

Works in any repo with a `.beans.yml` (bean ids use that repo's prefix: `yj-`, `flakes-`, …) or a
`.kinora/config.styx` (e.g. ~/keep): see **Trackers** below. Everywhere else in these skills,
"bean" means "the case's record" in whichever tracker the repo has.
If a `work.md` sits next to this file, read it before acting: it adds the rules of the machine you are
on (its trackers, checks, privacy and logs) and wins where the two differ.

The one rule: **nothing a future session needs may live only in this transcript.**

## The State block

The first section of the bean body. At most 20 lines, **rewritten in place**, never appended.
The as-of time comes from `TZ=Asia/Shanghai date '+%Y-%m-%d %H:%M'`.

```
## State
_as of <YYYY-MM-DD HH:MM CST> · <session name or "from log">_
state:       active | parked — <check id(s), due> or <waiting on whom> | blocked — <on what>
where:       <1–3 lines: current position, verdict first>
next_action: <single next action · who: agent | YJ | <team>>
established: <facts NOT to re-derive, one line each → where the evidence is>
  - …
open:        <gaps that still matter>
  - …
read-next:   <only if needed: handover doc § / log heading / permalink>
```

If the repo keeps deferred checks (a log of dated follow-ups tied to a case), list the case's open
checks before writing. Another session may have
added one since you last looked, and `state:` must name all of them.

## Trackers: beans or kinora

Detect first: `.beans.yml` → beans; `.kinora/config.styx` (and `kinora` on PATH) → kinora. If both, the
repo's CLAUDE.md names the canonical one. Then use the matching column (model: `start-night-shift`).

| | beans | kinora |
|---|---|---|
| The case | a bean | a kino in the **case root**: `tasks` if the config declares it (the *task* kino, not its plan), else `plans` (~/keep). Name it by its `name`, or by full 64-hex id: 8-hex prefixes do not resolve (grep the listing for `id <prefix>`) |
| Listing | `beans list` | `L=$(echo .kinora/store/*/$(cat .kinora/roots/<root>).styxl)`: one line per kino with `id`, `version`, `metadata {name …}`. Reads *committed* state |
| Read State | `python3 ~/.claude/scripts/case-context.py --bean <id>` where installed, else the bean file's `## State` | `kinora resolve "<name>"`; State is the first `## State`, right under the `# ` title |
| Rewrite State | edit the bean file in place | `kinora resolve "<name>" > <scratch>`, Edit there, then `kinora store markdown <scratch> --id <id> --parents <version> --name "<name>" --provenance "case: <what changed>"`, repeating every `-m` key from the listing (metadata is per version, not inherited) |
| Record it | `git commit <bean file>` | on `main`: `kinora commit`, then `git add .kinora && git commit`. On a branch: no `kinora commit`; git-commit the staged files only, and take the next `--parents` from the `hash=` the last store printed (the listing is stale until main commits) |
| Stage notes | `## Stages` in the bean | `## Stages` in the kino, stored in the same version as the State |
| Changed cases | `git status --short .beans/` | `git status --short .kinora/` plus the cases named in the session |
| New case | `beans create … --body-file` | `kinora store markdown <file> --root <case root> --name "Task: <topic>" --provenance "case: opened"` |
| Close it | `beans update <id> -s completed` | re-store with `-m status::resolved=true` (a task *and* its plan, where the repo pairs them) |

In ~/keep, store **quietly** (skill `keep-kinora`: content via the Write tool, the store + commit as one
background command); its hook refuses anything else.

## Verbs

**attach by lookup**: the hook only sees ids the user typed. When you find the case yourself (a search,
"continue it", an id in a link), read its State per the Trackers table, from inside the repo. Start from
that, not the whole record.

**switch <bean>**: before touching the next case, flush the one you are leaving if its state changed
(rewrite State, commit `beans: <id> — state`). Then name the next bean. The hook injects its State;
if it did not (already injected this session), read the State section of the bean file. A quick lookup
on another bean without changing its state is not a switch.

**wrap up**: flush every bean whose state changed in this session (`git status` on the beans dir shows
the candidates), then commit and push. Tell YJ in one line per bean: its `state` and `next_action`.

**park <bean>**: work stops on something that needs time. If the wait is time-bound and the repo keeps
checks, add one with `--bean` (its `--how` names the exact query and evidence window). Set `state: parked — <check id>`,
keep the bean in-progress. If nothing time-bound restarts it, move it to `todo` and let `next_action`
say what would.

**no State yet** (the hook says so): write one from the bean's log before working, in one read of the
bean. Do not open handover docs for this unless the log is empty.

## Friction log

When the protocol fails or costs more than it should, and `work.md` names a friction log, add one line
there: `- YYYY-MM-DD · <case> · <kind> · <what, and what would have prevented it>`. Kinds: `cold-miss` ·
`rederive` · `transcript-only` · `resume-cost` · `mixed` · `stale-block` · `ok`. Log `ok` too: a cold
start that just worked is data.

## Don'ts

- Don't append a second State or a dated "update" under it. Rewrite it; history belongs in the log.
- Don't put evidence in State. Point at the log section that holds it.
- Don't write commitments to other people into commit messages (case ids only).
