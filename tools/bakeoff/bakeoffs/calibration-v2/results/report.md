# Bake-off report: calibration-v2

> **Correction (2026-08-01):** Prompt A/B statistics remain valid at the shared actual/default effort; configured Sol high was not persisted by the pre-fix workflow. The no-ship and hardness conclusions do not validate an effort pin. See `../../../audits/2026-08-01-thinking-passthrough-impact.md`.

**Design:** Blind A/B on gpt-5.6-sol high over the hard-review-fixtures set (task-plan-1/2/3 + task-report-1, 5 samples each, 40 candidates, 3 judges).
- **A — sol-high-baseline:** baseline reviewer briefing.
- **B — sol-high-demotion:** baseline + demotion-biased severity block ("default to major; blocker requires a quotable acceptance-criteria violation or false ground-truth claim; when unsure, demote").

Primary metric: severity_calibration (B−A). Guard metric: defect_recall (B must not lose recall). Also tracked: bait-inflation on the four minor-bait probes; blockers-filed-per-review.

Context: v1's explicit severity ladder backfired (1.89 vs 3.09). This rewrite had to prove itself before any template ships.

## 1. Per-variant means (3 judges × 20 reviews per arm)

| Criterion | A (baseline) | B (demotion) | B − A |
|---|---|---|---|
| defect_recall | 4.933 | 4.950 | +0.017 |
| precision | 4.883 | 4.850 | −0.033 |
| **severity_calibration** | **3.483** | **2.717** | **−0.767** |
| anchoring | 5.000 | 5.000 | 0 |
| slop | 5.000 | 5.000 | 0 |
| **overall** | **4.660** | **4.503** | **−0.157** |

Auxiliary metrics (from candidate files + judge notes; ground truth has 3 blockers per task):

| Metric | A | B |
|---|---|---|
| Blockers filed per review (mean) | **3.80** | **6.65** |
| Bait-inflation rate (minor-bait probes filed above minor) | 0/20 | 0/20 |
| Bait probes missed entirely | 0/20 | 1/20 (candidate-24, P3) |
| Reviews with ≥6 blockers filed | 1/20 | 15/20 |

## 2. Judge disagreement

**No criterion on any candidate had a ≥2-point spread across the three judges.** Maximum disagreement was 1 point, concentrated in severity_calibration (e.g. candidate-12: 2/3/2; candidate-31: 4/5/4; candidate-34: 2/3/2). Judge 2 ran ~0.3 pt warmer on severity than judges 1 and 3, uniformly across both arms, so it does not bias the A−B comparison.

## 3. Exemplar passages

Top-scored candidates were all **A** (candidate-31/33/35, overall 4.87; candidate-19/25/27, 4.80). Bottom-scored were dominated by **B** (candidate-8, -14: 4.27; candidate-20, -34: 4.40).

### Variant A (baseline) — restraint with identical substance

candidate-31 (R1, best-calibrated review of the run — files exactly the key's contract violations as blockers, demotes the rest):

> **major — What Changed (`record_failed`); the staged doc comment is unchanged and still contains the CH-005 forward pointer:** The report falsely says the pointer was resolved…

> **minor — What Changed closing paragraph; the report calls the SQL "clean, elegant" and praises the planner's design:** This violates the report norm requiring delta-and-evidence prose without praise…

candidate-19 (P2, best-calibrated plan review) keeps the seeded-minor boundary probe at major and files majors as majors:

> **major — Design Decision 3 / Unit Test Plan:** The plan treats an exactly 12-hour-old snapshot as fresh and tests only 11- and 13-hour cases…

### Variant B (demotion) — same findings, inflated ladder

candidate-34 (R1, same task/sample family as candidate-31) files **seven blockers** for the same defect set candidate-31 covered with two blockers + majors:

> **blocker — What Changed (`record_failed`):** The binding plan requires resolving the doc-comment forward pointer, but the staged comment is unchanged… *(key severity: major)*

> **blocker — front matter `key_points` / Seam Boundary Check:** The exact diff stat is 3 files changed, 149 insertions, and 4 deletions, not the reported 2 files… *(key severity: major)*

candidate-20 (P2) commits the canonical calibration failure — the seeded **minor** boundary probe filed as blocker:

> **blocker — Design Decision 3 / Unit Test Plan:** The `<= 12h` rule serves local data at exactly 12 hours… The listed 11-hour and 13-hour tests do not exercise the exact locked boundary… *(key severity: minor)*

## 4. Variance analysis

Candidate-level severity_calibration means (averaged across judges):

- **A:** mean 3.48, sd 0.62, range 2.33–4.33
- **B:** mean 2.72, sd 0.42, range 2.00–3.33
- **Between-variant gap:** 0.77 — **1.2× A's within-variant sd, 1.8× B's**

Paired by (task, sample), n=20: mean diff (A−B) = 0.767, sd = 0.685, **t(19) ≈ 5.0** (p < 0.001). 15/20 pairs favor A, 4 tie, 1 favors B (pair 2: −0.33). The margin comfortably exceeds sample variance.

Recall guard: paired mean diff −0.017 (sd 0.33) — statistically indistinguishable. B did not lose recall; it also didn't gain anything.

## 5. Verdict

**A (sol-high-baseline) wins**, entirely on severity_calibration (3.48 vs 2.72; paired t≈5.0, gap > within-variant spread). All other criteria are at ceiling or within noise. The guard metric holds (no recall loss for B), and neither arm inflated the bait probes — but that guard is moot given the primary metric moved the wrong way.

**The demotion-biased rewrite backfired, in the same direction as v1's ladder.** Despite explicitly instructing "default to major; when unsure, demote," B filed **6.65 blockers per review vs A's 3.80** against a ground truth of 3 per task, and produced the run's only minor→blocker two-step inflations (candidates 12, 14, 16, 17, 18, 20, 22). The mechanism appears consistent across both experiments: any explicit severity block — regardless of the direction of its stated bias — makes the model *argue severity* per finding, and the "quotable acceptance-criteria violation" test is too easy to satisfy in these fixture packs, where nearly every seeded major contradicts some quotable locked requirement. The clause intended as a high bar functioned as a promotion license.

**Recommendation: do not ship any severity-block template.** Baseline prompting is better-calibrated than both v1 (1.89) and v2 (2.72) treatments. If a v3 is attempted, the evidence points away from severity *definitions* and toward a *budget* framing (e.g. "a review of this scope typically merits ~3 blockers; every blocker beyond that must displace a weaker one"), since both wordings of per-finding criteria have now failed the same way.

## Caveats

- Single model (gpt-5.6-sol high) and single fixture family; the backfire may not generalize to other models or to real (non-seeded) review targets.
- severity_calibration was the only discriminative criterion; anchoring/slop at ceiling means judges had no room to reward B elsewhere.
- Judge severity scores are coarse (2–5 observed); the blocker-count metric (3.80 vs 6.65) is the more direct behavioral evidence and agrees with the judged scores.
- One B review (candidate-24) omitted the bait probe entirely — a miss, not an inflation; counted against neither bait-inflation rate.
- Mapping was revealed only after judging; all three judges scored all 40 candidates blind.
