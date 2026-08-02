# Thinking-passthrough impact audit — 2026-08-01

## Executive summary

`pi-dynamic-workflows` before `43bc685` did not forward workflow
`agent(..., { thinking })` to Pi's `createAgentSession({ thinkingLevel })`.
Commit `43bc685395d79d1e8c57f4dd3024069f517a8b31` adds that forwarding and
persists each child's effective `thinking` in the workflow run record.

The fresh disposable verification run `msan99px-i2hm9t` used exact
`openai-codex/gpt-5.6-luna`, and five children requested low, medium, high,
xhigh, and max. Every child printed matching `PI_MODEL=gpt-5.6-luna`,
`PI_PROVIDER=openai-codex`, and `PI_REASONING_LEVEL`; the run record persists
matching per-agent `model` and `thinking`. Total: 123,623 tokens, 12.693s
wall-clock, $0.0151092. No Gemini was used. Persisted verification detail:

| child | requested/effective | model | provider | tokens | duration |
|---|---|---|---|---:|---:|
| verify low | low / low | `openai-codex/gpt-5.6-luna` | `openai-codex` | 24,613 | 12.693s |
| verify medium | medium / medium | `openai-codex/gpt-5.6-luna` | `openai-codex` | 24,611 | 12.693s |
| verify high | high / high | `openai-codex/gpt-5.6-luna` | `openai-codex` | 24,670 | 12.693s |
| verify xhigh | xhigh / xhigh | `openai-codex/gpt-5.6-luna` | `openai-codex` | 24,790 | 12.693s |
| verify max | max / max | `openai-codex/gpt-5.6-luna` | `openai-codex` | 24,939 | 12.693s |

Pi exposes cost at the workflow-run level, not as a per-child field here;
the authoritative aggregate cost is $0.0151092 (123,623 total tokens).

The historical conclusion is narrower than the original ledger wording:
pre-fix workflow records prove requested model identity but generally do not
prove effective effort. The one instrumented pre-fix Luna-max run
`msam7fsn-nx54c1` directly observed `PI_REASONING_LEVEL=high`; that is evidence
for an observed default, not proof that every old child used high. Native Pi
sessions and direct Agent-tool runs are not the affected workflow path; the
repository code directly creates Pi sessions in `src/agent.ts`, while the
historical direct smoke/judge executions have independent session evidence.

No historical fixture, answer key, rubric, candidate, mapping, or judge output
was changed. Original statistics remain preserved. Effort-sensitive pins are
provisional until the reruns listed below.

## 2026-08-02 Kimi K3 passthrough evidence

A fresh disposable workflow `msbe4m8a-829z19` tested exact
`openrouter/moonshotai/kimi-k3` at low, medium, high, xhigh, and max. The
persisted workflow record confirms exact provider/model and effective effort
for low, medium, and high, but records **high** as the effective effort for
both requested xhigh and max. The child outputs independently printed the same
values. Total: 132,375 tokens, 16.9s wall-clock, **$0.3641706**.

| requested | persisted effective | provider/model | result |
|---|---|---|---|
| low | low | `openrouter/moonshotai/kimi-k3` | pass |
| medium | medium | same | pass |
| high | high | same | pass |
| xhigh | **high** | same | **clamped; fail closed** |
| max | **high** | same | **clamped; fail closed** |

This is direct post-fix evidence that model identity persistence can be exact
while effort passthrough still clamps for a model. No Kimi shadow judging was
run. The K3 route is listed and priced by OpenRouter, but its sole Moonshot
provider has no visible ZDR tag; OpenRouter's `zdr: true` request filter would
be required and was not exercised by this identity-only workflow. Therefore
no K3 model was added to enabled/scoped configuration and no proprietary
artifacts were sent to it.

## Fix and affected window

The parent of the fix is `b98c06f79651ec6511b26e60dcc015ccbaa5359f`.
The parent has no `thinking` field in `AgentRunOptions` and no
`thinkingLevel` spread at the `createAgentSession` call. The fix adds:

- call-site > agent-definition > session-default precedence;
- `thinkingLevel: options.thinking` forwarding without normalization;
- effective-thinking callbacks, display state, and persisted run state; and
- runtime, registry, and manager tests.

Relevant source locations in the dynamic-workflows repository are
`src/workflow.ts:408-522`, `src/agent.ts:452-474`, and
`src/run-persistence.ts`; the parent diff is recorded by commit `43bc685`.
Historical run JSON does not record the loaded extension commit or dependency
lock revision, so an exact package revision per old bake-off cannot be proven.
The committed fix package is version 2.11.0 with Pi dependencies 0.78.0; the
current local install is separately observed at 0.80.6/host Pi 0.83.0. This is
why the audit uses persisted behavior and conservative labels rather than
assuming source revision from date.

## Evidence vocabulary

- **Proven:** directly present in a persisted run/session or source diff.
- **Inferred:** consistent with code and observed defaults, but not persisted
  for that historical cell.
- **Unknown:** cannot be reconstructed; requested config is never treated as
  execution proof.

For every pre-fix explicit effort below, the minimum claim is: **requested
effort was not enforced; effective effort is unproven**. Where relevant, model
comparisons can survive at an unknown common/default effort; an effort pin
cannot.

## Complete run matrix

All rows with the generic `tools/bakeoff/workflow.js` mechanism are pre-fix
workflow executions unless explicitly noted. Their run JSON generally has
`thinking: null` for every agent. Candidate/judge counts are from the frozen
configs and reports; no requested value is promoted to effective evidence.

| Experiment / run(s) | Mechanism; requested candidate/judge effort | Load-bearing variable and identity | Impact / action |
|---|---|---|---|
| writing-style-vs-ste `ms6ntkk5-tdiwtq`, `ms6pai5n-clh10n` | workflow; no explicit candidate effort; default Fable judges | Prompt/style only; actual model recorded as Fable, effort not load-bearing | **Valid** for its narrower prompt/style conclusion. 4 candidates total, 6 judge executions/run. Hybrid decision retained. |
| plan-review-luna-vs-sol run 1 `ms870tzg-zawmyn` | workflow; Sol high vs Luna xhigh; 6 candidates, 3 judges | Model and effort were both configured variables; exact models persisted, efforts not | **Likely valid but mislabeled** for model evidence at an unproven common/default effort; run 1 was already directional/underpowered. No xhigh claim. |
| plan-review-luna-vs-sol run 2 `ms880jt9-fnec9x` | workflow; Sol high vs Luna xhigh; 30 candidates, 3 judges | Same; model identities persisted, all `thinking` absent | **Likely valid but mislabeled** for model choice only at actual/common effort. The Luna xhigh effort and any production effort conclusion are unsupported. Re-run exact model/effort before using the result for an effort or replacement pin. |
| severity-calibration-prompt `ms8iq9gb-uq6mhw` | workflow; same Sol high model/effort, prompt A/B; 30 candidates, 3 judges | Prompt was tested, effort was not | **Valid, narrowed** prompt conclusion: the severity bullet backfired at the actual common effort. Do not infer a high-effort result or change the no-ship decision. |
| calibration-v2 `ms8lppo9-6z1mwf` | workflow; same Sol high model/effort, prompt A/B; 40 candidates, 3 judges | Prompt was tested, effort was not | **Valid, narrowed**: demotion prompt backfired and hardness gate fired at actual common effort. No severity pin change; recall-dependent future claims need rerun. |
| report-review-fixture `ms8j1pnu-vjyxwr` | workflow; Sol high vs Luna xhigh; 30 candidates, 3 judges | Model and effort configured; only model identity proven | **Likely valid but mislabeled** for model choice at common/default effort. Luna omission weakness and composite survive only at that effort; Luna xhigh pin is provisional. |
| planner-opus-vs-fable `ms8ma168-ck2m2d` | workflow; Opus high vs Fable xhigh vs Opus medium; 15 candidates, 3 judges | Model and effort confounded in requested design; exact Anthropic models recorded, effort absent | **Likely valid but mislabeled** for the model comparison at common/default effort. The fable→opus model decision can stand narrowly; high/medium pin and downgrade-held effort claims are unsupported. |
| reporter-budget `ms8mava8-r1i9t1` | workflow; Opus low vs Haiku low vs Sonnet low; 45 candidates, 3 judges | Model comparison; low was not proven | **Likely valid but mislabeled** for model choice at common/default effort. The opus model recommendation survives narrowly; reporter `low` pin is provisional. |
| planner-thinking-discovery `ms9hkss9-s81wvx` | workflow; Opus high vs Opus medium; 30 candidates, 3 Sol judges | Effort is the tested variable | **Decision-invalidating** for the high/medium discovery-effort question and the medium pin. Preserve parity/composite statistics; rerun after fix. |
| ensemble-review `ms9s6sf7-4lqv9g` + `ms9tpuax-ny1i4o` | workflow; Sol-high solo vs Sol-high + Luna-xhigh + Haiku-low merge; 40 artifacts, 3 judge cells after correction | Pipeline/model composition; every requested effort unproven; original Gemini judge was actually duplicate Sol | **Partially invalid.** Corrected three-vendor judging fixed judge identity, and solo-vs-union evidence survives narrowly at a common/default effort. It cannot validate high/xhigh/low pins. Keep original statistics and corrected verdict; rerun only if effort-specific pipeline economics are load-bearing. |
| sol-thinking-level `ms8ir3x7-icmf6d`; exact rerun `msbiofge-s5m90y` | pre-fix workflow; then post-fix exact Sol high vs xhigh; 30 candidates, 3 judges | Effort is the tested variable | **Exact rerun valid.** A/high retained: xhigh failed recall/calibration gate and regressed raw overall recall; persisted effective effort and identity proven. |
| scout-model `ms8feyt7-z5nfop` | workflow; Haiku low vs Luna xhigh vs Luna low; 45 candidates, 3 judges | Model and Luna effort cliff both tested | **Partially invalid.** Luna-vs-Haiku model evidence survives narrowly at common/default effort; Luna low vs xhigh effort-cliff result and scout-low pin are unsupported. Rerun actual low scout panel. |
| google-frontier-judge-selection `msa9wtla-nji5tv`, `msa9zo9p-vvgla2`, valid external session `019fbd8b-ab3e-7ccf-99ac-cdb95db27f18` | Direct/session-based judging, exact OpenRouter Gemini IDs, high; no generic bakeoff workflow | Judge identity and high are persisted in session evidence; not the affected workflow path | **Valid** for the provisional Gemini panel selection and corrected ensemble judge. Gemini remains judge-only. |
| hard-review-fixtures smoke/v2 rounds | Direct Agent-tool generations, 54 Sol-high generations, no workflow run record, hand-scored | Fixture construction/calibration, not a production effort A/B | **Valid/unaffected mechanism**, subject to its stated smoke/hand-score caveats. No pin claim. |
| luna-max-review-effort `msall93v-bfxxiv`, `msam7fsn-nx54c1` | Workflow identity/dry passes only; Luna xhigh vs max; no candidates/judges | Effort was load-bearing; second pass directly printed max request → effective high | **Decision-invalidating / harness-blocked**, correctly stopped before generation. Retry after post-fix persistence proof. |
| report-reviewer-omission-nudge / luna-max-vs-sol-plan-review | No generation yet; queued prerequisites | Would use Luna effort as load-bearing | **Blocked/provisional.** Do not execute until exact effort dry pass and the prerequisite reruns are complete. |

### Counts

There are **14 historical generic-workflow bakeoff run records** in the
completed/attempted result sets above (the ensemble has two records), plus two
Luna identity-only workflow passes. Of the 14, 10 have effort-sensitive
candidate arms and are affected for effort claims; 3 are prompt/model
comparisons whose narrower conclusions can survive at an unknown common effort;
one (writing style) did not configure effort. The direct Google judging and
54-generation fixture smoke are unaffected by this workflow bug. No historical
candidate or judge output is deleted.

## Current-pin provenance

| Pin family | Current template pin | Provenance after audit |
|---|---|---|
| `seam-plan-reviewer`, `master-plan-reviewer` Sol model | `openai-codex/gpt-5.6-sol` | **Supported for model choice only** by model bakeoffs at unproven common effort; effort pin **provisional**. |
| Sol reviewer effort | `high` | **Supported by exact post-fix A/B** `msbiofge-s5m90y`; xhigh failed the recall/calibration/no-regression gate. |
| `seam-report-reviewer` Luna model | `openai-codex/gpt-5.6-luna` | **Supported for model choice only** at unproven common effort; rerun required for effort-specific claim. |
| Luna report-reviewer effort | `xhigh` | **Provisional**; report-review and plan-review effort evidence is unproven. |
| planner/scoper Opus model | `anthropic/claude-opus-5` | **Supported for model choice only** by model comparison at common/default effort. |
| planner/scoper effort | `medium` | **Provisional**; planner-thinking-discovery decision is invalidated. |
| reporter Opus model | `anthropic/claude-opus-5` | **Supported for model choice only** at common/default effort. |
| reporter effort | `low` | **Provisional**; low was requested but not proven. |
| support scouts Luna model | `openai-codex/gpt-5.6-luna` | **Supported for model choice only** at common/default effort. |
| support scout effort | `low` | **Provisional**; scout-model's low/xhigh comparison is invalidated. |
| Haiku verifier/e2e/github | `anthropic/claude-haiku-4-5`, medium | No affected bakeoff evidence; **unverified by this audit**, not automatically changed. |
| coordinator | Opus medium | No affected bakeoff evidence; **unverified by this audit**, not automatically changed. |

No template pin is automatically reverted. A model result at the wrong/common
effort does not validate a production effort pin.

## Surviving conclusions

Retain the original reported statistics and these narrowed conclusions:

1. Hybrid writing style remains the chosen style; no effort variable was tested.
2. Prompt A/B results for severity-calibration and calibration-v2 remain valid
   at their shared actual/default effort and still do not justify shipping the
   tested severity prose.
3. Model identity comparisons (Sol vs Luna report/plan review, Opus vs Fable,
   reporter models, and Luna vs Haiku scouts) are usable only as model evidence
   at an unproven common/default effort unless covered by a fresh exact-effort
   rerun. The Sol reviewer effort pin is now validated by `msbiofge-s5m90y`.
   Other effort-specific pins remain provisional.
4. Corrected three-vendor Gemini judging remains valid and the corrected
   ensemble decision remains Sol solo, narrowly scoped to the actual efforts.
5. Invalidated: Sol high-vs-xhigh effort decision, Opus high-vs-medium effort
   discovery decision, Luna low-vs-xhigh effort cliff, all Luna-max quality
   conclusions, and every effort-specific production pin claim.

## Prioritized rerun plan and cost bands

No expensive bakeoff was run in this audit. Cost bands include candidate and
three-judge load and must be restated by the executing session.

1. **Luna xhigh vs max review effort** — four frozen hard fixtures, >=5/cell,
   exact three-vendor panel; **$25–45**. This unblocks the plan-review
   challenge question. Work order: `../tasks/2026-08-01-luna-max-review-effort.md`
   (update/re-execute after identity dry pass).
2. **Sol high vs xhigh effort** — three frozen fixtures, >=5/cell, same panel;
   **$25–40**. Reopens the Sol reviewer pin.
3. **Opus high vs medium with live discovery** — three discovery-inclusive
   tasks, >=5/cell, same panel; **$100–130** (cache-heavy prior run was
   $116.20). Reopens planner medium.
4. **Luna low scout validation** — three lookup tasks, >=5/cell, Haiku-low,
   Luna-low, and Luna-xhigh as a model/effort design with one variable per
   comparison; **$12–25**. Reopens scout low and the effort-cliff claim.
5. **Reporter model at actual low** — three fixed evidence packs, >=5/cell,
   Opus/Haiku/Sonnet all proven low; **$12–25**. Revalidates the reporter low
   pin without conflating model and effort.
6. **Luna-vs-Sol plan review at exact surviving pins** — three hard fixtures,
   >=5/cell, exact effort dry passes and same panel; **$25–45**, only after
   items 1–2. This is the minimum rerun for any Luna-vs-Sol effort-specific
   replacement claim.
7. **Report-review fixture at exact effort** — three frozen report fixtures,
   >=5/cell, same panel; **$12–25**. This is separate from plan review because
   the prior report-review decision was made on the actual report job.

The omission-nudge experiment should remain queued after the report-review
rerun; it is a prompt A/B, not a reason to spend before its Luna effort
prerequisite is proven. The max-vs-Sol plan review remains blocked until the
max effort gate passes.

## Caveats

- Historical run JSON does not persist the dynamic-workflows commit, package
  lock, or effective effort for old agents. Exact old effort cannot be
  reconstructed.
- One pre-fix instrumented Luna-max child observed `high`; do not relabel all
  old runs high from that observation.
- The generic workflow implementation is not the native Pi Agent tool. No
  historical direct Agent-tool bakeoff record was found in the workflow ledger;
  direct fixture and Google sessions have separate evidence and were not
  affected by this specific missing workflow spread.
- Existing reports may describe requested effort as setup; those statements
  remain historical setup facts, not execution proof.
- Cost records for some paused Anthropic runs are under-recorded, as already
  documented in their original task Outcomes.

## Files changed by this audit

- `tools/bakeoff/audits/2026-08-01-thinking-passthrough-impact.md`
- `tools/bakeoff/BAKEOFFS.md`
- dated rerun work orders under `tools/bakeoff/tasks/`, including
  `2026-08-01-rerun-report-review-effort-model.md`
- dated correction notes appended to affected task/report bookkeeping

No files under `/Users/chrisraethke/projects/pi-dynamic-workflows` were
modified or staged.

## Luna max rerun outcome — 2026-08-02

The registered Luna `xhigh` versus `max` rerun completed after the passthrough
fix. Persisted dry-pass workflow `msanxrga-3rbae9` proved exact
`openai-codex/gpt-5.6-luna` with effective `xhigh` and `max`, and the exact
Anthropic/OpenAI/OpenRouter Gemini judge panel with effective `high`. The run
used 40 final candidates across all four frozen round-6 fixtures, five samples
per cell, and three judges. A stale Gemini result for five cells was excluded
cell-wise after repair; no candidate was excluded and all final artifacts had
at least two valid judge scores.

Corrected quality was 4.035 versus 4.132, recall 3.167 versus 3.767, empirical
coverage .9245 versus .9401, blocker recall .967 versus .958, and precision
4.475 versus 4.333 for xhigh versus max. Recall and quality gains were below
the larger within-cell SD; max also cost 9% more generation tokens and took
54% longer, with a precision regression. The quality-weighted promotion gate
failed. The report-reviewer pin remains Luna `xhigh`; no template change was
made, and the downstream Luna-max-vs-Sol plan-review bake-off was closed as
not warranted without running it.

Known persisted spend is $10.78991644; aborted generation/repair/judge records
lack aggregate cost, so the report and task Outcome preserve a lower bound of
at least $16.05 rather than claiming an exact end-to-end total.

## Plan-review exact-effort rerun outcome — 2026-08-02

Fresh identity workflow `msbghuzk-8o2ot0` and full workflow `msbgjuce-u6ktaq` now prove the previously unsupported plan-review effort claims. Exact Sol/high and Luna/xhigh candidate arms, plus exact Anthropic Opus/high, OpenAI Sol/high, and OpenRouter Gemini 3.1 Pro Preview/high judges, were persisted with matching effective effort; no aliases, fallback, clamping, provider mismatch, Kimi, or non-judge Gemini use occurred.

The four-fixture, 5-sample/cell rerun completed in `tools/bakeoff/bakeoffs/plan-review-luna-vs-sol/results-rerun-exact-effort/`. Sol led Luna on quality (4.380 vs 4.090), defect-recall score (4.433 vs 3.650), raw coverage (.881 vs .790), and blocker recall (1.000 vs .967). The quality gap is below the larger within-arm spread, so it is not a declared quality win; Luna nevertheless fails the preregistered no-blocker/no-overall-recall-regression gate. Its nominal composite lead from supplied price/speed does not override the Tier-3 quality gate. Decision: retain Sol/high for plan review and do not run the downstream Luna-max-vs-Sol challenge.

Persisted full-run spend is $15.11474853 across 13,793,890 tokens; generation tokens are 2,702,386 Sol and 2,852,786 Luna. This fresh evidence changes the audit's plan-review row from “effort unproven” to “exact Sol/high and Luna/xhigh measured; Sol retained on recall gate.” Other effort-sensitive pins remain governed by their own rerun tasks.

## Sol effort rerun outcome — 2026-08-02

The required disposable identity/effort workflow `msbilrfo-k7hizn` passed before generation: exact `openai-codex/gpt-5.6-sol` high and xhigh, plus exact Anthropic Opus high, Sol high, and OpenRouter Gemini 3.1 Pro Preview high, all persisted matching effective effort. Full workflow `msbiofge-s5m90y` then completed the three frozen original fixtures at 5 samples/cell with 30 candidates and 3 judges. No aliases, fallback, clamping, provider substitution, Kimi, or non-judge Gemini use occurred.

A/high led B/xhigh on overall quality **4.111/3.973**, precision **3.956/3.822**, severity calibration **3.244/2.911**, and slop **4.044/3.822**; anchoring tied **4.311/4.311**. Coarse recall tied **5.000/5.000** and blockers tied **100%/100%**, but judge-weighted raw seeded coverage favored A **.972/.961** and B regressed on non-blockers. B was 68% slower (**219.2s/130.5s**). Composite favored A **.8444/.7275**. The quality gaps were within larger observed spreads, so they are directional; nevertheless xhigh has no load-bearing recall/calibration win and fails the no-overall-recall-regression gate.

Persisted full-run spend was **$24.39588103** across **15,521,038 tokens** (wall-clock about 1,769.8s); generation tokens A/B were **5,236,544/7,518,746**. Decision: retain Sol reviewer `high`; no template or production-pin change. The rerun report is `tools/bakeoff/bakeoffs/sol-thinking-level/results-rerun-exact-effort/report.md` and the task/ledger carry the integrity evidence.
