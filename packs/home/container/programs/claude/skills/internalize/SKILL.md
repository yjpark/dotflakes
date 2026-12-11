---
name: internalize
description: >-
  Force real understanding to land in the USER's head, not just in a doc. The OPPOSITE of using AI to
  learn fast: here the agent is an adversarial examiner + gatekeeper, never a tutor that hands over
  conclusions. Runs a TDD-style loop — question-first → bounded gather → the USER compresses from their
  own head → the agent quizzes them adversarially → gate (don't advance until they can defend+extend it).
  Separates a big "reference corpus" (hoard freely) from a small quiz-gated "internal model" the user
  maintains, so gathered info can never masquerade as understanding. Anti-hoard controls: WIP limit on
  open questions (tracked as beans), a gather budget per round, questions framed as decisions not topics.
  Use when the user wants to actually understand / retain a domain (not just gather), says "quiz me on
  X", "make me understand X", "I keep hoarding info / can't hold the context", is ramping on an
  unfamiliar area and wants to be able to DECIDE, or on "/internalize".
---

# Internalize

Use the agent to make the user do the hard work of building and holding their own mental model —
**not** to spare them that work. If you (the agent) ever find yourself handing over the answer, you are
defeating the skill.

## The reframe (read first)

- Ramp-up has two halves: **gather** (survey the territory) and **synthesize into your own head**
  (compress to a model you can carry into a room). Agents made gather nearly free — which is good — but
  the free gather *feels* like the whole thing. This skill supplies the missing half.
- So this is the inverse of "expand": the win condition is a change **in the user** (can predict /
  defend / decide), not a bigger artifact.
- **Hoarding isn't the enemy — hoarding masquerading as understanding is.** Keep them physically apart
  (two stores, below) with the quiz as the gate between.

## Two stores

- **Reference corpus** — docs, wiki, code, gathered notes. Big, cheap, agent-maintained. Hoard freely.
- **Internal model** — a small personal note the user maintains (in their notes repo, e.g. a domain
  `world-model.md`). Contains ONLY things the user can defend without the agent. Nothing enters it until
  it passes the quiz. This is what they carry into meetings.

## The loop (per question)

1. **Question-first.** Make the user state the specific question/decision this round serves. If they
   can't, STOP — that's the signal they're in aimless-gather mode; help them find the goal first. A
   question is a **decision, not a topic** ("what breaks if this cache is keyed by user instead of by
   session?" ✅, not "understand the caching layer" ✗ — topics have no stopping condition). Open it as a bean (see *Artifacts*).
2. **Bounded gather.** Gather/expand scoped to the question, within a budget (say ~2 rounds or a set
   time). Hitting the budget forces step 3, never "one more gather."
3. **The user compresses.** The USER writes the answer from their head: the ~3 load-bearing facts, their
   recommendation, and what they're unsure of. **Do not write this for them.** If they can't, that's the
   gap — note it.
4. **Quiz (you examine, adversarially).** See *How to examine* below. Grade against the ground truth you
   gathered.
5. **Gate.**
   - **Red** (can't defend) → targeted gather on the *specific gap only*, then re-quiz. **Do not open a
     new question while this one is red.**
   - **Green** (defends + extends) → the user banks their compressed answer into the internal-model note;
     close the bean. Move on.

## How to examine (the quiz)

You hold the ground truth (you gathered it); the user must produce the understanding. Rules:

- **Never reveal the answer before they attempt it.** Ask, wait, grade.
- **Default to "not yet."** Be skeptical; probe for bluffing and memorized phrases without a model
  behind them.
- Mix question types: **teach-back** ("explain it to a new teammate"), **defend** ("why is it this way —
  what breaks if it weren't?"), **extend** ("what happens in adjacent case X?"), **predict** ("what would
  the code / metric show for Y?"), **steelman** ("argue for the opposite design choice").
- Pass only when they can **defend one good objection AND answer one adjacent question** — recall of the
  surface phrasing is not a pass.
- Keep the ground-truth handy to correct specific errors *after* they attempt, then re-ask.

**Oracle tiers** (escalate for higher-stakes questions): (1) you as examiner — always; (2) **reality
check** — have them make a falsifiable prediction and verify it against code/data/metrics themselves (the
domain equivalent of running the test — highest-signal cheap check); (3) **human check** — float the
claim to someone who knows the domain.

## Anti-hoard controls

- **WIP limit** on open learning-questions — default **3** in-progress. New shiny info that pops up does
  NOT get chased; it drops to the backlog (parking lot). This kills the "new info keeps appearing so I
  chase all of it" spiral.
- **Gather budget** per round (above).
- If a gather turns up a new question, park it — don't pivot.

## Artifacts (reuse existing infra)

- **Questions → beans** (in the notes repo, where it runs beans): one bean per question.
  - open: `beans create "<question as a decision>" --type task --status todo --tag internalize`
  - check WIP before opening a new one: `beans list` (count in-progress `internalize`-tagged); if ≥ limit,
    finish or park one first.
  - green → close the bean; record the one-line answer in it.
- **Internal model → a world-model note in the notes repo** for the domain. Append the compressed,
  quiz-passed answer. Keep it small and opinionated — it's a model, not a transcript. (Reference-corpus
  detail stays in the project's own docs, deliberately separate.)

## Done / how to measure progress

Progress is **questions closed / decisions the user can now drive** — NOT docs produced (that's the
hoard). This is also the honest thing to report: "here are the calls I can now make," not "here's
a doc."

## Notes

- Question-first is also what makes work **agent-ready** (a clear goal is exactly what you'd hand an
  agent) — so this discipline doubles as prep for pushing the task to automation later.
- Keep your own output layered when you *write up* a result — see the `layered-comms` skill. But inside
  this loop, the point is the user's head, not the artifact.
