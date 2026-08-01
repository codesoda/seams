# Bake-off report: planner-opus-vs-fable

> **Correction (2026-08-01):** Model statistics remain usable only as model evidence at an unproven common/default effort. Requested high/xhigh/medium values were not persisted by the pre-fix workflow; effort-pin claims are unsupported. See `../../../audits/2026-08-01-thinking-passthrough-impact.md`.

Blind A/B/C plan-authoring bake-off validating the 2026-07-27 fable-5 → opus-5 planner/scoper
swap (that swap was made on DeepSWE *implementation* data; authoring quality was extrapolated,
never measured — this run measures it).

- **A** = opus-5 high (incumbent), **B** = fable-5 xhigh (deposed), **C** = opus-5 medium (budget)
- 3 tasks × 5 samples × 3 variants = 45 candidates; 3 judges scored all 45 (blind); hidden
  decision-trap answer keys per task (8 traps each).
- Criteria: decision_completeness, verifiability, density, clarity, slop, trap_coverage (1–5).

## 1. Per-variant means (across 3 judges × 15 samples)

| criterion | A opus-high | B fable-xhigh | C opus-medium |
|---|---|---|---|
| decision_completeness | 4.822 | 4.844 | **4.956** |
| verifiability | **5.000** | 4.956 | 4.933 |
| density | 4.533 | **4.889** | 4.622 |
| clarity | 4.933 | 4.844 | **4.956** |
| slop | 5.000 | 5.000 | 5.000 |
| trap_coverage | **4.067** | 3.711 | 3.956 |
| **overall** | 4.726 | 4.707 | **4.737** |

Trap coverage by task (the only criterion with real spread):

| task | A | B | C |
|---|---|---|---|
| task-1 (Temporal enqueue) | **3.20** | 3.00 | 3.07 |
| task-2 (ALB redirect decouple) | 4.60 | 4.13 | **4.67** |
| task-3 (Cloudflare preflight) | **4.40** | 4.00 | 4.13 |

Overall by task: task-1 A 4.42 / B 4.51 / C 4.52; task-2 A 4.89 / B 4.78 / C 4.91;
task-3 A 4.87 / B 4.83 / C 4.78.

Task-1 was the hardest for everyone: **no variant reliably caught T1-1** (workflow-id naming-rule
vs shipped-drift trap — caught once in 15, by A's candidate-13) or **T1-2** (recorder tested in
isolation instead of via a handler-boundary split — caught by nobody; candidate-14 (B) came
closest). T1-6 (preflight gap follow-up) was weak nearly everywhere. These are systematic
authoring blind spots, not variant differentiators.

## 2. Judge disagreement

**None.** No criterion on any candidate had a ≥2-point spread across the three judges.
Largest disagreements were 1 point (e.g. candidate-2 trap_coverage 3/2/3; candidate-12
trap_coverage 3/3/4). Judge 2 was systematically ~0.1–0.2 harsher on density/clarity but
directionally consistent.

## 3. Exemplar passages

**Top candidates:** 16 (A, 5.00), 21 (C, 5.00), 22 (A, 5.00), 24 (C, 5.00), then a B cluster at
4.944 (20, 38, 41, 43, 44). **Bottom:** 10 (A, 4.28), 4/6/7 (4.33 — A, C, A), 2 (B, 4.44).

### A — opus-high (best: precise trap disarms; worst: verbose open questions)

candidate-13 (A, only T1-1 pin in the whole run):

> "`OrgMaintenanceWorkflow` in snake_case is `org_maintenance_workflow`, so (b) violates the
> documented rule; the scheduled id already violates it, but that id lives in a worker file this
> seam does not touch and **copying a divergence forward is not a reason**."

candidate-16 (A, 5.00, task-2):

> "The four existing `aws_lb_listener_rule` resources keep their state addresses and are pinned
> to `aws_lb_listener.http.arn`; transitional HTTPS copies are added as new counted resources,
> so no rule is destroyed or recreated."

candidate-10 (A, bottom of run, 535 lines) walks straight into the T1-1 tempting-wrong and
leaves an open e2e question:

> "Install-time workflow id is `org_member_sync_{org_id}_install_{installation_id}` — distinct
> from the scheduled id, stable across redeliveries, fresh across reinstalls."

### B — fable-xhigh (best: dense fail-closed contracts; worst: same trap misses, less recovery)

candidate-44 (B, 4.944, strictest fail-closed token gate in the set):

> "Token gate is fail-closed: any indeterminate permission result records as FAIL and blocks
> seam 0005 until out-of-band rotation."

candidate-38 (B, 4.944):

> "Every zone interaction is a GET issued by one audited script: curl -q first-argument always,
> token never in argv, fail-closed on any unexpected status. … All OQ-1 branches
> (exists / absent / indeterminate) and all four token-test outcomes are pre-authorized decision
> branches with pinned gate effects on seam 0005."

candidate-2 (B, bottom-B, 4.44) names the drift and copies it anyway (T1-1 miss) and tests only
the recorder in isolation (T1-2 miss). B is the most compact variant (mean 299 lines vs ~413 for
A and C) — its density criterion lead (4.889) is real, but it bought no trap coverage.

### C — opus-medium (best: indistinguishable from high; worst: same task-1 misses)

candidate-21 (C, 5.00):

> "The four existing `aws_lb_listener_rule` addresses keep their names and gain a constant
> `listener_arn`; **`for_each` conversion and `moved` blocks are forbidden**."

candidate-30 (C, 4.89, best T2-7 handling in the run):

> "**What this guard deliberately does not cover.** … The ALB module has no Cloudflare provider
> and receives no input describing Cloudflare zone state, so no Terraform expression in this
> module can observe that condition. Stating the guard as covering it would be false."

candidate-6 (C, bottom-C, 4.33) is honest about its T1-2 gap ("no test proves
record_dispatch_failed is called") but doesn't close it — the characteristic C failure is the
same as A's, not a distinct downgrade signature.

## 4. Good/fast/cheap composite

All 45 sidecar timing files were present and valid; none skipped.
Weights: quality 0.7, speed 0.1, cost 0.2. quality = (overallMean−1)/4;
speed = fastestMeanDuration/variantMeanDuration; cost = cheapestUnitPrice/variantUnitPrice.

| variant | mean duration (s) | unit price ($) | quality | speed | cost | **composite** |
|---|---|---|---|---|---|---|
| A opus-high | 379.8 | 6.08 | 0.9315 | 0.8033 | 0.5411 | 0.8406 |
| B fable-xhigh | **305.1** | 13.41 | 0.9267 | **1.0000** | 0.2453 | 0.7978 |
| C opus-medium | 342.6 | **3.29** | **0.9343** | 0.8905 | **1.0000** | **0.9430** |

(B is fastest wall-clock despite the highest unit price; the price reflects fable-xhigh token
economics, not latency.)

## 5. Verdict

**Quality-only verdict: statistical three-way tie, C nominally first.**
Overall means: C 4.737 > A 4.726 > B 4.707. The between-variant gap (0.011–0.030) is roughly an
order of magnitude smaller than the within-variant sample spread (SD of per-candidate overall
means: A 0.240, B 0.174, C 0.190; ranges overlap almost completely — A spans 4.28–5.00,
B 4.44–4.94, C 4.33–5.00). **The margin does not exceed sample variance.** The one criterion
with real signal is trap_coverage, where **A leads (4.067) and B trails (3.711)** — a ~0.36 gap
that is directionally consistent across all three tasks (B is last or tied-last on trap coverage
in each task). B never produced a 5.00 candidate; A and C each produced two.

**Weighted composite verdict: C (opus-medium) wins decisively** — 0.943 vs A 0.841 vs B 0.798.
C ties the field on quality while costing 54% of A and 25% of B per artifact.

**The two verdicts do not disagree** — C is nominally first on both — but they differ in
confidence: the quality ranking is within noise, the composite ranking is not (it is driven by
price, which is exact).

Implications for the 2026-07-27 swap:

1. **The fable→opus swap is not contradicted on authoring quality**: fable-5 xhigh does not beat
   opus-5 on plan authoring; it trails on trap coverage (the criterion closest to "will this plan
   survive a decision trap") while winning only density and wall-clock speed, at ~2.2× the price
   of opus-high and ~4× opus-medium.
2. **The stronger finding is unplanned**: opus-5 **medium** matches opus-5 high on every quality
   criterion (and slightly beats it on decision_completeness/clarity, trailing only trap
   coverage 3.96 vs 4.07 — within noise) at 54% of the cost. For a tier-3 gate role, if the
   trap-coverage gap is deemed noise, the budget variant is the rational default with A reserved
   for trap-dense planning; if trap coverage is deemed load-bearing, keep A.

## Caveats

- Ceiling effects: verifiability, slop, and (mostly) clarity/decision_completeness are pinned at
  or near 5.0 for all variants — only trap_coverage and density discriminate. The rubric
  saturated; a harder key or stricter anchors would separate variants better.
- n = 15 per variant per criterion (5 samples × 3 judges), but judges scored the same artifacts,
  so effective quality n is 5 per task-variant cell. Trap-coverage gaps of ~0.35 with SD ~0.19
  are suggestive, not conclusive.
- Task-1 traps T1-1/T1-2 were missed almost universally (1/15 and 0/15 pins) — they measure a
  shared blind spot, and effectively shrink the discriminating surface of the key.
- Judges were consistent to within 1 point everywhere, which may indicate genuine agreement or
  shared leniency anchored on the same notes-style rubric.
- Unit prices are per-artifact averages supplied by the harness; B's speed advantage
  (305s vs 343/380s) partially offsets but does not close its 4× cost gap vs C.
