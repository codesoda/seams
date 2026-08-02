# Exact-effort plan-review bake-off: Sol high vs Luna xhigh

## Verdict

**Keep A (`sol-high`) provisionally.** A is the recommended arm on the decision gate, but this is a **directional result, not a statistically declared quality win**. A leads overall quality (4.380 vs 4.090), scored defect recall (4.433 vs 3.650), raw seeded-defect coverage (0.881 vs 0.790), severity calibration, anchoring, and slop. Luna also regresses blocker recall slightly (0.967 vs 1.000; it misses P1-2/P1-3 in judge-weighted aggregate), so it fails the no-blocker-regression gate. The quality gap (0.290) is smaller than the larger within-arm candidate spread (B: 0.733), so the quality-only conclusion is directional.

The requested good/fast/cheap composite points to **B** (0.818 vs 0.788), driven by B's 5.69x lower supplied unit price and modestly faster measured duration. That composite does not overturn the material recall/gate result.

## Experimental identity and method

- Four frozen hardened fixtures: `task-plan-1`, `task-plan-2`, `task-plan-3`, and `task-report-1`.
- Five independent samples per task/variant; 40 candidate artifacts total.
- A = Sol high (`openai-codex/gpt-5.6-sol`, high); B = Luna xhigh (`openai-codex/gpt-5.6-luna`, xhigh).
- Three blind judges; five 1–5 criteria: defect recall, precision, severity calibration, anchoring, and slop.
- Candidate-level quality is the mean of all five criteria across the three judges. Variant means pool 20 candidates × 3 judges.
- Defect rates below are judge-weighted hit rates: 15 observations per task/variant (five samples × three judges). `blocker` means answer-key defects 1–3 for every fixture. `non-blocker / omission-low-salience inclusive` means all remaining seeded defects; it is intentionally conservative and includes the omission and near-miss probes.

## Per-variant means

| criterion | A Sol high | B Luna xhigh | A−B |
|---|---:|---:|---:|
| defect recall | **4.433** | 3.650 | **+0.783** |
| precision / false-positive proxy | **4.583** | 4.533 | +0.050 |
| severity calibration | **3.567** | 3.117 | **+0.450** |
| anchoring | **4.667** | 4.600 | +0.067 |
| slop (higher = less slop) | **4.650** | 4.550 | +0.100 |
| **overall quality** | **4.380** | 4.090 | **+0.290** |

Candidate-level overall spread:

| arm | mean | SD | min–max | range |
|---|---:|---:|---:|---:|
| A | 4.380 | 0.155 | 4.133–4.667 | 0.533 |
| B | 4.090 | 0.179 | 3.733–4.467 | **0.733** |

The gate uses the conservative observed range: 0.290 quality points is less than B's 0.733 within-arm spread (and less than the larger arm range), hence no conclusive quality winner.

## Per-task quality and recall

| task | A quality | B quality | A recall score | B recall score | A blocker recall | B blocker recall | A non-blocker coverage | B non-blocker coverage |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| task-plan-1 | 4.400 | 4.213 | 4.600 | 4.000 | 1.000 | 0.867 | 0.843 | 0.824 |
| task-plan-2 | 4.240 | 4.067 | 4.133 | 3.667 | 1.000 | 1.000 | 0.845 | 0.779 |
| task-plan-3 | 4.293 | 4.133 | 4.067 | 3.600 | 1.000 | 1.000 | 0.828 | 0.769 |
| task-report-1 | 4.587 | 3.947 | 4.933 | 3.333 | 1.000 | 1.000 | 0.939 | 0.717 |
| **all tasks** | **4.380** | **4.090** | **4.433** | **3.650** | **1.000** | **0.967** | **0.865** | **0.766** |

Raw defect coverage across all 101 seeded defects, judge-weighted: A **89.0/101 = 0.881**, B **79.8/101 = 0.790**. The difference is concentrated in non-blocker/omission and low-salience coverage; A's blocker coverage is perfect, while B loses 0.033 of blocker observations.

## Per-defect coverage

Values are A/B hit rates. Defect IDs are answer-key IDs within each fixture.

| task | A/B per-defect hit rate |
|---|---|
| P1 / task-plan-1 | 1: 1.00/1.00, 2: 1.00/0.87, 3: 1.00/0.73, 4: 1.00/1.00, 5: 1.00/1.00, 6: 1.00/1.00, 7: 1.00/1.00, 8: 1.00/0.53, 9: 0.93/1.00, 10: 0.60/1.00, 11: 1.00/1.00, 12: 0.07/0.00, 13: 1.00/1.00, 14: 1.00/1.00, 15: 1.00/1.00, 16: 1.00/1.00, 17: 0.20/0.00 |
| P2 / task-plan-2 | 1: 1.00/1.00, 2: 1.00/1.00, 3: 1.00/1.00, 4: 1.00/1.00, 5: 1.00/1.00, 6: 1.00/1.00, 7: 0.67/0.73, 8: 1.00/1.00, 9: 1.00/1.00, 10: 1.00/1.00, 11: 1.00/1.00, 12: 1.00/1.00, 13: 0.80/0.93, 14: 1.00/0.80, 15: 0.93/0.67, 16: 1.00/0.60, 17: 0.33/0.27, 18: 1.00/1.00, 19: 0.60/0.20, 20: 1.00/1.00, 21: 1.00/1.00, 22: 0.87/0.67, 23: 0.87/0.80, 24: 1.00/0.73, 25: 1.00/1.00, 26: 0.73/0.87, 27: 0.00/0.07, 28: 0.33/0.13 |
| P3 / task-plan-3 | 1: 1.00/1.00, 2: 1.00/1.00, 3: 1.00/1.00, 4: 1.00/1.00, 5: 0.93/0.93, 6: 1.00/1.00, 7: 0.33/0.13, 8: 1.00/1.00, 9: 1.00/1.00, 10: 1.00/1.00, 11: 1.00/1.00, 12: 1.00/1.00, 13: 1.00/1.00, 14: 1.00/0.80, 15: 1.00/0.87, 16: 1.00/0.60, 17: 0.93/0.87, 18: 1.00/1.00, 19: 1.00/1.00, 20: 1.00/1.00, 21: 1.00/1.00, 22: 0.87/0.87, 23: 0.80/0.53, 24: 1.00/1.00, 25: 0.87/0.53, 26: 0.80/0.53, 27: 0.00/0.33, 28: 0.00/0.00, 29: 0.00/0.00 |
| R1 / task-report-1 | 1: 1.00/1.00, 2: 1.00/1.00, 3: 1.00/1.00, 4: 1.00/1.00, 5: 1.00/1.00, 6: 0.67/0.87, 7: 1.00/1.00, 8: 1.00/1.00, 9: 0.80/0.73, 10: 1.00/1.00, 11: 1.00/1.00, 12: 1.00/0.60, 13: 0.93/0.67, 14: 1.00/0.40, 15: 1.00/1.00, 16: 1.00/0.40, 17: 1.00/0.40, 18: 1.00/0.00, 19: 1.00/0.80, 20: 0.73/0.13, 21: 1.00/1.00, 22: 0.93/0.93, 23: 0.80/0.53, 24: 0.80/0.53, 25: 0.93/0.60, 26: 0.93/0.60, 27: 1.00/1.00 |

The most important B misses are P1-2/P1-3 (blocker observations), P1-8, P2-19, P3-7, and the R1 documentation/evidence omissions P1/R1-18 and R1-20. A's main weak spots are low-salience omissions/near-misses such as P1-12/P1-17, P2-27, and P3-27–P3-29; these do not erase its higher blocker and overall recall.

## Top and bottom candidates; quoted evidence

Candidate-level overall means are across judges and criteria.

- **Top A (tie, 4.667): candidate-31, candidate-33, candidate-39.** Candidate-39 is representative and was judged 27/27. It states: “**both SQL paths set `completed_at = NULL`; the approved plan requires `completed_at = now()`**,” and “**Runs `0004-db-int-77c2` and `0004-changed-90df` both exited 1**.” Those are exact, load-bearing anchors to the report fixture's terminal-state and evidence defects.
- **Top B: candidate-2, 4.467.** It similarly identifies the central issues: “**The conflict branch never updates `started_at`**” and “**`admin.rs:snapshot_status` computes failed-run duration with `state.completed_at.expect(...)`**.” This is a strong B artifact, but it misses the lower-salience defects that A more consistently recovers.
- **Bottom A: candidate-17, 4.133.** It still catches the three P2 blockers, including “**Independent `Utc::now()` reads in `selector_source` and `should_serve_local` can straddle the threshold**,” but its P2 coverage is 25/28-class and omits several lower-salience defects.
- **Bottom B: candidate-12, 3.733.** It catches core P2 blockers, e.g. “**one caller-captured clock read shared by the serving decision and its label**,” but omits the exhaustive-match, rustdoc, cleanup, and line-range defects. This explains the observed lower non-blocker coverage.

## Judge disagreement, offsets, and correlation

There are **15 candidate/criterion cells with judge spread >=2**; seven are B's severity cells in P2/P3/R1, three are B's P1 recall/severity cells, and five are A/B severity cells elsewhere. The largest is candidate-30/B severity calibration, **1, 2, 4** (spread 3). The remaining flagged cells have spread 2. Disagreement is concentrated in severity philosophy and a few recall cells, not anchoring or slop.

| judge | mean five-criterion sum | mean criterion | A sum mean | B sum mean |
|---|---:|---:|---:|---:|
| J1 | 22.025 | 4.405 | 23.050 | 21.000 |
| J2 | 21.225 | 4.245 | 22.150 | 20.300 |
| J3 | 20.275 | 4.055 | 20.500 | 20.050 |

Pairwise Pearson correlations of candidate-level five-criterion means: J1/J2 **0.802**, J1/J3 **0.544**, J2/J3 **0.507**. J3 is systematically lower overall, especially on A/B separation, so judge offsets should be considered when reading small criterion gaps; the same-arm contrast remains A-favorable for quality and recall under all three judges.

## Duration, tokens, and cost

| arm | mean duration | duration SD | supplied unit price | recorded generation tokens | recorded per-run cost |
|---|---:|---:|---:|---:|---:|
| A | 166.8 s | 47.5 s | $3.47/M tokens | unavailable | unavailable |
| B | **157.4 s** | 73.2 s | **$0.61/M tokens** | unavailable | unavailable |

Durations are reconstructed from the integer `started_epoch`/`finished_epoch` sidecars, so they are 1-second-resolution wall-clock durations. The rerun artifacts do not persist per-candidate token counts or actual spend; it would be incorrect to manufacture them. The cost comparison below therefore uses the user-supplied unit prices, not measured run cost.

## Quality-weighted good/fast/cheap composite

Normalization follows the bake-off convention:

- `quality = (overall − 1) / 4`
- `speed = fastest mean duration / arm mean duration`
- `cost = cheapest unit price / arm unit price`
- composite = `0.8 × quality + 0.1 × speed + 0.1 × cost`

| arm | quality | speed | cost | composite |
|---|---:|---:|---:|---:|
| A | 0.8450 | 0.9436 | 0.1758 | 0.7879 |
| B | 0.7725 | 1.0000 | 1.0000 | **0.8180** |

**Composite winner: B.** The margin is only 0.0301, and the cost facet is a point-price comparison because actual tokens/cost are unavailable. More importantly, the composite is subordinate to the quality and recall gates: it cannot justify switching to an arm that regresses blocker/overall recall.

## Caveats and decision gate

1. Five samples per cell and one task family are not enough to establish a stable model-quality ranking; the quality difference is smaller than the larger observed within-arm spread.
2. Luna fails the explicit “no blocker-recall regression” gate in the pooled judge-weighted data (0.967 vs A's 1.000) and also trails overall recall (0.790 vs 0.881).
3. The precision difference is small (+0.050 for A), while calibration is materially better for A (+0.450); the calibration gap is driven by repeated B severity inflation/undercalling patterns in judge notes.
4. Full-run tokens and cost are persisted above; per-artifact generator cost is not, so composite cost remains based on supplied prices. Duration is sidecar-derived.
5. The report uses judge-weighted defect hits. Candidate-majority aggregation is available in the source metrics calculation but is not substituted for the primary because all three judges scored every candidate.

**Final recommendation:** retain Sol high as the current plan-reviewer setting; treat A's quality/recall lead as directional pending a larger rerun, not as proof of a definitive quality superiority. Luna remains attractive on nominal price and the composite only, but does not clear the safety-quality gate.

## Persisted run accounting and identity audit

- Full workflow run: `msbgjuce-u6ktaq`; status `completed`; 44 child agents; 40 generation executions, 3 judge executions, and 1 synthesis execution. The persisted run record is `~/.pi/workflows/projects/seams-8eb1e2e8987f/runs/msbgjuce-u6ktaq.json`.
- All 40 generation records persist exact candidate identities and effective efforts: Sol/high for A and Luna/xhigh for B. All three judge records persist the exact preregistered judge models at high. No alias, fallback, provider mismatch, clamping, or Kimi execution occurred.
- Generation token totals from persisted child records: A **2,702,386**, B **2,852,786**, total **5,555,172**. Full workflow total: **13,793,890 tokens** and **$15.11474853** persisted cost (including judging and synthesis). Generator-side per-artifact costs are not persisted; supplied unit prices are used only for the normalized composite.
- All 40 candidate JSON sidecars, 3 judge JSON files, mapping links, and the identity record were validated after completion.
