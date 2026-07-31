# STUB — ensemble-review (P3, READY — hard-review-fixtures built 2026-07-31)

**Question**: Does sol-high + luna-xhigh union review beat sol-high alone on
defect recall per dollar?

**Work order**: `tasks/2026-07-31-ensemble-review-run.md` (pipeline-variant
build + run design, predictions).

**Unblocked 2026-07-31**: `bakeoffs/hard-review-fixtures/` provides the set
(12-17 defects/fixture, 3 blockers, frontier-miss classes). Smoke showed sol
solo misses connection-omission defects (0/6) and low-salience near-misses
(0/3) — precisely the classes a second reviewer could add. Still needs the
pipeline-variant support noted below.

**Design (when unblocked)**: variant A = sol solo; variant B = sol + luna
with a cheap merge step (union findings, dedupe). Note: B is a *pipeline*
variant, not a model variant — needs a small workflow.js extension (variant
may specify two generator passes + merge) or a wrapper task. Score union
recall/precision vs key; composite must charge B both models' unitPrice.

**Decision it informs**: whether plan review becomes a two-model gate.
