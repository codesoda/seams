# Corrected bake-off report: ensemble-review

> **Correction (2026-08-01):** Corrected judge identity remains valid, but candidate/pipeline efforts were not persisted by the pre-fix workflow. The solo-versus-union result is narrowed to actual/common effort and does not validate high/xhigh/low pins. See `../../../audits/2026-08-01-thinking-passthrough-impact.md`.

**Correction (2026-08-01):** the original run requested `google/gemini-3-pro`, but persisted session `019fbb6b-4651-7e16-9a5a-d654b88cbdfd` proves that judge 3 actually executed `openai-codex/gpt-5.6-sol`. The original synthesis therefore used Anthropic plus two OpenAI judges, not three vendors. That invalid third-judge file remains preserved as `judges/judge-3-invalid-requested-gemini-actual-sol.json` (and unchanged at its historical `judge-3.json` path). This corrected report replaces it with a fresh, exact-identity `openrouter/google/gemini-3.1-pro-preview` pass at `judges/judge-3-gemini-3.1-pro-preview.json`.

**Corrected verdict: no. Keep the single sol-high reviewer.** The decision survives genuine three-vendor judging. Corrected recall ties at **4.267**; B remains directionally worse on precision (**−0.267**), slop (**−0.217**), and overall (**−0.077**), is 2.11× slower, and costs 19% more per artifact. No criterion gap exceeds the larger within-arm artifact SD. The registered composite favors A **0.9220 vs 0.7916**; the Tier-3 quality sensitivity favors A **0.8960 vs 0.8212**.

## Valid evidence and provenance

- Frozen inputs: 40 artifacts, mapping, rubric, key, valid J1/J2, timings, and unit prices are unchanged.
- Valid judges: `anthropic/claude-opus-5`, `openai-codex/gpt-5.6-sol`, `openrouter/google/gemini-3.1-pro-preview`.
- Gemini selection: five fixed judgments per model selected 3.1 Pro Preview under the preregistered gate; see `../google-frontier-judge-selection/results/report.md`.
- Valid Gemini full pass: CLI session `019fbd8b-ab3e-7ccf-99ac-cdb95db27f18`, provider `openrouter`, exact model `google/gemini-3.1-pro-preview`, high thinking, $0.873232. It judged all 40 attachments in one fresh no-tools completion. A same-session continuation supplied one accidentally omitted `candidate-36/R1-30` row; no other judgment changed.
- Full recomputation: `../google-frontier-judge-selection/full/recomputed-metrics.json` and reproducible script `recompute_metrics.py`.

## Corrected quality means, variance, and gates

SD is sample SD of 20 artifact means after averaging the three valid judges.

| Criterion | A mean | A SD | B mean | B SD | B−A | Gap > larger SD? |
|---|---:|---:|---:|---:|---:|:---:|
| defect_recall | 4.267 | 0.568 | 4.267 | 0.441 | 0.000 | no |
| precision | 4.883 | 0.224 | 4.617 | 0.436 | −0.267 | no |
| severity_calibration | 3.533 | 0.523 | 3.633 | 0.494 | +0.100 | no |
| anchoring | 5.000 | 0.000 | 5.000 | 0.000 | 0.000 | tie |
| slop | 4.717 | 0.196 | 4.500 | 0.296 | −0.217 | no |
| overall | 4.480 | 0.107 | 4.403 | 0.139 | −0.077 | no |

Matched B−A results: recall 0.000 (paired SD 0.375; 3/15/2 B/tie/A), precision −0.267 (0.441; 2/9/9), calibration +0.100 (0.344; 8/7/5), anchoring 0, slop −0.217 (0.292; 0/12/8), overall −0.077 (0.191; 6/2/12).

**Hardness gate:** A recall 4.267 remains below the ≥4.8 hold threshold. **Criterion gate:** no gap exceeds the larger SD. Frozen artifact blocker counts remain 4.35 A / 4.30 B.

Task-level corrected means:

| Task | Arm | recall | precision | calibration | anchoring | slop | overall |
|---|:---:|---:|---:|---:|---:|---:|---:|
| plan-1 | A | 5.000 | 4.933 | 2.800 | 5.000 | 4.667 | 4.480 |
| plan-1 | B | 5.000 | 4.933 | 2.933 | 5.000 | 4.667 | 4.507 |
| plan-2 | A | 3.933 | 4.733 | 3.533 | 5.000 | 5.000 | 4.440 |
| plan-2 | B | 4.067 | 4.400 | 3.600 | 5.000 | 4.667 | 4.347 |
| plan-3 | A | 4.000 | 4.867 | 3.933 | 5.000 | 4.533 | 4.467 |
| plan-3 | B | 4.000 | 4.800 | 4.000 | 5.000 | 4.467 | 4.453 |
| report-1 | A | 4.133 | 5.000 | 3.867 | 5.000 | 4.667 | 4.533 |
| report-1 | B | 4.000 | 4.333 | 4.000 | 5.000 | 4.200 | 4.307 |

## Corrected defect aggregation

- A per-judge hits: **460/457/456 of 520**; majority **459/520 (88.27%)**.
- B per-judge hits: **460/460/458 of 520**; majority **459/520 (88.27%)**.
- Blockers: **60/60 per arm**, hit by every valid judge. There are no Gemini-unique blocker hits or misses.
- Majors: A 291/310 (93.87%), B 292/310 (94.19%).
- Minors: A 108/150 (72.0%), B 107/150 (71.33%).

| Defect class | A majority | B majority |
|---|---:|---:|
| connection omission | 112/150 | 113/150 |
| contract/logic contradiction | 65/65 | 65/65 |
| false context/evidence claim | 58/60 | 58/60 |
| low-salience near miss | 46/55 | 43/55 |
| minor bait | 20/20 | 20/20 |
| other | 61/70 | 63/70 |
| other near miss | 30/30 | 30/30 |
| other omission | 67/70 | 67/70 |

The dispersed pointer/comment subset is now **3/40 A vs 4/40 B**, rather than the invalid synthesis's 4/40 tie. That one minor-class opportunity does not change any blocker, criterion, or process gate. The union still loses three low-salience near-miss opportunities and has no total recall gain.

## Corrected judge independence and disagreement

Judge offsets from the valid three-judge grand mean (recall / precision / calibration / anchoring / slop / overall):

- J1 Anthropic: `+0.008 / −0.025 / +0.067 / 0 / +0.267 / +0.063`
- J2 OpenAI: `+0.008 / −0.100 / −0.983 / 0 / +0.092 / −0.197`
- J3 Gemini: `−0.017 / +0.125 / +0.917 / 0 / −0.358 / +0.133`

| Pair | all cells | recall | subjective |
|---|---:|---:|---:|
| Anthropic–OpenAI | 0.830 | 0.913 | 0.846 |
| Anthropic–Gemini | 0.310 | 0.950 | 0.173 |
| OpenAI–Gemini | 0.313 | 0.867 | 0.277 |

Replacing duplicate Sol materially lowers correlation while key-anchored recall remains tight, confirming the preregistered independence prediction. Gemini is systematically lenient on severity and stricter on slop.

There are **35 score cells with spread ≥2**: 33 severity cells plus candidate-38 and candidate-40 precision. Every cell was read directly. P1's 2/3/4 patterns reflect severity philosophy. Across P2/P3/R1, Gemini's repeated 5 is too lenient where reviews promote keyed majors/minors or bundle severities; J2's repeated 2–3 is often harsh. Candidate 38's direct “preserves current counters” versus SQL-zeroes contradiction and duplicate bundles justify a precision deduction; candidate 40 repeats reset/completion findings. Gemini's precision 5 on both is too lenient. These biases affect both arms and cannot reverse the decision: corrected A still leads precision, slop, overall, both composites, speed, and cost. The exact 35-cell inventory is in `recomputed-metrics.json`.

## Economics and corrected decision

| Arm | Quality | Speed | Cost | Registered composite | Tier-3 composite |
|---|---:|---:|---:|---:|---:|
| A | 0.8700 | 1.0000 | 1.0000 | **0.9220** | **0.8960** |
| B | 0.8508 | 0.4734 | 0.8402 | **0.7916** | **0.8212** |

A remains 123.65s versus B 261.20s and $3.47 versus $4.13 per artifact. **Keep sol-high solo; do not add a union gate.** The corrected evidence changes several means, defect cells, offsets, and correlations, but the original process decision survives.

## Caveats

- The selected Gemini model required several transparently preserved invalid/aborted full-output attempts before a valid no-tools completion; these are excluded from metrics but included in total spend.
- Gemini's full-run subjective scores are ceiling-heavy on severity and fail to penalize candidate 38's direct contradiction. It is a useful independent third vote, not an oracle.
- Five pilot artifacts justify only a provisional operational panel choice.
- Pearson on ordinal, ceiling-compressed scores is descriptive.
