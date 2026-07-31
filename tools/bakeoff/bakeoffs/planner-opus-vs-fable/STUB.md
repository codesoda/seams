# STUB — planner-opus-vs-fable (P2)

**Work order**: `tasks/2026-07-31-planner-and-reporter-bakeoffs.md` (Part 1).

**Question**: Was the fable-5 → opus-5 planner swap (DeepSWE-motivated,
2026-07-27) right for plan AUTHORING specifically? DeepSWE measured solo
implementation; planning quality was extrapolated.

**Design**: model bake-off — opus-5 high (incumbent) vs fable-5 xhigh
(deposed) vs opus-5 medium (budget arm). Identical briefings. Reuse the
writing-style task (author the CH-002 seam plan:
`../writing-style-vs-ste/tasks/task-1.md`) plus 2 new authoring tasks in
different domains. Rubric: `rubrics/planning-artifacts.md`. No answer key
(authoring has no ground truth) — mitigate rubric ceiling by adding a
"decision traps" section to tasks (known hard calls a good plan must pin;
judges check coverage). 5 samples/cell, 3 judges, composite with unitPrice
(opus-high ≈ $6.08, fable-xhigh ≈ $13.41, opus-medium ≈ $3.29 per DeepSWE).

**Needs**: 2 new authoring tasks with decision-trap lists; variant briefings;
config.json.

**Decision it informs**: planner/scoper model + thinking pins.
