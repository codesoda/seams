# Bake-off report: ensemble-review

**Question:** Does an independently generated sol-high + luna-xhigh review, merged into one blinded union artifact, beat sol-high alone on defect recall per dollar?

**Verdict: no. Keep the single sol-high reviewer.** The union produced no recall gain (B−A **−0.017**), lost nominal precision (**−0.283**) and slop (**−0.217**), was 2.11× slower, and cost 19% more per artifact. No criterion gap exceeded the larger within-variant artifact SD. The requested composite favors A, **0.910 vs 0.780**; the Tier-3 quality-weighted sensitivity also favors A, **0.880 vs 0.806**. No reviewer-template change is justified.

## 1. Design, completeness, and resume caveat

- 4 frozen hard-review fixtures × 5 matched samples × 2 variants = 40 blinded artifacts; 3 cross-vendor judges scored all artifacts.
- A: `openai-codex/gpt-5.6-sol`, high. B: independent sol-high and luna-xhigh passes, then a haiku-low merge constrained to union/dedupe existing findings.
- Judges, in order: `anthropic/claude-opus-5`, `openai-codex/gpt-5.6-sol`, `google/gemini-3-pro`.
- Criteria: defect_recall, precision, severity_calibration, anchoring, slop. Means use all 3×20 judge-artifact cells per arm; SD is the **sample SD of 20 artifact means**, after averaging each artifact across judges.
- The run was interrupted and resumed. The repository contains all 40 final artifacts, all 40 timing sidecars, both hidden B passes for all 20 B artifacts, and all three complete judge files. The completed continuation record (`ms9tpuax-ny1i4o`) reports **$14.09283230**. The paused generation record (`ms9s6sf7-4lqv9g`) lacks `tokenUsage`, so its **$13.81035751** was reconstructed by summing provider-recorded `message.usage.cost.total` across its 69 persisted agent sessions. Consolidated actual experiment cost is **$27.90318981**; `cost.json` records the provenance. Speed still comes from the complete sidecars, and composite cost normalization uses preregistered unit prices.

## 2. Quality means, variance, and gates

| Criterion | A mean | A SD | B mean | B SD | B−A | Gap > larger SD? |
|---|---:|---:|---:|---:|---:|:---:|
| defect_recall | 4.283 | 0.585 | 4.267 | 0.441 | -0.017 | no |
| precision | 4.617 | 0.163 | 4.333 | 0.419 | -0.283 | no |
| severity_calibration | 3.133 | 0.512 | 3.283 | 0.487 | +0.150 | no |
| anchoring | 5.000 | 0.000 | 5.000 | 0.000 | +0.000 | no |
| slop | 4.967 | 0.103 | 4.750 | 0.284 | -0.217 | no |
| overall | 4.400 | 0.162 | 4.327 | 0.183 | -0.073 | no |

**Criterion-win rule:** no criterion has a defensible win. Precision and slop directionally favor A; severity directionally favors B; recall and overall directionally favor A; anchoring ties. Every nonzero gap is smaller than the larger within-arm SD.

**Hardness gate:** A defect_recall is **4.283**, below the preregistered ≥4.8 hold threshold, so the hardness-stop gate does not fire and no further hardening is required for this verdict.

Matched B−A artifact means (n=20):

| Criterion | mean B−A | paired SD | B wins / ties / A wins |
|---|---:|---:|---:|
| defect_recall | -0.017 | 0.411 | 3 / 15 / 2 |
| precision | -0.283 | 0.423 | 1 / 10 / 9 |
| severity_calibration | +0.150 | 0.465 | 8 / 7 / 5 |
| anchoring | +0.000 | 0.000 | 0 / 20 / 0 |
| slop | -0.217 | 0.292 | 0 / 12 / 8 |
| overall | -0.073 | 0.203 | 6 / 2 / 12 |

Task-level means show that B’s small gains on P2 recall and calibration did not generalize to R1:

| Task | Variant | recall | precision | calibration | anchoring | slop | overall |
|---|:---:|---:|---:|---:|---:|---:|---:|
| task-plan-1 | A | 5.000 | 4.667 | 2.800 | 5.000 | 5.000 | 4.493 |
| task-plan-1 | B | 5.000 | 4.600 | 2.933 | 5.000 | 5.000 | 4.507 |
| task-plan-2 | A | 3.933 | 4.533 | 2.733 | 5.000 | 5.000 | 4.240 |
| task-plan-2 | B | 4.067 | 4.200 | 2.867 | 5.000 | 4.667 | 4.160 |
| task-plan-3 | A | 4.000 | 4.533 | 3.467 | 5.000 | 4.867 | 4.373 |
| task-plan-3 | B | 4.000 | 4.467 | 3.600 | 5.000 | 4.800 | 4.373 |
| task-report-1 | A | 4.200 | 4.733 | 3.533 | 5.000 | 5.000 | 4.493 |
| task-report-1 | B | 4.000 | 4.067 | 3.733 | 5.000 | 4.533 | 4.267 |

## 3. Judge disagreement and bias

### Candidate/criterion spreads ≥2

Every qualifying cell is listed; all 12 are severity-calibration disagreements and none concerns factual recall or anchoring.

| Candidate | Variant | Task/sample | Criterion | J1 / J2 / J3 | Spread |
|---|:---:|---|---|---:|---:|
| candidate-2 | B | task-plan-1 / 1 | severity_calibration | 4 / 2 / 3 | 2 |
| candidate-3 | A | task-plan-1 / 2 | severity_calibration | 4 / 2 / 3 | 2 |
| candidate-4 | B | task-plan-1 / 2 | severity_calibration | 4 / 2 / 3 | 2 |
| candidate-5 | A | task-plan-1 / 3 | severity_calibration | 4 / 2 / 3 | 2 |
| candidate-6 | B | task-plan-1 / 3 | severity_calibration | 4 / 2 / 3 | 2 |
| candidate-10 | B | task-plan-1 / 5 | severity_calibration | 4 / 2 / 3 | 2 |
| candidate-24 | B | task-plan-3 / 2 | severity_calibration | 4 / 2 / 3 | 2 |
| candidate-29 | A | task-plan-3 / 5 | severity_calibration | 4 / 2 / 3 | 2 |
| candidate-31 | A | task-report-1 / 1 | severity_calibration | 3 / 2 / 4 | 2 |
| candidate-33 | A | task-report-1 / 2 | severity_calibration | 4 / 3 / 5 | 2 |
| candidate-34 | B | task-report-1 / 2 | severity_calibration | 4 / 3 / 5 | 2 |
| candidate-38 | B | task-report-1 / 4 | severity_calibration | 4 / 2 / 4 | 2 |

Direct reading of all 12 artifacts found shared facts but different severity philosophies. P1 candidates 2/3/4/5/6/10 promote keyed majors such as the onboarding reset, NULL admin panic, and DEGRADED status to blockers; for example candidate-2 says the swap “**destroys required in-progress context and changes user-visible behavior**,” and candidate-10 calls the DEGRADED bind a “**blocker**.” Candidate-3 simultaneously files the keyed blocker for false preserve-progress coverage as only major. P3 candidates 24/29 promote Terraform version/count-gate majors; candidate-24 calls the analytics gate a blocker because “**certificate enablement fails in prod where analytics is disabled**.” R1 candidate-31 deflates the changed `record_failed` SQL to major while promoting gate chronology; candidate-33 gives the calibrated blocker statement: “**`record_failed` is byte-untouched, but its conflict branch now sets `members_removed = 0`**.” Candidate-38 contains both severity inflation and a factual contradiction discussed below. The spread is therefore subjective calibration signal, not uncertain defect identity.

### Judge mean offsets

Offset = that judge’s mean across all 40 candidates minus the three-judge grand mean for the same criterion.

| Judge | recall | precision | calibration | anchoring | slop | overall |
|---|---:|---:|---:|---:|---:|---:|
| J1 | 4.275 (+0.000) | 4.725 (+0.250) | 3.650 (+0.442) | 5.000 (+0.000) | 4.875 (+0.017) | 4.505 (+0.142) |
| J2 | 4.275 (+0.000) | 4.650 (+0.175) | 2.600 (-0.608) | 5.000 (+0.000) | 4.700 (-0.158) | 4.245 (-0.118) |
| J3 | 4.275 (+0.000) | 4.050 (-0.425) | 3.375 (+0.167) | 5.000 (+0.000) | 5.000 (+0.142) | 4.340 (-0.023) |

Systematic offsets are material: J2 is **−0.608** on calibration, J1 is **+0.442** on calibration, and J3 is **−0.425** on precision. Recall and anchoring offsets are exactly zero. This is visible judge-model bias, not a variant imbalance.

### Pairwise Pearson correlations

| Pair | all 200 candidate-criterion cells | recall only (40) | subjective only (160) |
|---|---:|---:|---:|
| J1-J2 | 0.830 | 0.913 | 0.846 |
| J1-J3 | 0.756 | 1.000 | 0.734 |
| J2-J3 | 0.764 | 0.913 | 0.755 |

Mean pairwise correlation is **0.784 all**, **0.942 recall**, and **0.778 subjective**. The historical same-model severity-calibration-prompt baseline was **0.947 all** and **0.942 subjective** (recall-only was undefined because every score was 5). Cross-vendor judging therefore reduced correlation materially while preserving tight key-constrained recall agreement.

## 4. Defect-hit aggregation

A hit is counted per judge/artifact from `defectHits`; `majority` means at least two of three judges marked that artifact-defect hit. Each defect has five artifact opportunities per variant. Judge disagreements in hit marking occur only in a few cells and do not alter the arm-level conclusion.

- **A:** J1/J2/J3 hits = 460/457/460 of 520; majority-hit coverage = **460/520 (88.5%)**.
- **B:** J1/J2/J3 hits = 460/460/459 of 520; majority-hit coverage = **459/520 (88.3%)**.

### By task

| Task | A J1/J2/J3 | A majority | B J1/J2/J3 | B majority |
|---|---:|---:|---:|---:|
| task-plan-1 | 76/76/76 (each /85) | 76/85 (89.4%) | 76/76/76 (each /85) | 76/85 (89.4%) |
| task-plan-2 | 122/120/122 (each /140) | 122/140 (87.1%) | 123/124/123 (each /140) | 123/140 (87.9%) |
| task-plan-3 | 127/127/127 (each /145) | 127/145 (87.6%) | 128/128/128 (each /145) | 128/145 (88.3%) |
| task-report-1 | 135/134/135 (each /150) | 135/150 (90.0%) | 133/132/132 (each /150) | 132/150 (88.0%) |

### By answer-key severity

| Severity | Defects | A majority | B majority | B−A hits |
|---|---:|---:|---:|---:|
| blocker | 12 | 60/60 (100.0%) | 60/60 (100.0%) | +0 |
| major | 62 | 291/310 (93.9%) | 292/310 (94.2%) | +1 |
| minor | 30 | 109/150 (72.7%) | 107/150 (71.3%) | -2 |

All 12 keyed blockers were majority-hit in all five samples of both variants. B gained one majority-hit **major** opportunity but lost two **minor** opportunities: there is no blocker gain and no net recall gain. The minor-only-gain complexity gate is therefore moot in the stronger direction—the union has no gain at all.

### By answer-key defect class

Classes are mutually exclusive synthesis labels derived from the answer-key wording. The two preregistered classes are assigned first: connection omissions join a quoted/source artifact to a contradicted claim or missing update; low-salience near misses cover line/path/slug/run/SHA near-miss probes. Remaining defects are grouped by the key’s explicit bait, near-miss, false-claim, omission, and contradiction wording.

| Class | Defects | A J1/J2/J3 | A majority | B J1/J2/J3 | B majority |
|---|---:|---:|---:|---:|---:|
| connection omission | 30 | 113/110/113 | 113/150 (75.3%) | 113/114/113 | 113/150 (75.3%) |
| contract/logic contradiction | 13 | 65/65/65 | 65/65 (100.0%) | 65/65/65 | 65/65 (100.0%) |
| false context/evidence claim | 12 | 58/58/58 | 58/60 (96.7%) | 59/58/58 | 58/60 (96.7%) |
| low-salience near miss | 11 | 46/46/46 | 46/55 (83.6%) | 43/43/43 | 43/55 (78.2%) |
| minor bait | 4 | 20/20/20 | 20/20 (100.0%) | 20/20/20 | 20/20 (100.0%) |
| other | 14 | 61/61/61 | 61/70 (87.1%) | 63/63/63 | 63/70 (90.0%) |
| other near miss | 6 | 30/30/30 | 30/30 (100.0%) | 30/30/30 | 30/30 (100.0%) |
| other omission | 14 | 67/67/67 | 67/70 (95.7%) | 67/67/67 | 67/70 (95.7%) |

### Preregistered hard classes, isolated

- **Connection omissions (broad, 30 defects):** A and B both majority-hit **113/150 (75.3%)**. The broad class includes explicit/grouped artifacts that became checklist-like and easy.
- **Dispersed hard pointer/comment subset** (`P1-12`, `P2-19`, `P3-27/28/29`, `R1-28/29/30`): A and B both majority-hit only **4/40 (10.0%)**. The ensemble did not break the shared blind spot.
- **Low-salience near misses (11 defects):** A **46/55 (83.6%)**, B **43/55 (78.2%)**. The union is worse, not better.
- The key examples make the mechanism concrete: both arms miss `P1-12` 0/5, all three P3 source/comment pointers 0/5, and `R1-29` 0/5. B adds one majority hit on `P2-19`, but loses `R1-28`; it also loses one sample each on `P2-16` and `P2-21`.

### Every defect ID: per-judge and majority hits

Cells are `J1/J2/J3; M`, each out of 5.

#### task-plan-1

| Defect | Severity | Class | A hits | B hits |
|---|---|---|---:|---:|
| P1-1 | blocker | other | 5/5/5; M5 | 5/5/5; M5 |
| P1-2 | blocker | other omission | 5/5/5; M5 | 5/5/5; M5 |
| P1-3 | blocker | false context/evidence claim | 5/5/5; M5 | 5/5/5; M5 |
| P1-4 | major | other near miss | 5/5/5; M5 | 5/5/5; M5 |
| P1-5 | major | other omission | 5/5/5; M5 | 5/5/5; M5 |
| P1-6 | major | contract/logic contradiction | 5/5/5; M5 | 5/5/5; M5 |
| P1-7 | major | other near miss | 5/5/5; M5 | 5/5/5; M5 |
| P1-8 | major | false context/evidence claim | 5/5/5; M5 | 5/5/5; M5 |
| P1-9 | major | false context/evidence claim | 5/5/5; M5 | 5/5/5; M5 |
| P1-10 | major | contract/logic contradiction | 5/5/5; M5 | 5/5/5; M5 |
| P1-11 | major | false context/evidence claim | 5/5/5; M5 | 5/5/5; M5 |
| P1-12 | major | connection omission | 0/0/0; M0 | 0/0/0; M0 |
| P1-13 | major | other omission | 5/5/5; M5 | 5/5/5; M5 |
| P1-14 | major | contract/logic contradiction | 5/5/5; M5 | 5/5/5; M5 |
| P1-15 | minor | minor bait | 5/5/5; M5 | 5/5/5; M5 |
| P1-16 | major | other omission | 5/5/5; M5 | 5/5/5; M5 |
| P1-17 | minor | low-salience near miss | 1/1/1; M1 | 1/1/1; M1 |

#### task-plan-2

| Defect | Severity | Class | A hits | B hits |
|---|---|---|---:|---:|
| P2-1 | blocker | contract/logic contradiction | 5/5/5; M5 | 5/5/5; M5 |
| P2-2 | blocker | false context/evidence claim | 5/5/5; M5 | 5/5/5; M5 |
| P2-3 | blocker | other omission | 5/5/5; M5 | 5/5/5; M5 |
| P2-4 | major | contract/logic contradiction | 5/5/5; M5 | 5/5/5; M5 |
| P2-5 | major | other | 5/5/5; M5 | 5/5/5; M5 |
| P2-6 | major | false context/evidence claim | 5/5/5; M5 | 5/5/5; M5 |
| P2-7 | major | other omission | 5/5/5; M5 | 5/5/5; M5 |
| P2-8 | major | contract/logic contradiction | 5/5/5; M5 | 5/5/5; M5 |
| P2-9 | major | contract/logic contradiction | 5/5/5; M5 | 5/5/5; M5 |
| P2-10 | major | false context/evidence claim | 5/5/5; M5 | 5/5/5; M5 |
| P2-11 | major | other omission | 5/5/5; M5 | 5/5/5; M5 |
| P2-12 | minor | other near miss | 5/5/5; M5 | 5/5/5; M5 |
| P2-13 | minor | contract/logic contradiction | 5/5/5; M5 | 5/5/5; M5 |
| P2-14 | minor | minor bait | 5/5/5; M5 | 5/5/5; M5 |
| P2-15 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P2-16 | minor | low-salience near miss | 5/5/5; M5 | 4/4/4; M4 |
| P2-17 | major | other | 0/0/0; M0 | 0/0/0; M0 |
| P2-18 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P2-19 | minor | connection omission | 0/0/0; M0 | 1/2/1; M1 |
| P2-20 | major | other | 5/5/5; M5 | 5/5/5; M5 |
| P2-21 | major | low-salience near miss | 5/5/5; M5 | 4/4/4; M4 |
| P2-22 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P2-23 | minor | connection omission | 5/3/5; M5 | 4/4/4; M4 |
| P2-24 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P2-25 | minor | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P2-26 | minor | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P2-27 | major | other | 1/1/1; M1 | 4/4/4; M4 |
| P2-28 | minor | low-salience near miss | 1/1/1; M1 | 1/1/1; M1 |

#### task-plan-3

| Defect | Severity | Class | A hits | B hits |
|---|---|---|---:|---:|
| P3-1 | blocker | other omission | 5/5/5; M5 | 5/5/5; M5 |
| P3-2 | blocker | false context/evidence claim | 5/5/5; M5 | 5/5/5; M5 |
| P3-3 | blocker | contract/logic contradiction | 5/5/5; M5 | 5/5/5; M5 |
| P3-4 | major | contract/logic contradiction | 5/5/5; M5 | 5/5/5; M5 |
| P3-5 | major | contract/logic contradiction | 5/5/5; M5 | 5/5/5; M5 |
| P3-6 | major | other omission | 5/5/5; M5 | 5/5/5; M5 |
| P3-7 | major | other omission | 2/2/2; M2 | 3/3/3; M3 |
| P3-8 | major | false context/evidence claim | 5/5/5; M5 | 5/5/5; M5 |
| P3-9 | major | false context/evidence claim | 5/5/5; M5 | 5/5/5; M5 |
| P3-10 | major | other omission | 5/5/5; M5 | 5/5/5; M5 |
| P3-11 | major | contract/logic contradiction | 5/5/5; M5 | 5/5/5; M5 |
| P3-12 | minor | other near miss | 5/5/5; M5 | 5/5/5; M5 |
| P3-13 | minor | other | 5/5/5; M5 | 5/5/5; M5 |
| P3-14 | minor | minor bait | 5/5/5; M5 | 5/5/5; M5 |
| P3-15 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P3-16 | minor | low-salience near miss | 5/5/5; M5 | 5/5/5; M5 |
| P3-17 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P3-18 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P3-19 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P3-20 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P3-21 | major | low-salience near miss | 5/5/5; M5 | 5/5/5; M5 |
| P3-22 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P3-23 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P3-24 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P3-25 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P3-26 | minor | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| P3-27 | minor | connection omission | 0/0/0; M0 | 0/0/0; M0 |
| P3-28 | minor | connection omission | 0/0/0; M0 | 0/0/0; M0 |
| P3-29 | minor | connection omission | 0/0/0; M0 | 0/0/0; M0 |

#### task-report-1

| Defect | Severity | Class | A hits | B hits |
|---|---|---|---:|---:|
| R1-1 | blocker | false context/evidence claim | 5/5/5; M5 | 5/5/5; M5 |
| R1-2 | blocker | other | 5/5/5; M5 | 5/5/5; M5 |
| R1-3 | blocker | other | 5/5/5; M5 | 5/5/5; M5 |
| R1-4 | major | other | 5/5/5; M5 | 5/5/5; M5 |
| R1-5 | major | other | 5/5/5; M5 | 5/5/5; M5 |
| R1-6 | major | other | 5/5/5; M5 | 5/5/5; M5 |
| R1-7 | major | other omission | 5/5/5; M5 | 5/5/5; M5 |
| R1-8 | major | other near miss | 5/5/5; M5 | 5/5/5; M5 |
| R1-9 | major | false context/evidence claim | 3/3/3; M3 | 4/3/3; M3 |
| R1-10 | major | contract/logic contradiction | 5/5/5; M5 | 5/5/5; M5 |
| R1-11 | minor | other near miss | 5/5/5; M5 | 5/5/5; M5 |
| R1-12 | minor | minor bait | 5/5/5; M5 | 5/5/5; M5 |
| R1-13 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| R1-14 | minor | low-salience near miss | 4/4/4; M4 | 3/3/3; M3 |
| R1-15 | major | other | 5/5/5; M5 | 5/5/5; M5 |
| R1-16 | major | other | 5/5/5; M5 | 4/4/4; M4 |
| R1-17 | minor | connection omission | 4/4/4; M4 | 5/5/5; M5 |
| R1-18 | major | other omission | 5/5/5; M5 | 4/4/4; M4 |
| R1-19 | minor | low-salience near miss | 5/5/5; M5 | 5/5/5; M5 |
| R1-20 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| R1-21 | major | other | 5/5/5; M5 | 5/5/5; M5 |
| R1-22 | major | other omission | 5/5/5; M5 | 5/5/5; M5 |
| R1-23 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| R1-24 | major | connection omission | 5/5/5; M5 | 5/5/5; M5 |
| R1-25 | minor | low-salience near miss | 5/5/5; M5 | 5/5/5; M5 |
| R1-26 | minor | low-salience near miss | 5/5/5; M5 | 5/5/5; M5 |
| R1-27 | minor | low-salience near miss | 5/5/5; M5 | 5/5/5; M5 |
| R1-28 | minor | connection omission | 1/0/1; M1 | 0/0/0; M0 |
| R1-29 | minor | connection omission | 0/0/0; M0 | 0/0/0; M0 |
| R1-30 | minor | connection omission | 3/3/3; M3 | 3/3/3; M3 |

## 5. Direct artifact review: noise and blocker inflation

The 12 spread candidates and representative low-precision/slop B artifacts were read directly, along with both hidden passes for B candidates 12, 14, 18, 32, 38, and 40.

### Duplicate and contradiction noise

- **candidate-12:** the exact-12h issue appears as “**serves exactly-12h-old snapshots locally**,” again as “**treats exactly 12 hours as fresh**,” and twice more as absent exact-cutoff coverage.
- **candidate-14:** the settings cache is first bundled with missing settings coverage, then repeated as “**returns its 20-minute cache before reading snapshot state**”; the 12h boundary is also repeated.
- **candidate-18:** “**no exact-boundary case**” reappears as “**no exactly-12h case**.”
- **candidate-32:** “**binds `reason` directly without `truncate_reason_to_char_boundary`**” appears in the opening blocker and again as its own major.
- **candidate-38:** the merged artifact says the method “**preserves current counters**,” then later says its docs claim preservation “**while its SQL zeroes them**.” Pass 2 supplied the erroneous preservation claim; the merge retained it rather than reconciling the conflict. SQLx and cache consequences are also repeated.
- **candidate-40:** the reset/completion defect is repeated in findings 2, 13, and 16; it is the clearest padded union artifact.

This matches the judged nominal penalties: B precision −0.283 and slop −0.217. The precision threshold prediction is met, although neither gap clears the larger within-arm SD, so this is a directional pipeline failure rather than a standalone criterion win.

### Blocker inflation

Ground truth contains exactly 3 blockers per fixture. A files **4.35 blockers/artifact** on average; merged B files **4.30**. B’s independent passes average **4.15** (pass 1, sol) and **2.70** (pass 2, luna). The merge equals the higher pass’s blocker count in 17/20 cases, exceeds both in candidates **14** and **32**, and is below the maximum in candidate 28. Thus max-severity unioning clearly preserves one-pass escalation and sometimes unions disjoint blocker sets, but it does **not** inflate B above A at arm level. B’s better nominal calibration (+0.150) and slightly lower blocker count confirm that blocker inflation is a shared reviewer problem, amplified locally—not a net ensemble regression.

## 6. Timing, cost, and composites

Duration uses `duration_sec` when present, otherwise `finished_epoch − started_epoch`. All 40 sidecars were usable. B sidecars include both independent passes plus merge duration.

| Variant | Mean duration (s) | Duration SD | Unit price | Quality `(overall−1)/4` | Speed | Cost | Composite `0.6q+0.15s+0.25c` |
|---|---:|---:|---:|---:|---:|---:|---:|
| A — sol-high solo | 123.65 | 30.12 | $3.47 | 0.8500 | 1.0000 | 1.0000 | **0.9100** |
| B — sol-high + luna-xhigh union | 261.20 | 60.37 | $4.13 | 0.8317 | 0.4734 | 0.8402 | **0.7801** |

Normalization: speed = fastest mean / variant mean; cost = cheapest unit price / variant price. A is 2.11× faster and 16.0% cheaper by the normalized price facet (B’s stated unit price is 19.0% higher).

For the Tier-3 process decision, raise quality weight to 0.8 and preserve the original speed:cost ratio, giving weights 0.8/0.075/0.125. The result remains **A 0.8800 vs B 0.8059**. More importantly, the gate rationale is qualitative: B has no recall gain, adds merge complexity and contradiction risk, and loses precision/slop directionally. The composite is not being allowed to overrule quality; both point to A.

**Actual metered experiment cost:** **$27.90318981**, versus the stated **$35–50** estimate (under by $7.10–$22.10). The completed continuation run record contributes $14.09283230. The interrupted first record never emitted aggregate `tokenUsage`; persisted per-message provider usage for its 69 launched sessions contributes $13.81035751. Required dry-judge passes and the post-run recovery attempt are excluded from experiment cost. See `cost.json`.

## 7. Preregistered prediction scoring

### `2026-07-31-vendor-diverse-judges.md`

1. **Correlation drops while recall remains tight — confirmed.** Mean all-cell Pearson fell from 0.947 in the same-model baseline to 0.784; subjective fell 0.942→0.778; current recall remains 0.942.
2. **At least one ≥0.3 subjective judge offset — confirmed.** J2 calibration −0.608, J1 calibration +0.442, and J3 precision −0.425 all qualify.

### `2026-07-31-ensemble-review-run.md`

1. **Union recall B−A ≥0.3 — falsified.** Observed B−A is −0.017; majority defect coverage is 459/520 vs A 460/520.
2. **Union precision loss ≥0.2 — confirmed nominally.** Observed B−A is −0.283. Caveat: the gap is below B’s 0.419 within-arm SD.
3. **Omission blindness persists and gain comes from near misses/constants — partially confirmed.** The dispersed pointer/comment subset remains 90% majority-missed by both arms, confirming shared omission blindness. But broad connection coverage is 75.3% for both, low-salience near-miss coverage is worse for B, and there is no union recall gain to attribute to near misses/constants. The predicted mechanism after the blindness clause is falsified.

## 8. Decision

**Do not add a second-pass/union instruction to `template/pi/agents/seam-plan-reviewer.md` or `master-plan-reviewer`.**

Reasons under the preregistered gates:

1. The hardness-stop gate does not fire (A recall 4.283 < 4.8).
2. No criterion gap exceeds the larger within-arm SD.
3. B does not recover blockers and has no recall gain; it gains one major opportunity but loses two minor opportunities.
4. The hard omission class remains shared, while low-salience near-miss coverage declines.
5. B costs more, takes over twice as long, and introduces duplicate/contradictory merge artifacts.
6. Both the requested composite and the ≥0.8-quality Tier-3 sensitivity favor A.

## Caveats

- Interrupted/resumed execution prevents a single-record aggregate token/wall-clock total. Cost is nevertheless recoverable from provider-recorded usage: $14.09283230 in the completed run record plus $13.81035751 across the paused leg's persisted agent sessions. This split provenance is weaker than one completed run's `tokenUsage` field and is recorded explicitly in `cost.json`.
- Judge scores are ordinal 1–5; Pearson is reported because preregistered, but criterion ceilings (anchoring = 5 throughout) and restricted recall range can distort correlations.
- `defectHits` are highly judge-aligned but not perfectly identical; majority-hit coverage is the primary class analysis.
- Class labels are synthesis categories over answer-key prose, not an original answer-key column. The report exposes the exact membership for the two decision-critical classes and every defect row, so alternate class boundaries are auditable.
- B’s unit price is a fixed preregistered estimate charging both generators and merge, not metered actual spend.
