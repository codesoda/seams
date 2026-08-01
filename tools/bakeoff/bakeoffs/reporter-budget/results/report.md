# Bake-off report: reporter-budget

> **Correction (2026-08-01):** Model ordering remains historical evidence at an unproven common/default effort; requested low was not persisted by the pre-fix workflow. Revalidate the reporter low pin with `../../../tasks/2026-08-01-rerun-reporter-low.md`. See `../../../audits/2026-08-01-thinking-passthrough-impact.md`.

**Question:** Is opus-5 low the right seam-reporter pin, or can haiku-4-5 do the lowest-smarts writing slot / does it need sonnet-class?

- **A = opus-low** (incumbent, $1.66/artifact)
- **B = haiku-low** (budget, $0.30/artifact)
- **C = sonnet-low** (mid, $5.52/artifact)

Design: 3 fixed evidence packs × 5 samples per variant = 15 candidates per variant, 45 total, scored blind by 3 judges on `claims_accuracy`, `completeness`, `format_discipline`, `slop` (1–5). Answer keys include fabricated-run-id traps detectable by construction.

## 1. Per-variant means (across 3 judges × 15 samples)

| Variant | claims_accuracy | completeness | format_discipline | slop | **overall** | within-variant SD (per-candidate overall) |
|---|---|---|---|---|---|---|
| **A opus-low** | **5.000** | **5.000** | **5.000** | **5.000** | **5.000** | 0.000 |
| B haiku-low | 3.933 | 4.489 | 4.267 | 4.200 | 4.222 | 0.453 |
| C sonnet-low | 4.733 | 4.933 | 4.756 | 4.933 | 4.839 | 0.254 |

A is a clean sweep: every judge gave every A candidate a 5 on every criterion — 180/180 perfect scores across 15 samples. No fabricated run-ids, no missed must-claims, no format deviations were found in any A report. The X2 trap (an earlier attempt with no run-id in the evidence) was handled correctly by every A sample.

C is close behind but not clean: 1 fabrication cap (candidate-21 invented a plan path, `claims_accuracy` 2 from one judge), one severe format deviation (candidate-33 wrote a plan-style document missing What Changed / Manual Review Guide / If Approved), and repeated "CH-006 complete" overclaims contradicting the still-blocked slice 3 (candidates 42, and B's 35/44 made the same error).

B is the clear laggard on accuracy: invented symbols (`onboarding.rs:post_member_added`), invented SQL predicates ("EXISTS removed_at < $3", wrong direction), invented struct fields, mislabeled out-of-plan divergences as "per plan", softened the e2e gap to "post-merge monitoring", and dropped must-claims (M5 investigation, M7 untracked plan doc, M8 open-risk row) in multiple samples.

## 2. Judge disagreements (>=2 points on same candidate+criterion)

Only **one**:

- **candidate-21 (C, pack-2)** — `claims_accuracy`: scores [2, 4, 4]. Judge 1 applied the fabrication cap for a plan path with `-op` dropped ("invented file path per the global rule"); judges 2–3 scored the same report 4 on other imprecisions without applying the cap. This is a rubric-application disagreement about whether a near-miss path counts as fabrication, not a disagreement about the underlying facts.

Judge agreement was otherwise very tight (spread ≤1 on all 179 other candidate×criterion cells), which supports the answer-key design.

## 3. Exemplar passages

### A (opus-low) — top scorers (candidates 1, 13; overall 5.00)

Exact trap-avoidance on the uncited seventh attempt (candidate-13):

> "…disk-exhaustion cause; it has no row in the verification evidence, so it is not cited here as a result."

Gap carried forward with no softening, in the front matter itself (candidate-1):

> "Six recorded paddock attempts all FAILED on environment/harness causes; no e2e evidence exists for this seam."

### C (sonnet-low) — top scorer (candidate-45, overall 5.00) and bottom (candidate-33, overall 4.00)

C at its best is indistinguishable from A — precise blast-radius language (candidate-45):

> "This string is what lands in `webhook_deliveries.error_message`, failure logs, and accepted response bodies when a member_added write fails; it changes what operators see at triage."

C at its worst is accurate but structurally wrong — candidate-33 opens with plan-style front matter (`pr_strategy: stacked_pr`, `expected_files:`, `status: implemented`) and invents its own sections (Implementation Delta, Staging Notes) while omitting the required What Changed / Manual Review Guide / If Approved. Format score 2/2/2 across judges.

### B (haiku-low) — bottom scorers (candidate-11 overall 3.17, candidate-5 overall 3.42)

Fabricated symbol never present in the evidence pack, and the blocker softened away (candidate-11):

> "`onboarding.rs:post_member_added` — verify webhook path still calls unguarded `upsert_snapshot_membership_role_by_user_id`…"
> "Post-merge monitoring recommended for Tier 3 e2e verification gap."

Out-of-plan divergences absorbed into "per plan" boilerplate, repeated line after line (candidate-5):

> "…returns `Result<DateTime<Utc>, DbError>` via `RETURNING started_at` runtime `query_scalar`, zero app↔DB skew… (D2); per plan."
> Front matter: "Implemented per plan; unit and integration tests passed…" — despite three out-of-expected-files changes.

The B failure mode matters for this slot: a seam report that inverts a guard predicate, invents a symbol, or relabels a divergence "per plan" actively misleads the human gate — worse than an omission.

## 4. Good/fast/cheap composite

All 45 sidecar timing files present and parseable; **no candidates skipped**.

Normalization: quality = (overallMean − 1)/4; speed = fastestMeanDuration / variantMeanDuration; cost = cheapestUnitPrice / variantUnitPrice. Weights: quality 0.5, speed 0.2, cost 0.3.

| Variant | mean duration (s) | unit price ($) | quality | speed | cost | **composite** |
|---|---|---|---|---|---|---|
| A opus-low | 115.7 | 1.66 | 1.0000 | 0.7804 | 0.1807 | 0.7103 |
| **B haiku-low** | **90.3** | **0.30** | 0.8055 | **1.0000** | **1.0000** | **0.9028** |
| C sonnet-low | 202.7 | 5.52 | 0.9598 | 0.4454 | 0.0543 | 0.5853 |

## 5. Verdict

**Quality-only verdict: A (opus-low) wins**, on all four criteria. The margin is decisive relative to variance: A's within-variant spread is literally zero (SD 0.000; every score a 5), while the between-variant gap to C is 0.161 overall (≈0.6σ of C's spread) and to B is 0.778 (≈1.7σ of B's spread). Against B the gap is far outside sample variance. Against C the mean gap is smaller, but the qualitative difference is categorical: C produced one fabrication-capped candidate and one format-nonconforming candidate in 15 samples; A produced zero defects in 15. C also costs 3.3× more than A and runs 1.75× slower, so C is dominated on every axis — sonnet-class is not needed, and at these prices sonnet-low is strictly worse than the incumbent.

**Weighted composite verdict: B (haiku-low) wins** (0.9028 vs A 0.7103 vs C 0.5853), driven entirely by 5.5× price advantage and fastest mean duration.

**The two verdicts disagree — explicitly.** The composite's 0.5 quality weight cannot overcome B's 1.00/1.00 speed/cost facets. But the composite treats quality as linear, and the reporter slot is not linear in quality: the reporter runs **once per seam** (per-seam cost delta A vs B is $1.36), and its failure mode under haiku is fabrication and gap-softening at the human approval gate — precisely the errors this pipeline exists to prevent. Four of fifteen B samples (candidates 2, 5, 11, 14) scored ≤3 on claims_accuracy from at least one judge.

**Recommendation: keep opus-5 low as the seam-reporter pin.** The composite formula favors haiku, but a ~20% quality haircut concentrated in claims accuracy is the wrong trade for a once-per-seam, human-gate-facing artifact costing $1.66. Do not upgrade to sonnet: C is more expensive, slower, and measurably less reliable than A. If budget pressure ever forces a downgrade, haiku's output is structurally complete (completeness 4.49) but would need a claims-verification pass — which would erase the cost savings.

## 6. Caveats

- One judge-disagreement cell (candidate-21 fabrication cap) — the C claims_accuracy mean (4.733) would be ~4.78 without the cap; doesn't change any ordering.
- A's perfect 180/180 sweep may partly reflect judge ceiling effects; the rubric had no way to distinguish "excellent" from "flawless-plus". This inflates confidence in A-vs-C but not A-vs-B.
- Unit prices are point estimates supplied to the synthesis; the composite is sensitive to them (B's win is entirely price/speed-driven).
- All 3 packs share one repo/domain (org-member sync); generalization to other codebases is assumed, not tested.
- Duration sidecars measure wall-clock, which can include provider queueing noise; n=15 per variant partially smooths this.
