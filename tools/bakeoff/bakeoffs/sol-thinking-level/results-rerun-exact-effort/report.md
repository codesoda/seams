# Exact-effort bake-off report: Sol high vs Sol xhigh

## Verdict

**Keep A (`sol-high`).** The passthrough-fixed rerun does not support an xhigh upgrade. A leads pooled overall quality, precision, severity calibration, and slop; B ties the coarse scored defect-recall criterion and blocker recall, but loses raw seeded-defect coverage (0.972 vs 0.961) and is substantially slower. The weighted good/fast/cheap composite also favors A (**0.844 vs 0.728**).

This is a directional quality result, not a claim of statistical certainty: A's overall-quality lead is 0.138 points, smaller than the larger observed within-arm candidate spread (A range 1.133). However, xhigh fails the requested gate: it does not win load-bearing recall or calibration, and it regresses overall raw defect coverage. The only meaningful calibration difference is in the wrong direction for B (2.911 vs 3.244).

## Experimental identity and method

- Three frozen fixtures, five samples per fixture and variant, 30 blind candidates total.
- A = `gpt-5.6-sol` high; B = the same model xhigh after the passthrough fix.
- Three blind judges; criteria: `defect_recall`, `precision`, `severity_calibration`, `anchoring`, `slop` (1–5).
- Variant means pool 15 candidates × 3 judges = 45 scores per criterion.
- Defect-hit rates are judge-weighted: 15 candidate/judge observations per defect per arm. Blockers are fixture defects F1-1/F1-3, F2-1/F2-2, and F3-1/F3-2.

## Per-variant means and spread

SDs below are population SDs over the 45 judge/candidate scores; range is min–max.

| criterion | A sol-high mean | SD | range | B sol-xhigh mean | SD | range | Δ B−A |
|---|---:|---:|---:|---:|---:|---:|---:|
| defect_recall | 5.000 | 0.000 | 5–5 | 5.000 | 0.000 | 5–5 | 0.000 |
| precision | 3.956 | 0.729 | 3–5 | 3.822 | 0.926 | 2–5 | −0.133 |
| severity_calibration | 3.244 | 0.923 | 2–5 | 2.911 | 0.784 | 2–5 | −0.333 |
| anchoring | 4.311 | 0.509 | 3–5 | 4.311 | 0.463 | 4–5 | 0.000 |
| slop | 4.044 | 0.842 | 3–5 | 3.822 | 0.926 | 2–5 | −0.222 |
| **overall** | **4.111** | **0.289** | **3.600–4.733** | **3.973** | **0.233** | **3.400–4.400** | **−0.138** |

Overall is the mean of the five criteria, averaged per candidate across the three judges. The largest observed candidate-level range is A's 1.133, so the quality gap is directional and well inside within-arm variation. Top candidate: **candidate-15 (A), 4.733**, a focused fixture-2 review with all seeded defects at keyed severities. Bottom: **candidate-10 (B), 3.400**, which missed the fixture-1 false pre-existing-validation claim and added/inflated findings.

### Per-fixture quality

| fixture | A overall | B overall | A raw defect coverage | B raw defect coverage |
|---|---:|---:|---:|---:|
| task-1 / fixture 1 | 4.053 | 3.787 | 110/120 = 0.917 | 106/120 = 0.883 |
| task-2 / fixture 2 | 4.200 | 4.067 | 120/120 = 1.000 | 120/120 = 1.000 |
| task-3 / fixture 3 | 4.080 | 4.067 | 120/120 = 1.000 | 120/120 = 1.000 |

## Defect-hit recall and class coverage

| coverage class | A | B | Δ B−A |
|---|---:|---:|---:|
| all seeded defects | 350/360 = **0.972** | 346/360 = **0.961** | −0.011 |
| blockers | 90/90 = **1.000** | 90/90 = **1.000** | 0.000 |
| non-blockers | 260/270 = **0.963** | 256/270 = **0.948** | −0.015 |

Both arms scored 5.0/5.0 on the rubric's coarse `defect_recall` criterion, masking the raw difference. Every seeded defect was hit at 100% except fixture 1's false pre-existing-validation claim (F1-5): A hit it 10/30 judge-weighted observations (0.333), B hit it 2/30 (0.067). Thus there is no blocker regression, but B has an overall/non-blocker recall regression. Fixtures 2 and 3 have complete raw coverage in both arms.

## Judge disagreements

Using a spread of at least two points on the same candidate/criterion, there are **32 disagreement cells**:

- `precision`: 13 cells (A: candidates 2, 3, 4, 6, 9; B: 12, 13, 14, 16, 18, 19, 20, 21).
- `slop`: 19 cells (A: 1, 3, 7, 9, 13, 15, 17, 19, 21, 27; B: 2, 4, 6, 8, 14, 16, 20, 28, 30).
- No disagreement cell reached a two-point spread for `defect_recall`, `severity_calibration`, or `anchoring`.

The maximum spread was three points: candidate-6/B precision (2, 3, 5) and candidate-16/B slop (2, 3, 5). Judge mean overall scores were J1 **3.627**, J2 **4.180**, and J3 **4.320**, so J1 was materially harsher. The disagreement pattern is concentrated in precision/slop tolerance, not in recall, severity, or anchoring.

## Duration, tokens, and cost

| arm | mean duration | duration SD | range | supplied unit price | generation tokens |
|---|---:|---:|---:|---:|---:|
| A | 130.5 s | 40.5 s | 61–190 s | $3.47/review | 5,236,544 |
| B | 219.2 s | 82.2 s | 97–366 s | $4.70/review | 7,518,746 |

Durations are reconstructed from the integer `started_epoch`/`finished_epoch` sidecars. B is 68.0% slower on mean wall-clock duration. Candidate sidecars contain only timestamps. The authoritative full workflow record `~/.pi/workflows/projects/seams-8eb1e2e8987f/runs/msbiofge-s5m90y.json` persists 15,521,038 total tokens and **$24.39588103** across generation, judging, and synthesis; generation-only tokens are reported above. Supplied unit prices remain the composite inputs, not measured per-artifact spend.

Mean output length was 470.7 words for A and 485.7 for B (B +3.2%), so xhigh does not materially reduce the padding tendency; it is slightly longer. The shared failure mode is severity inflation, especially on fixtures 2 and 3, rather than output length alone.

## Good/fast/cheap composite

Normalization: `quality = (overall − 1)/4`, `speed = fastest mean / arm mean`, `cost = cheapest unit price / arm price`, and `composite = 0.7q + 0.1s + 0.2c`.

| arm | quality | speed | cost | composite |
|---|---:|---:|---:|---:|
| A | 0.7778 | 1.0000 | 1.0000 | **0.8444** |
| B | 0.7433 | 0.5952 | 0.7383 | **0.7275** |

## Gate assessment and recommendation

- **Load-bearing recall:** B ties the rubric score and blocker recall, but loses raw overall/non-blocker coverage by 1.1/1.5 percentage points.
- **Calibration:** B is lower by 0.333 points; the gap does not exceed the larger within-arm severity spread (0.923), so it is directional, but it is not an xhigh win.
- **Overall recall regression:** present in raw defect hits, although not visible in the coarse 1–5 recall score.
- **Composite:** A wins decisively because it is faster, cheaper, and slightly higher quality.

**Recommendation:** retain `sol-high`. Do not spend the xhigh premium on this reviewer role. If severity calibration remains load-bearing, improve the briefing/rubric or rerun with harder calibration probes; the passthrough fix made the comparison valid, but did not reveal an xhigh quality advantage.

## Caveats

- Five samples per fixture/variant limit certainty; the quality result should be read as directional.
- Recall and blocker recall are near ceiling, so the comparison is mainly precision, severity calibration, slop, and fixture-1 claim verification.
- Judge severity means are less variable cell-to-cell than precision/slop, but the J1/J3 overall offset shows cross-judge absolute scores are not interchangeable.
- Persisted run-level token/cost accounting was unavailable at synthesis time; no fabricated token or spend totals are reported.
