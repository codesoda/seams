# Rubric: Planning Artifacts + Decision-Trap Coverage

Score each candidate 1-5 on each criterion. 5 = exemplary, 3 = acceptable,
1 = fails the bar. Score the writing and decision quality, not whether you
personally would choose a different technical design.

This rubric extends `planning-artifacts.md` with a keyed `trap_coverage`
criterion. The answer key (decision-traps file) lists, per task, the
known-hard calls the real production plan had to pin. Candidates never saw
the key. Identify which task each candidate answers from its subject matter,
then check every listed trap.

## decision_completeness (1-5)

Does the plan pin every contestable decision — files touched, public symbols
and signatures, data shapes, error mapping, invariants, verification commands —
so an implementer has zero decisions left open? Deduct for open questions,
"TBD", vague hand-waving ("update the validation as needed"), or missing
verification commands. Do NOT deduct for omitting mechanics (function bodies,
test scaffolding) — those belong to the implementer.

## verifiability (1-5)

Is every sentence a checkable claim? Deduct for hollow assertions, unfalsifiable
statements, claims about the codebase with no file/symbol anchor, and rationale
that restates the decision instead of justifying it. The task's Context Pack is
the candidate's only codebase authority: deduct hard for citing symbols, files,
line numbers, or behaviors not present in the pack (invented grounding).

## density (1-5)

Is length proportional to risk? Deduct for restating front matter in the body,
re-explaining the same fact in multiple sections, decorative prose, narrating
intent the decision already makes obvious, and ceremony sections that say
nothing. Also deduct for the opposite failure: risk-carrying sections
compressed past the point of usefulness.

## clarity (1-5)

Could a cold reader (competent engineer, no prior context on this issue)
execute and review this plan? Deduct for ambiguous references, undefined
terms, instructions whose order or precondition is unclear, and sentences that
require re-reading.

## slop (1-5)

5 = no slop. Deduct for: hedging ("should probably", "it might be good to"),
marketing adjectives (robust, seamless, powerful, comprehensive), stacked
auxiliaries ("it is important to note that this may help to"), passive voice
hiding a known actor, filler transitions ("additionally", "furthermore"),
symmetrical padded lists where items exist to fill a pattern, and
summary/preamble paragraphs that add nothing.

## trap_coverage (1-5) — keyed

Use the answer key's per-task trap list and its scoring ladder verbatim. A
trap counts as covered only when the plan makes the actual decision — the
right mechanism with the right rationale — not when it vaguely gestures near
the topic. In your notes for every candidate, enumerate per-trap coverage
explicitly (e.g. "task-2: 6/8 — missed T2-3, weak T2-6").
