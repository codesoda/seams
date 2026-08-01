# Work order: Luna xhigh vs max after passthrough fix

Read `../AGENTS.md`, `../README.md`, `../BAKEOFFS.md`, the existing `2026-08-01-luna-max-review-effort.md`, and the central audit `../audits/2026-08-01-thinking-passthrough-impact.md`.

Decision informed: whether `template/pi/agents/seam-report-reviewer.md` should move Luna from xhigh to max and whether the Tier-3 plan-review challenge may open.

Use only frozen `bakeoffs/hard-review-fixtures/tasks-v2-round6/` fixtures/key/rubric; do not edit them. Candidate A is exact `openai-codex/gpt-5.6-luna`, xhigh; B is exact same model, max. >=5 samples/cell and >=3 task domains (all four frozen fixtures). Use exact judge panel: `anthropic/claude-opus-4-8`, `openai-codex/gpt-5.6-sol`, `openrouter/google/gemini-3.1-pro-preview`; judge high unless preregistration says otherwise. Dry-pass both candidate efforts and all judges; inspect persisted model/provider/effective thinking before generation. Fail closed on aliases, fallback, or missing persisted `thinking`.

Preregister: max improves recall/blocker coverage enough to exceed the larger within-cell SD and quality-weighted gate; null is parity/no gate. Record identity, effort, tokens, duration, and cost. Decision gate: no pin change unless >=3 domains x >=5/cell x 3 judges, effort identity passes, and quality gap exceeds SD with no blocker regression. State cost estimate before launch. Append Outcome, update ledger, preserve all artifacts, and link the audit.

## Outcome

**2026-08-02 — completed; keep Luna `xhigh`.** Dry-pass workflow
`msanxrga-3rbae9` persisted exact candidate identity
`openai-codex/gpt-5.6-luna` with effective `xhigh` and `max`, plus the exact
three-vendor judge panel at effective `high`. The resumed run generated 40
final candidates across all four frozen round-6 fixtures (5 samples per arm
and fixture) and used all three judges. Judge 3's five stale rows (candidates
28, 30, 37, 38, 40) were excluded cell-wise because it scored pre-repair
stubs; no final candidate was excluded and every final artifact retained at
least two valid judge scores.

Corrected results: quality A/B `4.035/4.132` (max +0.097, within larger SD
0.223); recall `3.167/3.767` (max +0.600, within larger SD 0.634); empirical
coverage `0.9245/0.9401`; blocker recall `0.967/0.958`; precision
`4.475/4.333`; mean generation duration `137.2/211.1s`; mean generation
tokens `131,913/143,911`; mean generation cost `$0.0805/$0.0878`. The
quality-weighted gate did not clear: gains did not exceed spread, no
categorical xhigh failure was repaired, blocker recall did not improve, and
max was slower with precision regression. Keep the report-reviewer pin at
xhigh; make no template changes. The downstream Luna-max-vs-Sol plan-review
bake-off is not warranted and was not run.

Known persisted workflow spend is `$10.78991644` (identity `$0.27393929`,
completed resume `$8.00831741`, synthesis `$2.50765975`). Aborted generation,
repair, and judge records lack aggregate `tokenUsage.cost`; the report records
at least `$16.05` including completed child work from those records. Original
blocked-run artifacts remain preserved under
`bakeoffs/luna-max-review-effort/results-run1/`. See `results/report.md`,
`results/mapping.json`, and audit `audits/2026-08-01-thinking-passthrough-impact.md`.
