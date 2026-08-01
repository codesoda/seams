# Scout-Model Bake-off — Synthesis Report

> **Correction (2026-08-01):** Luna-versus-Haiku model evidence is narrowed to an unproven common/default effort; Luna low/xhigh effort-cliff and low-pin claims are unsupported. Rerun: `../../../tasks/2026-08-01-rerun-scout-low.md`. See `../../../audits/2026-08-01-thinking-passthrough-impact.md`.

Blind A/B/C bake-off for support-scout repo-lookup tasks (3 tasks × 5 samples × 3 variants = 45 candidates, 3 judges, ground-truth answer key).

| Variant | Label | Role |
|---|---|---|
| A | haiku-4-5 low | incumbent |
| B | luna xhigh | viable-effort challenger |
| C | luna low | effort-cliff probe |

## 1. Per-variant mean scores (across 3 judges × 15 samples)

| Variant | recall | precision | anchoring | slop | **overall** | sample SD | min–max |
|---|---|---|---|---|---|---|---|
| A (haiku-low) | 5.00 | 4.867 | 4.733 | 4.889 | **4.872** | 0.160 | 4.50–5.00 |
| B (luna-xhigh) | 5.00 | 5.000 | 4.956 | 5.000 | **4.989** | 0.029 | 4.92–5.00 |
| C (luna-low) | 5.00 | 5.000 | 4.956 | 5.000 | **4.989** | 0.029 | 4.92–5.00 |

All variants scored perfect recall on every sample — every key item (definitions, call sites, yes/no verdicts, extrema) was found by all three models on all 45 runs. Differentiation came entirely from precision (misquoted evidence lines), anchoring (missing search/completeness claims, incomplete listings under exhaustiveness claims), and slop (narrative padding).

**A's deductions concentrated in 7 of 15 samples:** c37/c43 (misquoted slot line 896, flagged by all 3 judges), c19 (missing Q2 search claim + narration, all 3 judges), c22/c25 (Q2 missing search claims), c7 (answer-presupposing search pattern), c28 (title + narration).
**B's deductions:** 2 single-judge anchoring dings (c5 vague handler label, c41 omitted non-key match).
**C's deductions:** 2 single-judge anchoring dings (c36, c42 — omitted non-key matches under completeness claims).

## 2. Judge disagreements (≥2 points on same candidate/criterion)

**None.** Maximum inter-judge spread on any candidate/criterion was 1 point (e.g., c5 anchoring 5/4/5, c37 anchoring 5/5/4). Judge agreement was high; all substantive deductions (c19, c22, c25, c37, c43) were flagged by at least 2 of 3 judges.

## 3. Exemplar passages

**Variant A — bottom-scored (c19, 4.50): narrative padding and unanchored claims**

> "All three are one-line functions that resolve `artifact_dir` and print a path to a `records/*.jsonl` file."
> "Both files live in `.seams/` at the checkout root, outside `records/`."

Correct content, but interpretive narration the task didn't ask for, and Q2 carries no re-runnable search claim.

**Variant A — c37 (4.67): evidence misquote**

> "tests/seams-record-scenarios.sh:5 — # \`seams record\` + the append-only records ledger…"

Fine here, but the same report quotes slot line 896 as a duplicate of line 895's `cmd_record` text instead of the actual `) >/dev/null || fail ...` guard — the only fabricated-evidence class of error in the whole bake-off, and it appeared twice (c37, c43), both variant A.

**Variant B — top-scored (c29, 5.00): terse, regex-anchored**

> "`bin/seams.sh:1112` — `records_ledger()` resolves `artifact_dir` and prints `records/ledger.jsonl`.
> Completeness: searched `^[[:space:]]*[[:alnum:]_]+_ledger[[:space:]]*\(\)` definitions…"

Judges called it "the barest report of the group" — every answer carries an exact re-runnable regex.

**Variant C — top-scored (c33, c3, 5.00): compact with verified evidence**

> "`tests/seams-slot-scenarios.sh` — yes: `tests/seams-slot-scenarios.sh:835` — `scenario_evidence_snapshot_pinning_and_cmd_record_guard() {`"
> "`bin/seams.sh:3578` — `uf="$(usage_ledger "$root")"`" *(the different-variable call site A models sometimes gloss over)*
> "Completeness: searched every listed script with `grep -nE 'seams record|cmd_record' tests/*.sh`; the five no entries had zero matches."

One verified representative match per file, exact quotes, explicit completeness claims — the compact ideal for a scout.

## 4. Good/fast/cheap composite

All 45 timing sidecars were present and valid — **no candidates skipped**.

Weights: quality 0.5, speed 0.3, cost 0.2. Normalization: quality = (overall − 1)/4; speed = fastestMeanDuration / variantMeanDuration; cost = cheapestUnitPrice / variantUnitPrice.

| Variant | mean duration (s) | unit price ($) | quality | speed | cost | **composite** |
|---|---|---|---|---|---|---|
| A (haiku-low) | 51.0 | 0.02 | 0.9681 | 0.8706 | 0.500 | **0.8452** |
| B (luna-xhigh) | 45.4 | 0.12 | 0.9972 | 0.9780 | 0.083 | **0.8087** |
| C (luna-low) | 44.4 | 0.01 | 0.9972 | 1.0000 | 1.000 | **0.9986** |

## 5. Verdict

**Quality-only verdict: B and C tie exactly (4.989 each), both ahead of A (4.872).** The effort cliff never materialized — luna at low effort matched luna at xhigh on every criterion, with an identical deduction profile (2 single-judge anchoring dings each) and identical sample SD (0.029). The incumbent A trailed on precision (two misquoted evidence lines — the only fabricated-quote errors in the bake-off), anchoring (repeated missing search claims), and slop.

**Margin vs. variance:** The B/C-over-A quality gap (0.117) is *smaller* than A's within-variant SD (0.160), so on overall mean alone it is not a clean statistical separation. However, the gap is directionally consistent: A never outscored B or C on any sample, A's floor (4.50) sits well below B/C's floor (4.92), and A's error class (misquoted evidence) is qualitatively worse for a scout than B/C's (omitted non-key matches). B/C's tiny SD (0.029) means their advantage is stable; A's variance is the problem, not noise masking parity.

**Weighted composite verdict: C (luna-low) wins decisively at 0.9986** — best quality (tied), fastest mean duration (44.4s), and cheapest unit price ($0.01) leave it near the theoretical max. B is dragged to last place (0.8087) by its 12× cost multiple despite tied quality; A lands mid-pack (0.8452).

**The two verdicts do not disagree on the winner-if-forced:** quality-only is a B/C tie and the composite breaks that tie hard toward C. **Recommendation: switch support-scout lookups from haiku-4-5 low to luna low** — equal-or-better quality at half the incumbent's price, ~13% faster, and 12× cheaper than the xhigh challenger, which buys nothing here.

### Caveats
- Ceiling effect: recall was 5.0 across the board — these tasks did not stress recall; harder lookups could separate variants differently.
- Quality gap (A vs B/C) is within A's sample variance; treat "A is worse" as directionally supported, not statistically proven at n=15.
- Single-repo, single-task-family benchmark (grep-style lookups in bin/seams.sh and tests/); generalization to other repos/languages unverified.
- Durations are wall-clock epoch deltas at 1s resolution; per-call token costs were approximated by fixed unit prices, not measured usage.
- Judges scored against a ground-truth key, but two of A's deductions (c7 answer-presupposing pattern) reflect judge interpretation of "re-runnable" that reasonable graders could differ on by 1 point.
