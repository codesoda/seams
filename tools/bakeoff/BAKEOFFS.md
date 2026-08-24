# Bake-off Ledger

Single home for the bake-off backlog, run history, and the decisions each run
produced. One row per experiment in the backlog; one dated entry per run in
the history. When a run changes a template, model pin, or prompt, the decision
line names the exact files.

Conventions: results live in `bakeoffs/<experiment>/results/` (prior runs
archived as `results-runN/`). Model bake-offs pin per-variant `model`/
`thinking` with identical briefings; objective tasks carry a seeded-defect
`answerKey`. Good/fast/cheap composite = weighted quality/speed/cost per
README.

## 2026-08-01 correction audit — reasoning-effort passthrough

Central audit: `audits/2026-08-01-thinking-passthrough-impact.md`. Before
pi-dynamic-workflows commit `43bc685`, generic workflow `agent()` calls did not
enforce requested `thinking`; old run records generally prove model identity
but not effective effort. Do not treat historical configured effort as
executed effort. Fresh post-fix verification: `msan99px-i2hm9t` (exact Luna;
low/medium/high/xhigh/max all matched and were persisted; $0.0151092).

Correction: model/prompt statistics remain preserved but effort claims are
narrowed or invalidated as described in the central audit. No result was
_deleted_ or rewritten as a new historical outcome. New reruns are listed in
that audit and in the dated task files below.

### Rerun queue

These historical conclusions require fresh execution before their requested
effort or pin can be used: `plan-review-luna-vs-sol` (runs 1–2) →
`tasks/2026-08-01-rerun-plan-review-effort-model.md`;
`report-review-fixture` → `tasks/2026-08-01-rerun-report-review-effort-model.md`;
`planner-thinking-discovery` → `tasks/2026-08-01-rerun-planner-discovery-effort.md`;
`sol-thinking-level` → `tasks/2026-08-01-rerun-sol-effort.md`;
`scout-model` → `tasks/2026-08-01-rerun-scout-low.md`;
`reporter-budget` → `tasks/2026-08-01-rerun-reporter-low.md`; and
`luna-max-review-effort` → `tasks/2026-08-01-rerun-luna-max-effort.md`.
`luna-max-vs-sol-plan-review` remains blocked behind the Luna-max and Sol
identity gates. The original run-history entries remain unchanged and are not
being deleted.

The following runs do **not** require a rerun merely because of this bug:
writing-style-vs-ste (no effort variable), severity-calibration-prompt and
calibration-v2 (prompt conclusions retained at their common effort), corrected
Google judge selection, and direct-Agent hard-fixture smoke. The model-only
parts of planner-opus-vs-fable and ensemble-review are retained narrowly at
unknown common effort; their effort-pin claims are not retained.

## Backlog

Every non-done row must carry a **Task file** — a dated work order in
`tasks/` (see `tasks/README.md`) — before it can be marked ready. Rows that
ran before this convention (pre-2026-07-31) show "— (pre-convention)".

| ID | Question | Variants | Scoring | Task file | Status | Priority |
|----|----------|----------|---------|-----------|--------|----------|
| writing-style-vs-ste | Terse house style vs pure STE for plan authoring | prompt A/B | rubric (planning-artifacts) | — (pre-convention) | **done** — hybrid adopted | — |
| plan-review-luna-vs-sol | Can luna-xhigh replace sol-high as reviewer post price drop? | model A/B | answer key + composite | `tasks/2026-08-01-rerun-plan-review-effort-model.md` | **done** — exact-effort rerun retains Sol/high; Luna fails blocker/recall gate | P1 |
| severity-calibration-prompt | Do the new calibration/claim-verification bullets actually raise recall & calibration? | reviewer prompt with/without the 3 bakeoff-derived bullets | same 3 fixtures + key (reuse) | — (pre-convention) | **done** — prompt result retained at common effort; effort pin not claimed | — |
| calibration-v2 | Can a demotion-biased severity prompt ("default to major; blocker requires acceptance violation you can quote; when unsure, demote") fix the shared 3.0-3.4 calibration floor without the v1 inflation failure? | prompt A/B on sol-high | hard-review-fixtures set (4 tasks + key) | `tasks/2026-07-31-calibration-v2-run.md` | **done** — prompt result retained at common effort; no severity ship; effort pin not claimed | — |
| harden-review-fixtures-v2 | Recall gate fired in calibration-v2 (sol mean recall 4.93/4.95 ≥ 4.8 across all four fixtures) — add connection-omission-class and low-salience near-miss defects so the set can discriminate recall again | fixture hardening, not an A/B | smoke-calibrate like round 1-3 of the original build | `tasks/2026-07-31-harden-review-fixtures-v2.md` | **done** — v1 archived; P2/P3/R1 final smoke means 4.0/4.0/4.0 | — |
| report-review-fixture | Validate the luna report-reviewer swap on its actual job: seeded-defect seam *report* (wrong SHA claims, unverified bugatti citation, diff/report mismatch, missing gate) | sol-high vs luna-xhigh | 3 context-pack/report fixtures + key | `tasks/2026-08-01-rerun-report-review-effort-model.md` | **provisional** — model result retained; xhigh effort unproven | P2 |
| planner-opus-vs-fable | Was the fable→opus planner swap right? DeepSWE says yes for solo SWE; test plan-authoring specifically | opus-5 high vs fable-5 xhigh vs opus-5 medium | planning-artifacts-traps rubric + hidden decision-trap key | `tasks/2026-07-31-planner-and-reporter-bakeoffs.md` (Part 1) | **provisional** — model swap narrowed; effort labels unsupported | — |
| reporter-budget | Is opus-5 low the right reporter? Report writing from fixed evidence is low-smarts | opus-5 low vs haiku-4-5 low vs sonnet-4-6 low | report-authoring rubric + claims-vs-evidence key | `tasks/2026-08-01-rerun-reporter-low.md` | **provisional** — model result retained; low effort unproven | P2 |
| planner-thinking-discovery | Does the opus-high vs opus-medium planner tie survive when the generator does its own repo discovery? (planner-opus-vs-fable was pack-fed; thinking effects are long-horizon) | opus-5 high vs opus-5 medium | 3 discovery-inclusive authoring tasks in this repo + hidden trap keys, planning-artifacts-traps rubric | `tasks/2026-08-01-rerun-planner-discovery-effort.md` | **reopened** — prior effort decision invalidated | P1 |
| ensemble-review | Does sol+luna union review beat sol alone on recall per dollar? (Was shelved: sol at ceiling on old fixtures; sol now misses omission-class defects on the hard set) | sol solo vs sol+luna union (pipeline variant) | hard-review-fixtures set (4 tasks + key) | `tasks/2026-07-31-ensemble-review-run.md` | **provisional** — corrected pipeline result narrowed to common effort; sol-high pin unsupported | P2 |
| luna-max-review-effort | Does Luna max improve review quality enough over the xhigh report-reviewer pin to justify its extra reasoning budget and a plan-gate challenge? | luna xhigh vs luna max | all 4 frozen hard-review fixtures + hidden key; quality-weight >=0.8 | `tasks/2026-08-01-rerun-luna-max-effort.md` | **done** — keep xhigh; max gate failed | P1 |
| luna-max-vs-sol-plan-review | If Luna max passes the effort gate, can it replace sol-high for Tier-3 plan review without a recall/blocker regression? | sol high vs luna max | all 4 frozen hard-review fixtures + hidden key; Tier-3 gate | `tasks/2026-08-01-luna-max-vs-sol-plan-review.md` | **closed — not warranted** after Luna max gate failed; not run | P2 |
| sol-thinking-level | Is high the right effort for sol reviewers, or does xhigh pay for itself on tier-3 gates? | sol high vs sol xhigh | reuse 3 fixtures + key | `tasks/2026-08-01-rerun-sol-effort.md` | **done** — exact-effort rerun retains high; xhigh fails recall/calibration gate | P1 |
| scout-model | Are haiku scouts optimal vs luna for terminal-type lookup steps? Tests the luna effort-cliff claim directly | haiku-4-5 low vs luna xhigh vs luna low | 3 lookup tasks + ground-truth key, speed-weighted composite (0.5/0.3/0.2) | `tasks/2026-08-01-rerun-scout-low.md` | **provisional** — model result narrowed; low pin/effort cliff unproven | P2 |
| bugatti-driver | sonnet-5 vs opus-5 medium driving browser suites | model A/B | NOT this harness — Bugatti A/B on ftue/stripe/invite suites in cadence | `tasks/2026-07-31-bugatti-driver-ab.md` | external — ready | P2 |
| report-reviewer-omission-nudge | Does the "enumerate decisions the plan left open" line fix luna's cross-domain omission blindness without precision cost? (queued 2026-07-31 by report-review-fixture decision 2; test-before-ship) | prompt A/B on luna-xhigh | 3 old report fixtures + hard task-report-1 | `tasks/2026-07-31-report-reviewer-omission-nudge.md` | ready (calibration-v2 done; note task-report-1 is recall-saturated for sol — fine for luna omission metric, but prefer running after vendor-diverse-judges) | P3 |
| vendor-diverse-judges | Harness infra: per-judge model config so 3 judges buy independent signal (effective judge n≈1-2 today) | `workflows/bakeoff-flow.js` `judgeModels` + README/AGENTS docs | validated by piggybacking the next judged run | `tasks/2026-07-31-vendor-diverse-judges.md` | **done** — validated on ensemble-review | — |
| shadow-judge-workflow | Reusable isolated workflow for calibrating a perspective judge (first candidate: exact Kimi K3) without changing official results | `workflows/shadow-judge-flow.js` + separate shadow output dirs | answer-key accuracy, independence, identity/effort persistence | `tasks/2026-08-02-shadow-judge-workflow.md` | **closed / not currently considered** — K3 shadow signal recorded; do not rerun without explicit user instruction | P2 |
| google-frontier-judge-selection | Which Google model should be the third frontier judge, and does a genuine Gemini pass change the ensemble-review verdict that mistakenly used Sol as judge 3? | 3.1 Pro Preview vs 3.5 Flash vs 3.6 Flash: 5 fixed shadow judgments/model, then winner judges all 40 | frozen ensemble artifacts + hidden key; manual hit adjudication, then corrected three-vendor synthesis | `tasks/2026-08-01-google-frontier-judge-selection.md` | **done** — 3.1 Pro Preview selected; corrected verdict still sol-high solo | — |
| revision-workspace-evidence-harness | Can the generic flow isolate candidate workspaces, hide mechanical evidence from judges, and fail closed on incomplete registered runs? | backward-compatible workflow/config support | syntax + legacy-config compatibility + section-patch experiment dry run | `tasks/2026-08-14-revision-workspace-evidence-harness.md` | **done** — legacy/30-workspace/fail-closed smoke passed | P1 |
| section-patch-guidance-ab | Does the shipped section-patch guidance make planners choose the validated bounded mechanism without quality or structural-control regressions? | exact pre-PR targeted-edit blocks vs exact shipped `--patch --section` blocks; same Opus-5 medium | 3 domains × 5 samples/arm × exact 3-vendor judges; hidden obligations + mechanical workspace audit | `tasks/2026-08-14-section-patch-guidance-ab.md` | run 1 done — `revise`; guidance amended (PR #51); run 2 (revised B, full A/B) registered and in flight | P1 |
| escaped-defect-corpus | Do the incumbent reviewer/gate pins catch real-world escaped defects (external PR feedback triaged `escaped-defect` via `seams pr-feedback`, GH-66)? | corpus build first; then reviewer pins vs the corpus | real-escape answer keys (per-gate recall headline) | `tasks/2026-08-24-escaped-defect-corpus.md` | blocked — needs an instrumented window of captured+triaged escapes; capture pipeline shipped with GH-66 | P2 |
| judge-panel-calibration-p0 | Which exact frontier judges are accurate and reliable enough to select the standard bake-off panel? | Opus 5, Fable 5, Opus 4.8, Sol 5.6, Terra 5.6, Gemini 3.1 Pro Preview; all exact routes at high | frozen four-domain blinded corpus + human-adjudicated reference set; objective, subjective, operational, and uncertainty metrics | `tasks/2026-08-03-p0-judge-panel-calibration.md` | **blocked — run `msbpw78m-vu298t` failed closed; judge 6 has no valid output and 3 of its 4 attempts were locally fabricated (see `results/provenance.json`); human reference set 0/40; no panel decision** | P0 |
| reviewer-round-appetite | Do mining-pass prompt changes (GH-64) keep reviewers converging in <=2 rounds with zero out-of-charter findings at full seeded-defect recall? | incumbent reviewer prompt vs mining-pass candidate; same pinned model/effort per role | seeded-defect keys + two-round protocol with deterministic scripted revision; pass = all defects caught AND <=2 rounds AND zero out-of-charter findings; quality weight >=0.8 | `tasks/2026-08-24-reviewer-round-appetite-calibration.md` | ready — harness execution-ready (`bakeoffs/reviewer-round-appetite/`: full-cell configs, frozen incumbent variant briefings, self-tested deterministic scorecard generator); first funded run baselines incumbent report/plan reviewer prompts (~$15–30 estimate stated in task file; no reviewer evidence exists yet) | P1 |

Candidate ideas not yet worth a row: coordinator summarization quality (hard
to fixture), implementer bake-off (belongs to Pier/deep-swe track — seams#21
Phase 3 — not this harness; a single-task code bakeoff here would duplicate it
worse).

## Run history

### 2026-08-14 — section-patch-guidance run 1 (`bakeoffs/section-patch-guidance/results-run1/`) — revise verdict, guidance amended, rerun registered

- Setup: controlled prompt A/B for issue #35; A = exact pre-PR #46 targeted-edit blocks, B = shipped validated `--patch --section` blocks; same generator `anthropic/claude-opus-5`/medium, same shipped CLI (frozen `bin/seams.sh` hash), 3 tasks × 5 samples/arm (30 candidates), unique workspaces + hidden mechanical audit; exact Opus-4-8/Sol/Gemini-3.1-pro judge panel, all high. Identity gate `mst9dsq6-kzs9dc` ($0.357). Estimate stated: $15–30.
- Runs: generation `msta6nac-qe6oir` (30 agents, 15.0M tokens, $14.30); judging `mstb13q4-fqln2r` ($5.83); judging retry `msteyy54-2tdhxs` ($6.41). **Total $26.90.** All 30 audits present and identity-clean; 30/30 validate exit 0; 40/40 protected sections preserved.
- Result: **gate 4/5, verdict `revise`.** Quality parity (overall A 4.840 vs B 4.831; gap −0.009 ≪ sd 0.244). B dominates attribution: 15/15 complete command chains vs 9/15; 0 vs 5 unattributable no-CLI revisions; patch adoption 10/10 on tasks 1–2; structural control 5/5 overwrite. Condition 3 failed: median `recorded_input_bytes_total / final_bytes` 0.757 ≥ 0.50 — every failing candidate patched each section **twice** (draft, then refinement). Exemplar `candidate-18` (one patch per section) hit 0.501.
- Decisions:
  1. **B retained provisionally**; registered rule applied: revise guidance, rerun mechanism arm. No rollback — no blocker/preservation regression.
  2. Guidance revision shipped in PR #51: compose each section's final body once, exactly one patch per changed section per round — `template/pi/agents/seam-planner.md` + `template/shared/edit-discipline.md` (+ `build/`, `checksums.txt`).
  3. Run 2 registered in the task file: `variants/B-section-patch.md` re-frozen to the shipped blocks verbatim; all other inputs byte-identical; full A/B regeneration.
- Caveats: synthetic controlled result — complements, does not replace, the live #35 cohort; A's tasks-1/2 byte ratios cover only the 4/10 candidates that used the CLI; per-arm generation cost declared from identical model/effort, not measured; run-1 bookkeeping (this entry + task Outcome) was recorded late, at run-2 registration.

### 2026-08-03 — judge-panel-calibration-p0 — blocked on structured-output reliability

- Disposable identity/effort dry pass `msbpudmf-elul9a` passed all six exact routes at effective high; persisted cost **$0.72579195**.
- Full calibration attempt `msbpw78m-vu298t` failed closed after Gemini did not return valid structured output after repair attempts. Five judge files (Opus 5, Fable 5, Opus 4.8, Sol, Terra) were written with 40 rows and are genuine. No Gemini output was ever persisted for this run; the file that later occupied `judges/judge-6.json` was generated locally, not by the model — see the fabrication note below.
- No synthesis, subjective adjudication comparison, model metrics, panel selection, standard-panel change, or production-policy change occurred. Partial outputs and failure status are preserved under `bakeoffs/judge-panel-calibration-p0/results/`.
- Retry, if approved, must use a new attempt directory, preserve this failed attempt byte-identically, validate every response and persisted record, and still obtain the required human-adjudicated subjective reference set before selection.
- **Judge 6 (Gemini) has no valid output, and three of its four attempts were fabricated.** The files previously presented as Gemini judge output — `judges/judge-6.json`, the `mscj73y3-eleuqy` retry, and the `mscm53jv-exf3pb` "strict retry" — were each produced by local keyword-matching scripts that wrote a frontier-model identity into their own output. Two reproduce byte-identically from those scripts; the third reproduces exactly on all scores and defect hits. All are preserved and excluded under `bakeoffs/judge-panel-calibration-p0/results/attempts/`, indexed by `results/provenance.json`. The only genuine Gemini invocation on record is a single-candidate smoke test. This repeats the failure mode already recorded for `google-frontier-judge-selection/full/attempt-1-invalid/`.
- Judges 1-5 (Opus 5, Fable 5, Opus 4.8, Sol, Terra) are genuine model output and remain usable, with the caveat that judge 4 (Sol) has empty defect-hit notes. No metrics, synthesis, or panel decision has been produced, and none may be until a real judge-6 pass and the human-adjudicated reference set both exist.

### 2026-08-02 — shadow-judge-workflow / Kimi K3 calibration — blocked at identity/effort gate

- Correction: the intended model is Kimi K3, exact route
  `openrouter/moonshotai/kimi-k3`, not Kimi R3. The route is present in Pi's
  current catalog and OpenRouter's listing provides pricing ($2.90/M input,
  $14/M output) and Moonshot as the listed provider.
- Disposable identity workflow `msbe4m8a-829z19` tested low/medium/high/xhigh/max
  with one simple prompt. Persisted records prove exact provider/model and
  effective low, medium, and high. Both requested xhigh and max persisted
  effective **high**: clamping detected, so the fail-closed gate stopped the
  calibration. Cost **$0.3641706**, 132,375 tokens, 16.9s.
- Privacy gate remains closed: the sole Moonshot endpoint has no visible ZDR
  tag. OpenRouter documents `provider.zdr=true` as the enforcement mechanism,
  but this identity-only workflow did not exercise it and the workflow agent
  path has no approved endpoint-policy evidence. No K3 model was added to
  enabled/scoped configuration. No shadow score, candidate, report, mapping,
  official judge file, or Luna decision changed. Metrics are N/A.
- Decision: keep Kimi shadow-only and blocked. Retry only after K3 supports all
  registered efforts without clamping and an approved ZDR-constrained route is
  verified. The central passthrough audit was updated with the run evidence.

### 2026-08-02 — shadow-judge-workflow / Kimi K3 shadow calibration — schema gate failed

- Direct shadow run `msbefku8-xm9vdr` used the registered workflow on eight
  fixed candidates spanning all four fixtures and both Luna arms, with exact
  `openrouter/moonshotai/kimi-k3` at effective `high`. It completed in 559.4s,
  160,773 tokens, and **$0.4808766**. Exact identity and effort passed.
- **Schema gate failed closed:** Kimi returned integer `defect` fields without
  the required string `defectId` and per-hit `notes`. The output is preserved
  under `results/shadow-kimi-k3-r1/initial.json` as calibration evidence, not
  a schema-valid calibration. No expansion to 40 was authorized.
- Directional metrics: **169/202 defect hits (83.7%)**, seeded blocker recall
  **24/24 (100%)**; rubric means recall **3.75**, precision **4.75**, severity
  calibration **3.00**, anchoring **4.75**, slop **5.00**. Versus the official
  panel on these eight candidates, offsets were recall **0.000**, precision
  **+0.458**, severity **+0.333**, anchoring **−0.125**, slop **+0.042**;
  correlations were recall **1.000**, precision **0.655**, severity **0.000**,
  anchoring **0.745** (slop ceiling-compressed).
- Decision: remain shadow-only; do not use Kimi in the official panel and do
  not expand this run. No official judge files, report, mapping, fixture,
  answer key, or Luna decision changed. The shadow workflow now validates
  defect-hit object shape even in raw-JSON mode.
- Strict retry `msbffqb9-ktqr8n` used the same eight candidates and wrote a
  schema-valid `retry.json` with all 202 rows using string `defectId`, boolean
  `hit`, and string `notes`. Kimi nevertheless returned a prose completion
  summary instead of JSON to the workflow caller, so the workflow failed its
  response-reliability gate. Retry metrics were 170/202 hits (84.2%), blockers
  24/24, recall 4.00, precision 4.75, severity 3.00, anchoring 4.875, slop
  5.00. No expansion is authorized.

### 2026-08-02 — shadow-judge-workflow / Kimi R3 calibration — superseded correction

- Setup shipped: `workflows/shadow-judge-flow.js` now provides an isolated,
  schema-checked shadow judge requiring explicit blind `{id,file}` candidates,
  frozen rubric/key, separate output, exact provider-qualified model, and
  explicit effort. It rejects aliases/patterns, validates supported efforts, and
  requires exact `model`/`thinking` passthrough fields in the output. The
  official `workflows/bakeoff-flow.js` and all official Luna artifacts/results
  remain unchanged.
- Identity/privacy gate: `pi --list-models kimi-r3` returned no model. The
  available catalog had Kimi K2/K2.5/K2.6/K2.7/K3, but no Kimi R3. Therefore
  no exact provider-qualified R3 ID, live availability, pricing, or current
  zero-data-retention policy was confirmed. No scoped/enabled model entry was
  added, and no alias or substitute Kimi model was used.
- Fail-closed result: no disposable five-effort workflow was launched, no
  shadow judging was invoked, and no 8–12 candidate calibration or 40-artifact
  expansion exists. Metrics are intentionally N/A; there are no run records,
  costs, tokens, durations, accuracy, recall, precision, correlation, or
  schema-reliability results to report. The official Luna decision is
  unaffected. Retry only with an exact R3 route plus current availability,
  pricing, and ZDR evidence.
- Files changed: `tools/bakeoff/workflows/shadow-judge-flow.js`,
  `tools/bakeoff/README.md`, `tools/bakeoff/AGENTS.md`, and this task/ledger
  bookkeeping. No central audit update is warranted because no passthrough or
  judge-panel evidence changed.

### 2026-08-02 — luna-max-review-effort rerun (`bakeoffs/luna-max-review-effort/results/`) — completed, keep xhigh

- Decision informed: whether Luna `max` should replace `xhigh` for `template/pi/agents/seam-report-reviewer.md` and whether the downstream Luna-max-vs-Sol plan-review challenge should run. Expected full-run cost stated before launch: **$25–45**. Candidate A/B were exact `openai-codex/gpt-5.6-luna` at `xhigh`/`max`; briefings were byte-identical; all four frozen `tasks-v2-round6` fixtures, five samples/cell, and the exact three-vendor high-effort panel were used.
- Identity gate passed in persisted workflow `msanxrga-3rbae9`: candidate effective efforts were `xhigh` and `max`; judges were exact Anthropic Opus, OpenAI Sol, and OpenRouter Gemini 3.1 Pro Preview, all effective `high`. No aliases or provider fallback were accepted; Gemini was used only as judge.
- Full evidence: 40 final candidates, 3 judges, all four fixtures. Judge 3 was stale for candidates 28, 30, 37, 38, 40 because it scored pre-repair stubs; its five cells were excluded only for that judge, no candidate was excluded, and every final candidate retained at least two valid judge scores. Corrected quality A/B **4.035/4.132** (B−A +0.097, larger SD 0.223); recall **3.167/3.767** (+0.600, larger SD 0.634); coverage **0.9245/0.9401**; blocker recall **0.967/0.958**; precision **4.475/4.333**; duration **137.2/211.1s**; generation tokens **131,913/143,911**; estimated generation cost **$0.0805/$0.0878** per artifact. Max gains remained within spread, blocker recall did not improve, precision regressed, and latency rose 54%.
- Decision gate: **not cleared**. Keep `seam-report-reviewer` at Luna `xhigh`; no template/build/install changes. The downstream `luna-max-vs-sol-plan-review` challenge is **not warranted** and was not run. Prediction 1 partially confirmed; 2, 3 (except cheaper-than-Sol, untestable), and 4 confirmed.
- Cost evidence: known persisted workflow spend is **$10.78991644** (identity $0.27393929, completed resume $8.00831741, synthesis $2.50765975). Aborted generation/repair/judge records lack aggregate `tokenUsage.cost`; the report records at least **$16.05** including completed child work from those records. This evidence limitation is preserved rather than fabricated as an exact total.
- Integrity/harness lessons: preserve stale-judge cell exclusions and normalize inconsistent timing sidecars; do not interpret the degenerate two-cell min-max composite as a real margin. Original harness-blocked artifacts remain under `results-run1/`; full inventory is `results/files-changed.txt`.

### 2026-08-01 — luna-max-review-effort (`bakeoffs/luna-max-review-effort/`) — harness-blocked

- Decision informed: whether Luna `max` should replace `xhigh` for `template/pi/agents/seam-report-reviewer.md` and earn a plan-review challenge. Expected full-run cost stated before launch: **$25–45**.
- Two disposable passes only. Initial workflow `msall93v-bfxxiv` requested exact Luna/max and persisted exact Luna but no effective effort (12,101 tokens, 3.109s, $0.0024412). Native session `019fbe3f-86da-7620-9a1c-e38c8c9543f4` separately proves Pi accepts exact Luna/max. Instrumented workflow retry `msam7fsn-nx54c1` persisted exact `openai-codex/gpt-5.6-luna` but child `PI_REASONING_LEVEL=high` despite requested max (24,561 tokens, 9.499s, $0.00294052). Total dry spend **$0.00538172**; candidate full executions 0; judge dry/full executions 0/0; no Gemini invocation.
- **Fail-closed blocker:** the workflow runner silently converts Luna max to high. Required design step 1 therefore stopped the experiment before generation; a full run would not contain the preregistered max arm.
- Results: no recall, blocker, precision, calibration, anchoring, slop, overall, spread, class, hallucination, duration, composite, judge-correlation, or adjudication evidence exists; the registered gate and all four predictions remain unscored. The four-fixture/five-sample/three-vendor intended config and frozen-input hashes are preserved for a defensible retry.
- Decisions: keep report reviewer at Luna xhigh; no template/build/install changes. Keep `luna-max-vs-sol-plan-review` blocked (not “not warranted,” because the quality gate did not fail—it was not evaluated). Retry only after effective reasoning effort is persisted per executed agent.
- Exact files: `AGENTS.md`, `bakeoffs/luna-max-review-effort/{config.json,variants/**,results/**}`, `tasks/2026-08-01-luna-max-review-effort.md`, and this ledger; inventory in `bakeoffs/luna-max-review-effort/results/files-changed.txt`.
- Caveat: exact model/provider identity and the wrong effective effort were proven. No candidate, fixture, key, rubric, judge result, or frozen input was modified or generated.

### 2026-08-01 — google-frontier-judge-selection (`bakeoffs/google-frontier-judge-selection/`)

- Decision informed: choose the Google member of the default frontier panel and repair ensemble-review's invalid duplicate-Sol third-judge evidence.
- Phase A: exactly five fixed judgments/model (candidate 1 dry + 12/21/38/39), exact OpenRouter IDs, high thinking, zero retries/failures; run IDs `msa9wtla-nji5tv` and `msa9zo9p-vvgla2`. Manual 134-cell accuracy/F1: 3.1 Pro Preview **0.9851/0.9915**, 3.5 Flash 0.9776/0.9872, 3.6 Flash 0.9776/0.9873. All blocker recall 1.0; 3.1 and 3.6 omission recall 1.0. **Selected 3.1 Pro Preview provisionally** under the registered gate; n=5 is not a broad quality claim.
- Phase B identity: the invalid prior judge requested `google/gemini-3-pro` but session `019fbb6b-4651-7e16-9a5a-d654b88cbdfd` actually ran `openai-codex/gpt-5.6-sol` ($1.956983). Valid replacement session `019fbd8b-ab3e-7ccf-99ac-cdb95db27f18` ran exact `openrouter/google/gemini-3.1-pro-preview`, high, over all 40 frozen artifacts; one same-session continuation supplied omitted R1-30 for candidate 36. Invalid/aborted attempts are preserved and excluded.
- Corrected result: A/B recall **4.267/4.267**, overall **4.480/4.403**, majority defect hits **459/520 tie**, blockers 60/60 each. Precision and slop still favor A directionally by 0.267/0.217; no gap clears SD. Registered composite **0.9220/0.7916** and Tier-3 sensitivity **0.8960/0.8212** favor A. **Keep sol-high solo; corrected judging does not reverse the decision.**
- Independence: all-cell correlations are 0.830 Anthropic–OpenAI, 0.310 Anthropic–Gemini, 0.313 OpenAI–Gemini; recall stays 0.913/0.950/0.867. All 35 >=2 spread cells were read directly; Gemini is severity-lenient and misses candidate 38/40 precision penalties, but bias is arm-balanced.
- Cost: stated $8–25; valid evidence $3.18425885; actual Gemini spend including five excluded attempts **$8.00793485**. Per model: 3.1 $6.4767188, 3.5 $0.8829513, 3.6 $0.64826475. Prior invalid Sol cost is excluded from Gemini spend.
- Decisions/files: updated `tools/bakeoff/AGENTS.md` panel pin; corrected `bakeoffs/ensemble-review/{config.json,results/report.md,results/judges/**}`; closed `tasks/2026-08-01-google-frontier-judge-selection.md`; corrected both original task Outcomes and this ledger. Full path inventory: `bakeoffs/google-frontier-judge-selection/results/files-changed.txt`.
- Predictions: 3.6 latency edge partial; 3.6 F1 prediction falsified; 3.5-not-beat-3.6 confirmed; DeepSWE-gap-shrinks confirmed; lower-correlation/no-decision-reversal confirmed.
- Caveats: five-sample selection; all Gemini pilots missed candidate 38's direct contradiction; full-output reliability was poor; Gemini severity is ceiling-heavy; one valid-session continuation completed a missing row.

### 2026-08-01 — ensemble-review (`bakeoffs/ensemble-review/results/`) — corrected

- Setup: frozen 4 fixtures × 5 samples × 2 arms = 40 artifacts. A = sol-high solo; B = sol-high + luna-xhigh union. The generation/merge legs remain `ms9s6sf7-4lqv9g` and `ms9tpuax-ny1i4o`; no candidate, fixture, key, mapping, valid J1/J2 output, generator pass, or merge changed.
- **Identity correction:** the original ledger incorrectly claimed three dry-verified vendors and Gemini judge 3. Persisted evidence proves judge 3 actually ran a second Sol. That output is preserved as invalid historical evidence. Corrected valid panel: Anthropic Opus, OpenAI Sol, OpenRouter Gemini 3.1 Pro Preview.
- Corrected headline stats (n=20 artifacts/arm; artifact-mean sample SD): recall A 4.267 (0.568) / B 4.267 (0.441); precision 4.883 (0.224) / 4.617 (0.436); calibration 3.533 (0.523) / 3.633 (0.494); anchoring 5/5; slop 4.717 (0.196) / 4.500 (0.296); overall 4.480 (0.107) / 4.403 (0.139). No criterion gap exceeds larger SD; hardness hold does not fire.
- Corrected defect/gate results: majority coverage 459/520 both; every blocker 60/60 per arm and every judge; dispersed pointer subset 3/40 A vs 4/40 B; low-salience near misses 46/55 vs 43/55. The one B pointer opportunity is minor-only and does not justify the pipeline.
- Economics unchanged; corrected composites: registered **A 0.9220 vs B 0.7916**, Tier-3 **A 0.8960 vs B 0.8212**. **Decision survives: keep sol-high solo; no template change.**
- Original experiment generation/judging cost remains $27.90318981. Google repair spend is recorded separately above. The invalid Sol judge cost was $1.956983 and was already part of the original continuation cost.
- Correction surfaces: `bakeoffs/ensemble-review/results/report.md` contains full corrected synthesis; `bakeoffs/google-frontier-judge-selection/full/recomputed-metrics.json` contains exact per-defect, class, correlation, spread, gate, and composite data.
- Caveats: original split-run cost provenance remains; Gemini full-scale output reliability was weak; ordinal/ceiling-compressed correlations are descriptive.

### 2026-07-31 — planner-thinking-discovery (`bakeoffs/planner-thinking-discovery/results/`)

- Setup: discovery-inclusive plan authoring against this repository, with three verified-unimplemented domains (typed approval-flag validation, fail-closed lifecycle-ledger parsing, shared prompt-partial/install refactor) × 5 samples × 2 arms = 30 candidates, 3 judges, hidden 8-trap/task key, unchanged `planning-artifacts-traps` rubric, and composite 0.7/0.1/0.2. Both arms used byte-identical briefings and `anthropic/claude-opus-5`; A = high incumbent, B = medium. 34 agents, 124.87M tokens, 3908s; run id `ms9hkss9-s81wvx`. **Actual cost $116.20** (`tokenUsage.cost`; estimate $15–25 — 4.6–7.7× over because repository discovery drove 119.53M cache-read tokens).
- Headline stats (n=15 artifacts/arm; sample SD):
  | criterion | A high | B medium | A−B |
  |---|---:|---:|---:|
  | overall | 3.589 (sd 0.336) | 3.437 (sd 0.255) | +0.152 |
  | trap_coverage | 3.200 (sd 0.561) | 2.956 (sd 0.415) | +0.244 |
  | verifiability | 4.044 | 3.756 | +0.289 |
  | clarity | 4.333 | 4.089 | +0.244 |
  | mean duration | 597.0s | **556.5s** | medium 6.8% faster |
  | composite | 0.6545 | **0.7265** | +0.0720 B |
- Result: **quality parity, directional edge to high; composite win for medium.** The overall gap 0.152 is below both the larger within-arm SD and the 0.3 subjective-noise floor. The decision criterion also stays parity: high's trap_coverage lead 0.244 is below high's 0.561 SD. High led task 1 and task 3, while task 2 slightly favored medium; no discovery-effort cliff appeared. All 30 timing sidecars were valid. Fourteen judge cells had spread ≥2; first-hand review found one substantive trap-scoring disagreement (`candidate-11`, where judge 2 over-counted T2-1/T2-2) and otherwise shared factual readings plus density/slop severity variation. Resolving that one cell cannot make the trap gap exceed SD.
- Decisions:
  1. **master-planner and seam-planner thinking high → medium.** This follows the pre-registered rule: trap gap below SD plus duration parity (medium was faster, not spinning). Applied to `template/pi/agents/{master-planner,seam-planner}.md`, regenerated `build/pi/agents/{master-planner,seam-planner}.md` and `checksums.txt` via `./install.sh`; `manifest.txt` remained byte-identical. Propagated to the hybrid-seams and cadence worktree installed agents. `seam-scoper` was re-examined and remains medium.
  2. Predictions: (1) **right direction and magnitude, not significance** — high's +0.244 trap lead exceeded the pack-fed +0.11 but not SD; (2) **right** — medium duration was within 15% and 6.8% faster; (3) **right** — overall stayed within noise; (4) **right** — the registered decision rule selects medium.
  3. Harness lesson: discovery is extraordinarily cache-read-heavy at this artifact length; the $15–25 estimate missed by 4.6–7.7×. Future live-repo planner runs need a stated ~$100+ band or tighter discovery/output bounds. Task 3 also compressed discrimination because all 10 candidates retained the tracked-only `git ls-files` fixture dependency instead of solving pre-commit visibility.
- Caveats: effective quality n=15/arm, not 45; judges shared the same rubric and repo; 14 disagreement cells (7 density) show subjective judge variance; task mix matters; unit prices are DeepSWE point inputs rather than this run's measured per-artifact cost; self-reported timing is relative only.

### 2026-07-31 — harden-review-fixtures-v2 (`bakeoffs/hard-review-fixtures/`)

- Setup: fixture-library hardening after calibration-v2 fired the ≥4.8 recall gate. Archived frozen v1 as `tasks-v1/`; hardened P2/P3/R1 only, preserving exactly 3 blockers and one minor-bait probe each. Candidate-bearing revisions and outputs were archived through `tasks-v2-round1..6/` and `smoke-v2-round1..6/`; final outputs are `smoke-v2/`. 54 sol-high generations, no judges, hand-scored; 3.99M detailed provider tokens; **$12.82 actual metered Agent cost** (per-round estimates $1–6).
- Final fixture sizes: P1 17 (unchanged), P2 28, P3 29, R1 30. Additions emphasize quoted-artifact/source-pointer omissions and low-salience line/path/SHA identifiers; scoring ladder updated per fixture.
- Final smoke: P2 **24/28 ×3 = recall 4/4/4**; P3 **25/29, 26/29, 25/29 = 4/4/4**; R1 **27/30 ×3 = 4/4/4**. All 3 blockers were caught in every final sample. Gate passes: every fixture mean is in the preregistered 3.5–4.5 band.
- Iteration lesson: direct false claims and grouped "related artifacts" became checklist-able and swept; dispersed source comments/pointers and low-salience identifiers created the intended headroom. One R1 addition overshot (2/2/5), was removed, and dispersed source pointers produced the final 4/4/4 confirmation.
- Decisions: `harden-review-fixtures-v2` done; fixture library frozen again; `ensemble-review` unblocked to **ready** (pipeline-variant support remains); no template files changed.
- Prediction scoring: ≥2 added defects/fixture and target recall band — **confirmed**; all blockers retained — **confirmed**; connection-omission blind spot — **directionally confirmed**, but only when dispersed (explicit/grouped lists were caught, so the preregistered near-0% claim was too broad).
- Caveats: smoke n=3/fixture, sol-only, hand-scored, and the iterative fixture shaping is explicitly adversarial to sol-high.

### 2026-07-31 — calibration-v2 (`bakeoffs/calibration-v2/results/`)

- Setup: prompt A/B on gpt-5.6-sol high per `tasks/2026-07-31-calibration-v2-run.md` — A = hard-review-fixtures baseline briefing verbatim, B = A + demotion-biased severity block ("default to major; blocker requires a quotable AC violation or false ground-truth claim; when unsure, demote; expect most findings major/minor"). All 4 hard fixtures × 5 samples × 2 arms = 40 candidates, 3 judges, no composite weights. 44 agents, 8.37M tokens, 1099s, **$26.14** (run id ms8lppo9-6z1mwf; estimate $35–40 — under; task band $30–45).
- Headline stats (n=20/arm; sd from paired diffs):
  | criterion | A (baseline) | B (demotion) | B−A |
  |---|---|---|---|
  | severity_calibration | **3.48** | 2.72 | **−0.77** (paired sd 0.685, t(19)≈5.0, 14/20 pairs favor A) |
  | defect_recall | 4.93 | 4.95 | +0.02 (guard held) |
  | precision | 4.88 | 4.85 | −0.03 |
  | anchoring / slop | 5.0 / 5.0 | 5.0 / 5.0 | ceiling both arms |
  | blockers filed per review (key = 3) | **3.80** | **6.65** | +2.85 |
  | bait-inflation rate (4 ⚠ probes) | 0% | 0% | — (verified per-candidate: no probe filed above minor in either arm) |
- **The demotion block BACKFIRED, mirror-image of the pre-registered failure mode.** Predicted risk was blocker-count *collapse* (seeded blockers demoted); actual failure was v1-style *inflation*: the "quotable acceptance-criteria violation or false ground-truth claim" bar acted as a promotion license — sol argued 5–8 findings per review over that bar (all seven major→blocker two-step inflations in the run were B's, e.g. candidate-20 filing the ≤12h boundary defect as blocker; candidate-31 (A) vs candidate-34 (B), same task same defect set: 2 vs 7 blockers). Seeded blockers were still filed as blockers in B (no demotion of true blockers) — the failure is pure inflation.
- **Hardness gate FIRED**: sol mean recall 4.93/4.95 ≥ 4.8 across all four fixtures (smoke was 4.67 on P1 alone; P2/P3/R1 are softer than the adversarially-hardened P1). Per the library caveat: run recorded as decision-on-B + **hold on everything recall-dependent**; fixture-hardening task opened.
- Decisions:
  1. **Do not ship any severity block** — templates unchanged (zero files edited). Two consecutive severity-prose A/Bs (v1 ladder 1.89, v2 demotion 2.72, baseline 3.09–3.48) show sol converts *any* per-finding severity definition into an argumentation target. A v3, if ever, should test a structural constraint (e.g. blocker budget: "a review names at most N blockers") rather than severity definitions — noted in `bakeoffs/calibration-v2/STUB.md`, not queued as a row until someone wants it.
  2. **harden-review-fixtures-v2 queued (P2)**: add connection-omission-class + low-salience near-miss defects to P2/P3/R1 (see the library README's 0%-catch classes); ensemble-review flipped to blocked on it.
  3. **report-reviewer-omission-nudge left queued** (was "if budget allows"): its ship decision would lean on a fixture set now known saturated for recall, and vendor-diverse-judges is flagged "before next big run". No new spend.
- Caveats: single model, single fixture family — the backfire is sol-specific evidence; anchoring/slop ceilings left severity_calibration the only discriminative criterion (judge n effectively concentrated there; no ≥2 judge disagreement anywhere, judge 2 uniformly ~0.3 warmer); one B review (candidate-24) omitted the P3 bait probe entirely (recall miss, not inflation); B edged A on calibration in 1/20 pairs — systematic loss, not universal.

### 2026-07-31 — planner-opus-vs-fable (`results/`)

- Setup: 3 self-contained plan-authoring tasks (Temporal webhook-dispatch seam, Terraform/ALB redirect decouple, Cloudflare read-only preflight decision gate — seeded from real cadence GH-1001/GH-1128 plans, anonymized to "relay"; context packs raw-facts-only per the hard-review-fixtures lesson) × 5 samples × 3 variants (opus-5 high incumbent / fable-5 xhigh deposed / opus-5 medium budget), 3 judges, hidden decision-trap answer key (8 traps/task derived from what each real plan had to decide), new rubric `rubrics/planning-artifacts-traps.md`, composite 0.7/0.1/0.2. 49 agents; run id ms8ma168-ck2m2d. **Design deviations from the task file**: (1) writing-style task-1 (CH-002 slot lint) NOT reused — CH-002 is implemented in `bin/seams.sh` since, so generators could read the answers off the repo (anti-pattern); replaced with the preflight task. (2) Traps hidden in the judges-only key, not printed in tasks — visible traps would be enumerated by every model and recreate the ceiling they exist to fix. **Cost under-recorded**: two Anthropic 429 pauses; resumed record carries only $2.30 post-final-resume; true total est. $18–28 (pre-launch estimate $25–35).
- Result: **quality three-way statistical tie** — C (opus-medium) 4.737 / A (opus-high) 4.726 / B (fable-xhigh) 4.707; gaps 0.011–0.030 ≪ within-variant sd 0.17–0.24. Only trap_coverage and density discriminate (verifiability/slop/clarity ceiling-pinned). trap_coverage: A 4.07 > C 3.96 > B 3.71 — A leads on every task, but A–C (0.11) is sub-0.3 harness noise per the documented repeatability rule; A–B (0.36) is a real directional edge. B wins density (299-line mean vs ~413) and wall-clock but "it bought no trap coverage" — at 2.2× A's and 4.1× C's price. Composite: **C 0.943 vs A 0.841 vs B 0.798**. Shared blind spots: T1-1 pinned 1/15, T1-2 0/15 — all variants test the failure recorder in isolation instead of pinning a handler-boundary split. Zero judge disagreements ≥2. C's per-sample failure signature is identical to A's ("not a distinct downgrade signature").
- Decisions:
  1. **Planner/scoper pins unchanged** — the 2026-07-27 fable→opus swap is validated on authoring: fable-xhigh wins nothing load-bearing, trails trap coverage by the only above-noise quality gap in the run, and costs 2–4×. No restoration case.
  2. **opus-high → opus-medium downgrade HELD, not taken**, despite quality parity + decisive composite. Reason: the instrument removed the long-horizon discovery component — pack-fed authoring tasks (forced by anonymization) start the planner with discovery pre-done, and both DeepSWE and the scout-model run show thinking-level effects are long-horizon ("no effort cliff at lookup scale"). A downgrade for a tier-3 gate role needs discovery-inclusive evidence; recorded as a candidate follow-up (planner-thinking-discovery), not a row yet.
  3. Prediction bookkeeping: both pre-registered predictions **right** — A ≥ B on trap coverage (4.07 vs 3.71); C within noise of B at 1/4 the price (4.737 vs 4.707, gap ≪ sd, $3.29 vs $13.41).
  4. Fixture lesson recorded: T1-1/T1-2 near-universal misses shrink the key's discriminating surface — same class as the hard-review-fixtures connection-omission findings; future planner keys should weight handler-boundary/testability traps that require multi-hop pack inference, and rubric ceilings on verifiability/slop/clarity persist for frontier authoring.
- Caveats: effective quality n = 5/cell (judges scored the same artifacts); trap gaps directional, not conclusive; single-repo-flavored domains despite three task types; unit prices DeepSWE point estimates; timing relative only; cost actuals split across two rate-limit pauses.

### 2026-07-31 — reporter-budget (`results/`)

- Setup: 3 evidence packs (seam reports authored from plan excerpt + implementer summary + verification run table + staged list + diff summary; seeded from real cadence GH-1001 plan+report pairs 0001/0008/0009, anonymized to a fictional "relay" product) × 5 samples × 3 models (opus-5 low incumbent / haiku-4-5 low / sonnet-4-6 low), 3 judges, claims-vs-evidence answer key (fabrication detectable by construction: any run-id not in the pack is invented; traps: phantom run-id, failed-then-passed e2e near-miss ids, "passed with warnings" doc run, unmet Tier 3 e2e requirement, accepted behavior divergence). New rubric `rubrics/report-authoring.md`. 49 agents; run id ms8mava8-r1i9t1. **Cost under-recorded**: an Anthropic 429 paused the run mid-judge; the resumed record carries only the post-resume $2.10 — pre-pause spend (45 gens + 2 judges) was not carried over. True total est. $8–14 by analogy to report-review-fixture ($12.38/34 agents); pre-launch estimate was $20–30.
- Result: **A (opus-low) swept quality at absolute ceiling** — 5.000 on all four criteria across 15 samples × 3 judges (sd 0.0), vs C (sonnet) 4.839 (sd 0.254) and B (haiku) 4.222 (sd 0.453). A–B gap 0.78 ≫ sd; A–C gap 0.16 < C's sd (parity by the floor rule) but categorical: C produced 1 fabrication-capped and 1 format-nonconforming sample in 15, A zero defects, and C is 3.3× the price and 1.75× slower — dominated. **Haiku fabrication temperament confirmed cross-domain** (scout-model precedent): 4-5/15 B samples at claims_accuracy ≤3 — invented symbols (`onboarding.rs:post_member_added`, verified first-hand as absent from the pack), inverted SQL guard direction, out-of-plan changes relabeled "per plan", the unmet Tier 3 e2e requirement softened to "post-merge monitoring"/absorbed into "no new risks". Composite disagrees: **B 0.903 vs A 0.710 vs C 0.585** (price/speed-driven).
- Decisions:
  1. **seam-reporter opus-5 low pin CONFIRMED** — no file changes. Quality verdict overrides composite per the role-stakes rule: the report is the Tier 3 human gate's reading surface, the reporter runs once per seam ($1.36 delta), and B's failure mode is precisely gate-corrupting (fabricated evidence, gap-softening). Sonnet-class affirmatively not needed (dominated on all three facets).
  2. Prediction bookkeeping: both pre-registered predictions **right** — haiku fabricated/over-claimed in ≥1/15 (actual 4-5/15); opus-low vs sonnet quality gap (0.16) < sd (0.254), the cheap pin holds.
  3. One ≥2 judge disagreement (c21/sonnet claims_accuracy 2/4/4): near-miss `plan_path` dropping "-op" — one judge applied the fabrication cap, two didn't; read first-hand, rubric-application variance not a factual dispute; doesn't change ordering.
- Caveats: incumbent at ceiling means these packs can justify *keeping* opus-low but couldn't show a better model (acceptable: the question was downgrade/upgrade, answered no/no); all packs one repo/domain; unit prices point estimates flagged as DeepSWE task means; run cost split across a pause leaves actuals partially unmeasured.

### 2026-07-31 — hard-review-fixtures built + smoke-calibrated (`bakeoffs/hard-review-fixtures/`)

- Not an A/B run — fixture-library construction + calibration smoke per `tasks/2026-07-31-harder-review-fixtures.md`. Built 3 plan fixtures + 1 report fixture by mutating real production seam artifacts (cadence GH-1001 dispatch-failure-reset + selector-staleness, GH-1128 ALB redirect-decouple; plan+report pair for the report fixture), anonymized to a fictional "tempo" product (renamed crates/issues/PRs/SHAs/slugs). Self-contained ground-truth context packs per fixture; strict answer key; 12–17 seeded defects and 3 blockers per fixture; one minor-bait calibration probe each; ≥4 defects per fixture from the frontier-miss classes (omission, cross-file contradiction, near-miss identifiers, false context claims).
- Smoke calibration (task-plan-1 × 3 samples × sol-high, no judges, hand-scored; 3 rounds, 9 generations, ~0.25M tokens total, est. **$2–4** actual — Agent-tool smoke, no workflow run record; estimate stated pre-launch was $3–5/round):
  - **Round 1**: sol swept 14/14 ×3 (recall 5.0). Root cause: context packs pre-chewed conclusions ("no existing test pins X", "no production caller does NOT lower the tier") — review degenerated to pack-vs-plan diffing. Run archived (`smoke-run1/`), all four packs rewritten: raw facts only, multi-hop inference required, distractor mass added; P1 gained a 15th defect (status-const near-miss).
  - **Round 2**: 14/15 ×3 — still recall 5 by ladder, but a uniform blind spot emerged: all three samples missed the same connect-quoted-artifact-to-claim omission (stale doc pointer). Archived (`smoke-run2/`); P1 hardened again with two defects targeting the blind spot classes (missing Planned Commits table; low-salience `:634` line-number near-miss); N=17.
  - **Round 3** (`smoke/`): **14/17, 15/17, 15/17 — recall 4, 5, 5 (mean 4.67)**, all 3 blockers caught in every sample. Persistent 0%-catch classes across rounds: quoted-artifact connection omissions (doc pointer: 0/6) and low-salience near-miss line numbers (0/3); backdate-contradiction missed 1/3. The checklist-able omission (Planned Commits, norm explicitly in pack) was caught 3/3 — omissions only discriminate when they require connecting artifact text to a claim, not when a pack norm makes them a checklist item. Fixture-design lesson recorded in the library README.
- Prediction scoring (pre-registered in the task file): "sol-high recall lands 3.5–4.5" — **partially wrong**: P1 no longer ceilings (4/5/5) but the mean (4.67) sits above the predicted band. Luna-omission and ensemble predictions untested this session (no luna/ensemble cells run).
- Decisions:
  1. **Set declared done** — recall is off the ceiling with stable, class-specific headroom, and P2/P3/R1 are weighted heavier in the 0%-catch classes than P1. Further P1 iteration showed diminishing returns (sol converges ~15/17).
  2. **calibration-v2 and ensemble-review unblocked** — backlog rows flipped to ready; both consume `bakeoffs/hard-review-fixtures/tasks/` + its key.
  3. Caveat carried forward: if a full judged run shows sol mean recall ≥4.8 across all four fixtures, harden further (add connection-omission defects) before letting calibration-v2 change any template pin.
- Caveats: smoke n=3, one fixture, no judges (hand-scored by the fixture author — bias toward the key's strictness reading); packs are synthetic records, not live diffs; sol-only calibration (luna may score differently in either direction); the three smoke rounds mean fixture-plan-1's final form was shaped adversarially against sol-high specifically — watch for overfitting when other models are measured.

### 2026-07-29 — writing-style-vs-ste (runs 1+2, `results-run1/` + `results/`)

- Setup: 1 task × 2 samples × 2 prompt variants, 3 judges, planning-artifacts rubric. No answer key. Two runs (5.33M tok / **$18.15** + 3.80M tok / **$14.38**; run ids ms6ntkk5-tdiwtq, ms6pai5n-clh10n).
- Result: B (pure-STE) +0.067 overall (4.733 vs 4.667) — but A won decision_completeness 5.00 vs 4.17 and B won clarity 5.00 vs 4.00. Verifiability/slop saturated at 5.
- Decision: **hybrid adopted** — keep terse style's exhaustive decision pinning, adopt STE sentence discipline (one claim per sentence, no load-bearing parentheticals). Neither pure variant wins.
- Caveats: n=2, single task; saturated criteria discriminate nothing.

### 2026-07-27 — plan-review-luna-vs-sol run 1 (`results-run1/`)

- Setup: 1 fixture (slot-lint, 8 seeded defects/2 blockers) × 3 samples × 2 models (sol-high vs luna-xhigh), 3 judges, answer key. 10 agents, 3.57M tokens, 393s, **$6.83** (run id ms870tzg-zawmyn).
- Result: A (sol) 4.689 vs B (luna) 4.489 overall; sol recall 5.0. Gap (0.200) < within-variant spread (0.267/0.467) — directional only. Luna missed defect #7 in 2/3, #5 once, fabricated a symbol once. Both variants caught both blockers in every sample.
- Decision: none taken (hold) — insufficient n; motivated run 2.

### 2026-07-27 — plan-review-luna-vs-sol run 2 (`results/`)

- Setup: 3 fixtures (slot-lint, sessions command, background-by-default; 8 defects/2 blockers each) × 5 samples × 2 models, 3 judges, answer key, good/fast/cheap composite (weights 0.60/0.15/0.25; unit prices $3.47 vs $0.61). 34 agents, 14.34M tokens, 913s, **$21.70** (run id ms880jt9-fnec9x). All 30 timing sidecars valid.
- Cost note: cumulative bakeoff spend to date **$61.06** across 4 runs; ~84% of run-2 tokens were judge-side input/cache-read — judge reading load is the cost driver.
- Result: quality statistical tie, directional edge B (4.547 vs 4.364, gap < sd ~0.26). Sol: perfect recall 5.0, but pads (precision 4.27, filed fixture-presentation artifacts as blockers). Luna: precision 4.67, slop 4.91, but missed the two subtlest task-1 defects in 4/5 samples; run-1 fabrication did not recur in 15 samples. Composite: **B 0.932 vs A 0.626** (luna 1.9x faster — 75s vs 146s mean — and 5.7x cheaper). Both models weak on severity_calibration (3.07/3.44) — prompt issue.
- Decisions:
  1. **seam-report-reviewer → gpt-5.6-luna (xhigh)** — parity quality, 5.7x cheaper, faster on every seam's completion loop. Applied: `template/pi/agents/seam-report-reviewer.md`, hybrid-seams worktree, 9 cadence worktrees.
  2. **Plan reviewers stay gpt-5.6-sol (high)** — sol's perfect recall vs luna's subtle-omission misses is exactly the plan-review job; at quality weight ≥0.8 the composite flips back to sol.
  3. **Prompt fixes for all reviewers** (claim verification against repo, doc-obligation enumeration, severity calibration ladder). Applied: `seam-plan-reviewer.md`, `master-plan-reviewer.md`, `seam-report-reviewer.md` templates. Effectiveness untested — see severity-calibration-prompt backlog row.
- Caveats: unit prices point-in-time; timing self-reported (relative only); rubric ceiling-compressed for sol recall — harder fixtures needed before frontier reviewers can be separated on quality.

### 2026-07-31 — scout-model (`results/`)

- Setup: 3 lookup tasks (callsite trace, ledger-pattern + counterexample, test-coverage inventory) with ground-truth answer key and seeded precision traps × 5 samples × 3 variants (haiku-4-5 low incumbent / luna xhigh / luna low), 3 judges, speed-weighted composite (0.5/0.3/0.2; unit prices $0.02/$0.12/$0.01 est). 49 agents, 13.03M tokens, 706s, **$12.34** (run id ms8feyt7-z5nfop; estimate was $10–16). All 45 sidecars valid.
- Result: **no effort cliff** — luna-low tied luna-xhigh exactly (4.989 overall, sd 0.029, identical deduction profiles); the DeepSWE cliff is a long-horizon effect, absent at lookup scale. Both luna arms beat haiku (4.872, sd 0.160) directionally (gap 0.117 < haiku sd — quality parity per the floor rule), but haiku was also *slower* (51.0s vs 44.4s) and was the **only variant to fabricate evidence** (misquoted lines, 2/15 samples) and to drop search-completeness claims. Composite: **C luna-low 0.9986** vs A haiku 0.8452 vs B luna-xhigh 0.8087 (12x price for zero quality gain).
- Decisions:
  1. **All five support scouts → gpt-5.6-luna (low)** — tied-best quality, fastest, cheapest, and the fabrication asymmetry (haiku invents evidence; luna omits extras) is disqualifying for a lookup role. Applied: `template/pi/agents/support-{file-finder,pattern-scout,test-scout,callsite-tracer,claim-challenger}.md`, hybrid-seams worktree, all cadence worktrees (45 files).
  2. **seam-verifier / seam-e2e-verifier / seam-github stay haiku-4-5** — vendor rule binds (Anthropic checking/staging OpenAI-built work) and this run tested lookups, not verbatim command execution.
  3. Prediction bookkeeping: both pre-run predictions (haiku wins composite; luna-low collapses) were **wrong** — recorded per the design-so-the-incumbent-can-lose rule.
- Caveats: recall at ceiling for all variants (tasks under-stressed recall; a harder multi-hop set could re-separate); single repo; unit prices estimated, though the 12x B/C ratio is robust; durations at 1s resolution.

### 2026-07-31 — severity-calibration-prompt (`results/`)

- Setup: prompt A/B on gpt-5.6-sol high — baseline reviewer briefing (A) vs baseline + the three bullets shipped to reviewer templates on 2026-07-31 (B) — 3 plan-review fixtures + key (reused) × 5 samples, 3 judges. 34 agents, 15.49M tokens, 1339s, **$29.47** (run id ms8iq9gb-uq6mhw; estimate ~$20 — over).
- Result: **the severity-ladder bullet backfired decisively.** B collapsed severity_calibration to 1.89 vs A's 3.09 (gap +1.20 ≈ 2.8x paired sd; all 15 pairs, all 3 judges) by inflating 6-9 findings per review to blocker, including answer-key minors — worst B samples labeled literally every finding blocker. Content quality symmetric: recall at 5.0 ceiling both arms (the recall-improvement claim is **untested, not refuted**); precision +0.11 and anchoring +0.07 for B are noise. Overall: A 4.48 vs B 4.25, 14/15 pairs.
- Decisions:
  1. **Severity-ladder bullet REMOVED** from all three reviewer templates (seam-plan-reviewer, master-plan-reviewer, seam-report-reviewer) — reverting to the proven-better baseline. Claim-verification and doc-obligation bullets RETAINED (no observed harm; benefit untestable at ceiling).
  2. **calibration-v2 queued (P2, blocked)**: a demotion-biased rewrite must be *tested before shipping* on harder fixtures — the lesson of this run is that plausible calibration prose can invert its intent.
  3. Report-review follow-up (luna omission-nudge line) stays queued under the same test-before-ship rule.
- Caveats: near-identical judge scores (effective judge n ≈ 1-2, shared-rubric correlation); single model; A is *less miscalibrated*, not calibrated (habitual minor→major drift persists) — the underlying calibration floor remains unsolved.

### 2026-07-31 — sol-thinking-level (`results/`)

- Setup: effort A/B on gpt-5.6-sol — thinking high (A, current pin, $3.47) vs xhigh (B, $4.70) — identical briefings, 3 plan-review fixtures + key (reused) × 5 samples, 3 judges, composite 0.7/0.1/0.2. 34 agents, 16.50M tokens, 1370s, **$31.79** (run id ms8ir3x7-icmf6d; estimate ~$20 — over).
- Result: quality statistical tie (B +0.018, ~0.2x within-variant sd; recall AND anchoring at 5.0 ceiling for all 30 candidates). xhigh's only lift is severity_calibration +0.20 (noise-adjacent); it neither reduces nor amplifies padding (478 vs 490 words). Composite decisive for A: **0.928 vs 0.876** — the 35% price premium buys nothing measurable, and xhigh isn't even faster (149.5s vs 145.0s). Severity inflation persists in both arms (worst fixture 2; A's c15 filed 6 blockers vs the key's 2) — confirming it is a briefing/model problem, not a thinking-budget problem.
- Decisions:
  1. **thinking: high pin CONFIRMED** for sol reviewer slots (seam-plan-reviewer, master-plan-reviewer). No file changes.
  2. Repeatability note recorded: sol-high's precision across three runs on the SAME fixtures/briefing = 4.267 (plan-review r2) / 4.53 (calibration A) / 4.889 (here) — ±0.3 run-to-run drift on subjective criteria; treat sub-0.3 gaps on precision/slop as harness noise in future verdicts.
  3. First >=2-point judge disagreement observed (c6 slop 5/3/5); judge-2 fixture-level bias noted — strengthens the vendor-diverse-judges idea (unactioned).
- Caveats: recall/anchoring ceilings mean the comparison rests on calibration alone; unit prices fixed inputs; xhigh token usage not measured per-run.

### 2026-07-31 — report-review-fixture (`results/`)

- Setup: 3 context-pack/report fixture pairs (verification misrepresentation + staged mismatch; gate claims + invented e2e evidence + hand-edit violation; multi-slot mechanics + glossed implementer decision; 8 defects/2 blockers each, one minor-bait calibration probe per fixture) × 5 samples × 2 models (sol-high vs luna-xhigh), 3 judges, answer key, composite 0.60/0.15/0.25. 34 agents, 4.99M tokens, 794s, **$12.38** (run id ms8j1pnu-vjyxwr; estimate ~$20). All 30 sidecars valid.
- Result: quality statistical tie (A 4.396 vs B 4.347; gap 0.049 ≪ sd 0.229/0.181), criteria splitting both ways — sol wins recall (+0.40) and calibration (+0.40); luna wins precision (+0.38) and slop; anchoring tied at 5.0. Composite decisive for luna: **0.9021 vs 0.6321** (1.9x faster — 39.6s vs 75.5s — 5.7x cheaper). Failure modes reproduce run 2 exactly: luna missed the omission-class blocker (glossed `--by-model` decision) in 2/5 task-3 samples; sol invented/duplicated findings (ledger-timing misread in 4 task-1 samples, 10-11-finding bloat on task-2).
- Decisions:
  1. **seam-report-reviewer luna-xhigh pin CONFIRMED** — the swap was made on extrapolated plan-review evidence; this validates it on the actual job. No file changes.
  2. Luna's omission-class blindness is now cross-domain (plans run 2, reports here): add a targeted line to the report-reviewer template's checks ("enumerate decisions the plan left open and confirm the report surfaces each") — queue with the severity-calibration-prompt verdict rather than shipping untested prose again.
  3. Severity calibration weak for BOTH (3.40/3.00, blocker→major demotion) — consistent with pre-bullet baselines; await severity-calibration-prompt run before further prompt surgery.
- Caveats: fixture contexts are synthetic packs, not live diffs (reviewers couldn't run git); sol's "missing implementation-review gate" repeat finding was a defensible-but-wrong ledger read — fixture ledger states could be more explicit; estimate was ~$20, actual $12.38 (short artifacts).

### 2026-08-02 — plan-review-luna-vs-sol exact-effort rerun (`results-rerun-exact-effort/`) — retain Sol/high

- Setup: run `msbgjuce-u6ktaq`; identity gate `msbghuzk-8o2ot0`; exact A `openai-codex/gpt-5.6-sol`/high versus B `openai-codex/gpt-5.6-luna`/xhigh; four frozen hardened fixtures from Luna-max round 6; 5 samples/cell; 40 candidates; exact Opus/Sol/Gemini judge panel, all high. New output only; no Kimi, aliases, fallback, or Gemini non-judge use. Estimate stated before launch: **$25–45**.
- Identity: persisted dry-pass and full-run child records prove exact provider/model/effective effort for both candidates and all judges. Full run completed with 44 agents. Full persisted spend: **$15.11474853**, **13,793,890 tokens**; generation tokens A/B **2,702,386 / 2,852,786**. 40 candidate sidecars, 3 judge JSONs, mapping links, and all JSON files validated.
- Results: quality A/B **4.380/4.090**; defect-recall score **4.433/3.650**; raw seeded coverage **0.881/0.790**; blocker recall **1.000/0.967**; precision **4.583/4.533**; severity calibration **3.567/3.117**; anchoring **4.667/4.600**; slop **4.650/4.550**. A's +0.290 quality gap is below the larger within-arm spread (0.733), so no declared quality winner; Luna fails the no-blocker/no-overall-recall-regression gate. Nominal composite favors B **0.818/0.788** on supplied price/speed, but quality dominates Tier 3 and composite cannot overturn the gate.
- Decision: retain Sol/high for plan review; no template/production pin changes; do not run downstream `luna-max-vs-sol-plan-review`. Central passthrough audit updated with fresh exact-effort evidence. Caveats: full-run token/cost are persisted, but per-artifact generator cost is unavailable; duration uses integer-resolution timing sidecars; judge disagreement spans >=2 on 15 cells, concentrated in severity.

### 2026-08-02 — sol-thinking-level exact-effort rerun (`results-rerun-exact-effort/`) — retain Sol/high

- Setup: identity gate `msbilrfo-k7hizn`; full workflow `msbiofge-s5m90y`; exact A `openai-codex/gpt-5.6-sol`/high versus B the same exact model/xhigh; byte-identical original briefings, three frozen original fixtures, hidden key, 5 samples/cell, and exact judges `anthropic/claude-opus-4-8`/high, `openai-codex/gpt-5.6-sol`/high, `openrouter/google/gemini-3.1-pro-preview`/high. Gemini was judge-only. Expected full-run estimate stated before launch: **$25–40**.
- Identity gate and full-run records prove exact provider/model and effective effort for both candidate arms and all judges; no alias, fallback, clamping, provider substitution, Kimi, or non-judge Gemini use. Full run completed with 34 agents and 30 candidates. Persisted spend: **$24.39588103**, **15,521,038 tokens**, wall-clock about **1,769.8s**; generation tokens A/B **5,236,544 / 7,518,746**.
- Results: A/B overall **4.111/3.973** (B−A −0.138), precision **3.956/3.822**, severity calibration **3.244/2.911**, anchoring **4.311/4.311**, slop **4.044/3.822**. Coarse defect-recall score tied **5.000/5.000** and blocker recall tied **100%/100%**, but judge-weighted raw seeded coverage favored A **0.972/0.961** and B regressed on non-blockers. B was **68% slower** (219.2s vs 130.5s). Composite favored A **0.8444/0.7275** using supplied prices ($3.47/$4.70).
- Decision gate: xhigh did not win load-bearing recall or calibration beyond the larger within-arm spread, and it had an overall raw-recall regression. Smaller quality gaps are directional/parity only; no blocker or overall-recall regression is permitted. Keep Sol reviewer pins at **high** in `template/pi/agents/{seam-plan-reviewer,master-plan-reviewer}.md`; no template/build/install or production-pin changes; do not run unrelated downstream bake-offs.
- Integrity: all result JSON parsed; mapping links resolved for 30 candidates; frozen inputs and historical results remained byte-identical; `node --check` passed for both workflow scripts and `git diff --check` passed. Full report: `tools/bakeoff/bakeoffs/sol-thinking-level/results-rerun-exact-effort/report.md`. Central audit updated to mark the Sol effort question exact-effort measured and high retained.
