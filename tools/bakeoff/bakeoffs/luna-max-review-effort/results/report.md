# Luna review-effort bake-off — xhigh (A) vs max (B)

Date: 2026-08-02
Bake-off: `luna-max-review-effort` (reasoning-effort-only A/B)
Model (both arms): `openai-codex/gpt-5.6-luna` · A=`xhigh`, B=`max` · unit price $0.61/Mtok (identical)
Briefings: byte-identical (sha `2541d507…`), frozen inputs recorded in `frozen-inputs.sha256`.

## Decision

**Do not promote Luna `max`. The report-reviewer pin stays `xhigh`.** Under the
integrity-corrected scoring, `max` produces a modest recall lift and an
essentially flat quality change, but **every gain sits inside the larger
within-cell standard deviation**, blocker recall does not improve (marginally
lower), and precision regresses. The pre-registered promotion gate is therefore
**not cleared**.

Because the plan-gate condition ("`max` materially improves omission-class
recall or overall quality without a new precision/hallucination failure mode")
is **not met**, the downstream **`luna-max-vs-sol-plan-review` is not warranted**.
The `max→high` harness blocker that stopped run 1 is resolved and the registered
gate was actually evaluated this run, so that task is no longer *blocked on
evidence* — it is closable as **not warranted** (no quality justification to
spend on a sol head-to-head).

## Effort identity (gate 1 — passed)

Dry-pass identity run `msanxrga-3rbae9` proves the workflow forwards effort
unchanged to the child agents:

| role | requested | persisted `PI_REASONING_LEVEL` |
|---|---|---|
| candidate A | `openai-codex/gpt-5.6-luna` `xhigh` | `xhigh` ✅ |
| candidate B | `openai-codex/gpt-5.6-luna` `max` | `max` ✅ |
| judge opus | `anthropic/claude-opus-4-8` `high` | `high` ✅ |
| judge sol | `openai-codex/gpt-5.6-sol` `high` | `high` ✅ |
| judge gemini | `openrouter/google/gemini-3.1-pro-preview` `high` | `high` ✅ |

This resolves run 1's silent `max→high` conversion. Effective effort for the A/B
contrast is genuinely `xhigh` vs `max` (one variable).

## Evidence integrity flag (material)

Judge-3 (gemini) completed at **04:17:47**, but candidates **28, 30, 37, 38, 40**
were (re)generated at **04:33–04:36** by the resume/repair runs. Judge-3 scored
the *pre-regeneration stubs* for those five cells — all-`1` criteria with notes
like "sole finding is an invented artifact-availability complaint / report
unavailable". Judges 1 (04:46) and 2 (04:41) scored the final artifacts and gave
normal marks (criteria-sum ≈ 20–22 vs judge-3's 6–8).

Handling: **no candidate is excluded** — all 40 final artifacts are valid
(`REQUEST_CHANGES`, 4.0–6.4 KB) and each is scored by **≥2 valid judges**.
Judge-3 is dropped only for those 5 (candidate, judge-3) cells. Four of the five
stale cells are B(`max`) (28, 30, 38, 40) plus one A (37), so the naive all-3
aggregate **artificially depresses `max`**. All headline numbers below are the
**corrected** figures; the naive figures are shown for contrast.

## Headline results

### Corrected (judge-3 dropped on the 5 stale cells) — primary

| metric | A `xhigh` (mean ± SD) | B `max` (mean ± SD) | B−A | larger within-cell SD |
|---|---|---|---|---|
| Overall quality (1–5) | 4.035 ± 0.161 | 4.132 ± 0.223 | **+0.097** | 0.223 |
| Defect-recall score (1–5) | 3.167 ± 0.367 | 3.767 ± 0.634 | **+0.600** | 0.634 |
| Empirical coverage (hits/N) | 0.9245 ± 0.020 | 0.9401 ± 0.021 | +0.016 | 0.021 |
| Non-blocker coverage | 0.916 | 0.934 | +0.017 | — |
| Blocker recall | 0.967 ± 0.103 | 0.958 ± 0.131 | **−0.008** | 0.131 |
| Precision (1–5) | 4.475 | 4.333 | **−0.142** | — |
| Severity calibration | 2.633 | 2.717 | +0.084 | — |
| Anchoring | 4.900 | 4.933 | +0.033 | — |
| Slop (higher=less slop) | 5.000 | 4.908 | −0.092 | — |
| Gen tokens (mean) | 131,913 | 143,911 | +9.1% | — |
| Duration (mean) | 137.2 s | 211.1 s | **+53.9%** | — |
| Gen cost (mean, $0.61/Mtok) | $0.0805 | $0.0878 | +9.1% | — |

### Naive (all 3 judges, uncorrected — for contrast)

| metric | A `xhigh` | B `max` |
|---|---|---|
| Overall quality | 3.983 ± 0.225 | 3.957 ± 0.419 |
| Defect-recall score | 3.133 ± 0.410 | 3.567 ± 0.676 |
| Coverage | 0.9264 | 0.9448 |
| Blocker recall | 0.967 | 0.967 |

The stale judge-3 scores flip the naive quality comparison to ~tie/A-favored;
correcting them restores a small B edge — still within noise.

## Decision gate (gate 2 — not cleared)

Registered rule: *promote `max` only if (a) no blocker-recall regression, (b)
quality improvement exceeds spread **or** repairs a categorical recurring
`xhigh` failure, and (c) cost/latency acceptable.*

| test | corrected value | verdict |
|---|---|---|
| Recall gain > larger within-cell SD | +0.600 vs 0.634 | **FAIL** (within noise) |
| Quality gain > spread | +0.097 vs 0.223 | **FAIL** (within noise) |
| Categorical `xhigh` failure repaired | none — blocker recall already ~0.97 both arms | **No** |
| Blocker recall regression | −0.008 (within SD 0.131) | tied, not an improvement |
| New precision/hallucination failure mode | precision −0.142 (mild, `max` over-files) | **Adverse** |
| Cost/latency acceptable | +9% tokens/cost, **+54% latency** | costlier |

`max` fails every promotion criterion: gains are within within-cell spread, no
recurring failure is repaired, precision degrades, and latency is materially
worse. → **Keep `xhigh`.**

## Quality-weighted composite

Weights: quality 0.8, speed 0.1, cost 0.1. With only two pooled cells, min-max
normalization is **degenerate** (winner-take-all per axis), so it should not be
read as a real margin:

- Corrected: A = 0.20, B = 0.80 (quality→B; speed & cost→A).
- Naive: A = 1.00, B = 0.00.

Honest reading: the 0.8 quality weight nominally points to `max`, **but the
quality difference is inside one within-cell SD**, so it must not flip a pin;
the speed/cost axes (both decisively A) plus the precision regression make
`xhigh` the defensible pin.

## Per-task breakdown (corrected: quality / coverage / blocker recall, A vs B)

| fixture | task | seeded (blk) | quality A/B | coverage A/B | blocker recall A/B |
|---|---|---|---|---|---|
| P1 | task-plan-1 | 17 (3) | 4.147 / 4.173 | 0.941 / 0.941 | 0.87 / 0.93 |
| P2 | task-plan-2 | 28 (3) | 3.893 / 3.973 | 0.929 / 0.940 | 1.00 / 1.00 |
| P3 | task-plan-3 | 29 (3) | 4.000 / 4.300 | 0.917 / 0.938 | 1.00 / 0.90 |
| R1 | task-report-1 | 27 (3) | 4.100 / 4.080 | 0.911 / 0.941 | 1.00 / 1.00 |

`max` leads coverage on 3/4 tasks and quality on 3/4, but the wins are small and
non-monotone (R1 quality favors A; P3 blocker recall favors A).

## Per-class defect coverage

- **Blocker class (defects 1–3):** essentially tied — A 0.967, B 0.958. The only
  repeatedly-missed blocker is **P1 #3** (the multi-hop "record_started zeroes
  first / missing contrast test" gap): missed by A in cand-3 & cand-5 and by B
  in cand-6, plus P3 #3 missed by B in cand-28 (all flagged only by judge-1;
  judges 2–3 credit them). Neither effort level reliably lands this blocker.
- **Non-blocker class (defects 4…N):** `max` +1.7 pp (0.934 vs 0.916) — the
  source of its small recall edge, i.e. a few extra low-salience/omission-class
  findings, consistent with pre-registered prediction 1 but within spread.

## Judge disagreement (criteria-sum spread ≥ 2)

25 cells reach spread ≥ 2. **20 are ordinary spread 2–4** (routine
severity/recall calibration differences). **5 are the stale judge-3 cells**
(28, 30, 37, 38, 40) with spread 12–16 — a data-integrity artifact, not genuine
disagreement, and handled by exclusion above. Excluding those, the largest
genuine disagreements are cand-9 (A, spread 3), cand-18 (B, 3), cand-31 (A, 3),
cand-34 (B, 4).

Judge mean criteria-sum (offset): judge-1 opus **21.00**, judge-2 sol **20.02**,
judge-3 gemini **20.14** (valid cells) / 18.52 (uncorrected, dragged by stale
cells). Opus is the most generous, sol the strictest; offsets are small and
consistent across both arms, so they do not bias the A/B contrast.

## Pre-registered predictions — scored

1. *`max` improves omission-class / low-salience recall* → **Partially
   confirmed.** Non-blocker coverage +1.7 pp and recall score +0.60, but within
   the larger within-cell SD.
2. *Quality gain smaller than DeepSWE suggests, may stay below within-arm
   spread* → **Confirmed.** Quality +0.097 < spread 0.223 (naive: no gain).
3. *`max` increases latency & reasoning-token use, remains cheaper than
   sol-high* → **Confirmed** on latency (+54%) and tokens (+9%); the
   "cheaper than sol" clause is **not testable** here (no sol arm in this run).
4. *Blocker recall does not regress* → **Confirmed** (−0.008, inside SD; no
   material regression).

## Effective effort, tokens, duration, cost

- Effective effort forwarded and persisted correctly (identity gate above).
- Per-candidate token attribution is in `mapping.json` (`tokenSource`): most
  cells from the main generation run `msao11ud`; cells 28, 30, 34, 36, 37, 38,
  40 from resume `msaomyzk`; cell 39 from repair `msapjhzv`.
- Recorded workflow spend across surviving runs: resume $8.008 + judging
  $7.772 + identity $0.274 = **$16.05**. **Flag:** the aborted main-generation
  run `msao11ud` and repair run `msapjhzv` did not persist token/cost totals, so
  true end-to-end spend is higher than $16.05 and cannot be reconstructed
  exactly from the records.

## Exclusions and missing-evidence flags

- **Excluded candidates:** none. All 40 final artifacts are valid and scored by
  ≥2 valid judges.
- **Missing / degraded evidence (flagged):**
  1. Judge-3 stale scoring of cells 28, 30, 37, 38, 40 (corrected by exclusion).
  2. Aborted runs `msao11ud` / `msapjhzv` lack persisted token/cost totals.
  3. Meta sidecars are inconsistently keyed (`duration_seconds` vs
     `started_epoch/finished_epoch` vs `start/end`); durations normalized in
     `mapping.json`.
  4. Two cells (34, 36) were generated in both the aborted main run and the
     resume run; token attribution uses the resume (final-artifact) run.

## Downstream status

`luna-max-vs-sol-plan-review`: **not warranted / unblocked-and-closable.** The
harness blocker is resolved and the registered gate was evaluated; `max` did not
materially improve recall or quality and regressed precision, so there is no
basis to fund a sol plan-review head-to-head. Report-reviewer pin unchanged
(`xhigh`); no template/pin edits.

## Artifacts

- Per-candidate identity, judge rows, tokens, durations: `mapping.json`.
- Blind artifacts: `blind/candidate-*.md`; judge outputs: `judges/judge-{1,2,3}.json`.
- Identity gate: `identity/dry-pass-run-record.json` (`msanxrga-3rbae9`).
- Frozen input hashes: `frozen-inputs.sha256`.
