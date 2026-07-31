# STUB — sol-thinking-level (DONE 2026-07-31 — see BAKEOFFS.md ledger)

> Run complete: thinking-high pin CONFIRMED for sol reviewer slots (xhigh
> buys nothing measurable at +35% price). This stub is historical.

**Question**: Is `thinking: high` right for sol reviewers, or does xhigh pay
for itself on tier-3 plan gates? (DeepSWE: sol xhigh 70.7%/$4.70 vs high
69.4%/$3.47 on implementation — review may differ.)

**Design**: same-model effort A/B — sol high vs sol xhigh, identical
briefings. Reuse plan-review fixtures + key verbatim. 5 samples/cell,
3 judges, composite (quality 0.7 / speed 0.1 / cost 0.2; unitPrice 3.47 vs
~4.70). Watch for: does xhigh reduce sol's known padding failure
(fixture-presentation artifacts filed as blockers) or amplify it?

**Needs**: two variant entries in a config.json only — fixtures, key, rubric,
briefings all exist. Cheap (~$15 est). Good candidate to batch with
severity-calibration-prompt.

**Decision it informs**: thinking pin on seam-plan-reviewer /
master-plan-reviewer.
