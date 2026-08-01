# Google frontier judge selection and ensemble repair

## Final decisions

1. **Select `openrouter/google/gemini-3.1-pro-preview`** as the third default frontier judge. This is a provisional operational choice from five fixed artifacts, not a broad quality claim.
2. **Keep sol-high solo for review.** The ensemble-review decision survives replacement of duplicate-Sol evidence with genuine Gemini judging.
3. Gemini remains authorized only for frontier judging unless the user explicitly approves another use.

## Phase A: exactly five judgments per model

Runs `msa9wtla-nji5tv` and `msa9zo9p-vvgla2` produced exactly five fixed judgments for each exact model. Candidate 1 was the dry pass and counted toward five; candidates 12, 21, 38, and 39 formed the remaining pass. Every persisted session proves provider `openrouter`, exact requested `google/...` model ID, high thinking, no fallback, parsed structured output, and complete criterion/defect rows. Zero retries or failures occurred.

| Model | Accuracy | Precision | Recall | F1 | Blocker recall | Omission F1 | Pilot cost |
|---|---:|---:|---:|---:|---:|---:|---:|
| Gemini 3.1 Pro Preview | **0.9851** | 0.9832 | **1.0000** | **0.9915** | 1.0000 | **0.9882** | $0.779811 |
| Gemini 3.5 Flash | 0.9776 | 0.9831 | 0.9915 | 0.9872 | 1.0000 | 0.9762 | $0.882951 |
| Gemini 3.6 Flash | 0.9776 | 0.9750 | **1.0000** | 0.9873 | 1.0000 | **0.9882** | **$0.648265** |

The manual 134-cell matrix is `pilot/adjudication.json`. 3.1 had two strictness false positives and no false negatives; 3.5 uniquely missed explicit P2-22 schema coverage; 3.6 added one more false positive. All caught every blocker. 3.1 was closest to valid J1/J2 (overall offset −0.04 versus +0.44/+0.48 for the flash models). 3.5 also produced an internal candidate-21 arithmetic/rubric error.

All eight pilot score spreads >=2 were read directly. The flash models recur in unsupported precision/severity leniency. 3.1 had one isolated over-harsh candidate-1 precision deduction. All three failed to penalize candidate 38's direct preserve-counters/SQL-zeroes contradiction; this remains the main selection caveat.

**Gate result:** blocker gate tied; 3.1 wins registered accuracy/F1; omission recall ties 3.6; no recurring fabricated anchors; exact execution/schema passed. Cost/latency was not reached because quality was not tied, although 3.6 was fastest and cheapest.

## Phase B: genuine Gemini repair

The original `ensemble-review` judge 3 was invalid: requested `google/gemini-3-pro`, actual persisted identity `openai-codex/gpt-5.6-sol`, session `019fbb6b-4651-7e16-9a5a-d654b88cbdfd`, cost $1.956983. It is preserved and excluded.

The valid replacement is session `019fbd8b-ab3e-7ccf-99ac-cdb95db27f18`: provider `openrouter`, exact model `google/gemini-3.1-pro-preview`, high thinking, no fallback. It judged all 40 frozen artifacts in one fresh no-tools completion. A same-session continuation supplied the sole omitted candidate-36/R1-30 row. Five failed/invalid full-output attempts are preserved, excluded, and charged in `cost.json`.

### Corrected ensemble results

| Criterion | A solo mean (SD) | B union mean (SD) | B−A | Win? |
|---|---:|---:|---:|:---:|
| defect_recall | 4.267 (0.568) | 4.267 (0.441) | 0.000 | no |
| precision | 4.883 (0.224) | 4.617 (0.436) | −0.267 | no |
| severity_calibration | 3.533 (0.523) | 3.633 (0.494) | +0.100 | no |
| anchoring | 5.000 (0.000) | 5.000 (0.000) | 0.000 | tie |
| slop | 4.717 (0.196) | 4.500 (0.296) | −0.217 | no |
| overall | 4.480 (0.107) | 4.403 (0.139) | −0.077 | no |

No gap exceeds the larger within-arm SD. A recall remains below the 4.8 hardness hold. Majority defect coverage is **459/520 (88.27%) for both arms**. Every blocker is hit by every judge (60/60 per arm); no Gemini-unique blocker hit/miss exists. The hard pointer subset is 3/40 A versus 4/40 B, while low-salience near misses remain worse for B, 46/55 versus 43/55.

Corrected pairwise correlations are 0.830 Anthropic–OpenAI, 0.310 Anthropic–Gemini, and 0.313 OpenAI–Gemini across all cells; recall correlations remain 0.913/0.950/0.867. Genuine Gemini therefore supplies materially more independent subjective signal.

All 35 corrected spreads >=2 were read directly. Gemini is systematically lenient on severity and misses precision penalties on candidates 38 and 40; J2 is systematically strict on severity. The bias affects both arms and does not change any gate. Registered composite: **A 0.9220 vs B 0.7916**. Tier-3 sensitivity: **A 0.8960 vs B 0.8212**. The corrected report is `../ensemble-review/results/report.md`; exact metrics are `full/recomputed-metrics.json`.

## Prediction scoring

1. **3.6 beats 3.1 on schema reliability and latency:** partial. Pilot schema reliability tied; 3.6 latency was better. Full-scale 3.1 output reliability was poor and required retries.
2. **3.6 matches/exceeds 3.1 F1 without blocker loss:** falsified on F1 (0.9873 < 0.9915); blocker recall tied.
3. **3.5 does not beat 3.6:** confirmed under the gate.
4. **DeepSWE's large 3.6-vs-3.1 gap shrinks on static judging:** confirmed and directionally reversed; differences were tiny.
5. **Genuine Gemini lowers correlation without reversing the ensemble decision:** confirmed. Correlation fell sharply and sol-high solo still wins.

## Cost

Estimate: $8–25 total Gemini spend. Valid pilot + full evidence cost **$3.18425885**. Including five transparently excluded full-output attempts, actual Gemini spend is **$8.00793485**. Per model: 3.1 **$6.4767188**, 3.5 **$0.8829513**, 3.6 **$0.64826475**. The prior invalid Sol judge cost $1.956983 and is not Gemini spend.

## Caveats

- Five pilot artifacts support only a provisional panel pin.
- Full-scale structured-output reliability was materially worse than the pilot suggested.
- Gemini's severity scores are ceiling-heavy; use it as one independent panel vote, not sole authority.
- The valid full pass used a same-session continuation for one omitted defect row; all other 1,039 rows and all scores came from the initial completion.
