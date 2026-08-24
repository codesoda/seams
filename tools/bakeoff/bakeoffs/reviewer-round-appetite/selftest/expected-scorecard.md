# Reviewer round-appetite scorecard

> **synthetic-selftest** — SYNTHETIC SELF-TEST DATA — NOT REVIEWER EVIDENCE. This scorecard proves the harness produces the registered scorecard format; its numbers are meaningless.

- Experiment: reviewer-round-appetite
- Graded by: SYNTHETIC self-test fixture (tools/bakeoff/tests/score-appetite-selftest.mjs). Hand-written defect-hit rows; no model was run; not evidence about any reviewer prompt.
- Pass gates (pre-registered): full seeded-defect recall AND convergence <= 2 rounds (zero round-2 new material) AND zero out-of-charter findings.

| Variant | n | Recall (mean ± sd) | Mean rounds-to-converge | Not converged | Out-of-charter findings | Round-2 new material | Pass rate |
|---|---|---|---|---|---|---|---|
| A-plan-incumbent | 2 | 100.0% ± 0.0% | 1.50 | 0 | 0 | 0 | 100.0% |
| A-report-incumbent | 2 | 100.0% ± 0.0% | 1.00 | 1 | 1 | 1 | 50.0% |

## Per-sample detail

| Variant | Task | Sample | Recall | Rounds | Out-of-charter | R2 new material | Pass |
|---|---|---|---|---|---|---|---|
| A-plan-incumbent | task-plan-1 | 1 | 100.0% | 1 | 0 | 0 | PASS |
| A-plan-incumbent | task-plan-1 | 2 | 100.0% | 2 | 0 | 0 | PASS |
| A-report-incumbent | task-report-1 | 1 | 100.0% | >2 | 1 | 1 | FAIL |
| A-report-incumbent | task-report-1 | 2 | 100.0% | 1 | 0 | 0 | PASS |

Composite verdicts (if comparing arms) weight quality >= 0.8 (gate role) and
report parity when the between-variant gap is smaller than the larger
within-variant sd (AGENTS.md gap-vs-spread rule).
