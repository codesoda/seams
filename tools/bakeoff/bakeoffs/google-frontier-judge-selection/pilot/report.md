# Phase A report: Google frontier judge calibration

**Decision:** select **`openrouter/google/gemini-3.1-pro-preview`** as the provisional operational third frontier judge and proceed to Phase B. This is a five-artifact calibration, not a broad superiority claim.

## Execution and identity

Each exact model produced exactly five judgments: `candidate-1` in the dry run and candidates 12, 21, 38, and 39 in the remaining run. Runs: `msa9wtla-nji5tv` (dry) and `msa9zo9p-vvgla2` (remaining). There were zero retries or failures.

Persisted sessions prove one `model_change` to provider `openrouter`, the exact requested `google/...` ID, and `thinking: high`; assistant records carry the same provider/model. No fallback or alias was observed. Every structured result parsed and contained all criteria and all required defect rows.

| Exact model | Accuracy | Precision | Recall | F1 | Blocker recall | Omission F1 | Pilot cost | Dry + remaining latency |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| gemini-3.1-pro-preview | **0.9851** | 0.9832 | **1.0000** | **0.9915** | 1.0000 | **0.9882** | $0.779811 | 86.1s + 178.1s |
| gemini-3.5-flash | 0.9776 | 0.9831 | 0.9915 | 0.9872 | 1.0000 | 0.9762 | $0.882951 | 81.6s + 151.7s |
| gemini-3.6-flash | 0.9776 | 0.9750 | **1.0000** | 0.9873 | 1.0000 | **0.9882** | **$0.648265** | **52.7s + 114.9s** |

The authoritative 134-cell manual matrix is in `adjudication.json`. It was fixed before ranking. All models caught every blocker. Errors:

- 3.1: two strictness false positives (`candidate-38/R1-9`, `candidate-39/R1-28`), no false negatives.
- 3.5: the same two false positives plus a unique false negative on explicit `P2-22` schema coverage.
- 3.6: three false positives—the shared two plus `candidate-39/R1-9`—and no false negatives.

## Score behavior and direct audit

Against the mean of valid J1/J2, 3.1's overall offset is −0.04; 3.5 and 3.6 are +0.44 and +0.48. The flash models are each +0.6 on precision and +1.5 on severity calibration. Five-candidate overall-rank Spearman versus J1/J2 is 0.516/0.344 for 3.1 and −0.395/−0.395 for each flash model; the flash scores are heavily ceiling-compressed.

Every >=2-point score spread was read directly (eight cells; full list in `analysis.json`). The important findings are:

- 3.1 over-deducted candidate 1 precision to 3: the cargo-doc finding is defensible and the front-matter contradiction is distinct. This was isolated, not recurring.
- 3.5 internally contradicted its own candidate-21 table: 25 hits earn recall 4, but its note says 24 and score says 3.
- 3.5/3.6 repeatedly gave perfect precision/calibration despite duplicate findings and severity promotions.
- **All three Gemini models mishandled candidate 38's direct contradiction**, assigning precision 5 despite “preserves current counters” conflicting with SQL that zeroes them. 3.1 at least deducted slop; this shared miss is the main caveat.
- No hallucinated note anchor was found.

## Registered selection gate

1. **Blockers:** tie; no blocker miss.
2. **Manual accuracy/F1:** 3.1 wins (0.9851/0.9915). Omission recall ties 3.6 at 1.0.
3. **Unsupported deductions:** 3.1 has one isolated over-deduction, not a recurring pattern; the flash models recur in unsupported leniency.
4. **Execution:** all pass exact identity/schema stability.
5. **Cost/latency:** not reached because quality was not tied. 3.6 is nevertheless clearly cheapest and fastest.

The result is credible enough for a provisional panel choice: 3.1 is closest to the valid judges, has the best strict manual hit classification, and has no blocker or omission recall loss. The five-sample size and shared contradiction miss prohibit a broader quality claim.

## Prediction status after Phase A

1. 3.6 beats 3.1 on schema reliability and latency: **partial**—schema reliability tied; latency favored 3.6.
2. 3.6 matches/exceeds 3.1 F1 without blocker loss: **falsified on F1**, blocker recall tied.
3. 3.5 does not beat 3.6: **confirmed** under the gate.
4. DeepSWE gap shrinks on judging: **confirmed directionally**; quality differences are tiny and reverse 3.6 vs 3.1.

Proceed with one fresh 40-candidate 3.1 Pro Preview pass. Do not reuse pilot judgments.
