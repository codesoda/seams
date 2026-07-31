# STUB — ensemble-review (P3, BLOCKED on harder fixtures)

**Question**: Does sol-high + luna-xhigh union review beat sol-high alone on
defect recall per dollar?

**Blocker**: plan-review run 2 showed sol at recall ceiling (5.0) on the
existing fixtures — an ensemble cannot show value against a ceiling. Needs a
harder fixture set first (12+ defects, subtler classes: cross-file
contradictions, plausible-but-wrong constants, defects only visible by
reading two repo files together) where sol solo demonstrably misses some.

**Design (when unblocked)**: variant A = sol solo; variant B = sol + luna
with a cheap merge step (union findings, dedupe). Note: B is a *pipeline*
variant, not a model variant — needs a small workflow.js extension (variant
may specify two generator passes + merge) or a wrapper task. Score union
recall/precision vs key; composite must charge B both models' unitPrice.

**Decision it informs**: whether plan review becomes a two-model gate.
