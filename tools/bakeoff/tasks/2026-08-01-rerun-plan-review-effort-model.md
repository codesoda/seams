# Work order: Luna versus Sol plan review at exact effort

Read governing docs, the two historical plan-review reports, the existing Luna-max prerequisite, and the central audit.

Decision informed: whether Luna can replace Sol for plan review at production effort, without recall/blocker regression. Run only after Luna-max and Sol-effort identity gates pass. Use the four frozen hardened review fixtures/key unchanged, >=5 samples/cell and 3 domains. Arms must be explicit and preregistered: A exact `openai-codex/gpt-5.6-sol` high; B exact `openai-codex/gpt-5.6-luna` at the effort selected by the completed Luna effort experiment (do not substitute a requested label). Exact three-vendor judge panel: `anthropic/claude-opus-4-8`, `openai-codex/gpt-5.6-sol`, `openrouter/google/gemini-3.1-pro-preview`, high judges.

Dry-pass both candidates and all judges, inspect persisted exact identity/effective effort, fail closed on mismatch/fallback. Preregister: Luna meets recall/blocker gate and quality is within SD; alternative is Sol retains gate. Require >=3x5x3, blocker/no-regression and quality-weighted decision gate, state $25–45 estimate before launch, preserve fixtures/keys and prior outputs, record cost/tokens/duration, append Outcome and update ledger/audit. No Gemini outside judging.

## Outcome

**2026-08-02 — completed exact-effort rerun; retain Sol high.** Disposable workflow `msbghuzk-8o2ot0` proved exact Sol/high, Luna/xhigh, and all three exact judges/high with persisted child environment output. Full workflow `msbgjuce-u6ktaq` completed in the new `results-rerun-exact-effort/` directory: 40 candidates (4 frozen fixtures × 5 samples × 2 arms), 3 judges, and synthesis. Persisted full-run cost was **$15.11474853** across **13,793,890 tokens**; generation tokens were **2,702,386 A / 2,852,786 B**. The pre-launch estimate was $25–45; actual persisted spend was below it.

A Sol/high led B Luna/xhigh on overall quality **4.380 vs 4.090**, defect-recall score **4.433 vs 3.650**, raw coverage **0.881 vs 0.790**, blocker recall **1.000 vs 0.967**, precision **4.583 vs 4.533**, severity calibration **3.567 vs 3.117**, anchoring **4.667 vs 4.600**, and slop **4.650 vs 4.550**. The quality gap (+0.290) was smaller than the larger within-arm spread (0.733), so this is not a declared quality win; however Luna failed the preregistered blocker/no-overall-recall-regression gate. Luna won nominal composite **0.818 vs 0.788** through supplied price/speed, but quality gates dominate and the composite does not overturn the safety result.

Decision: retain exact Sol/high for plan review; do not change templates or production pins; do not run the downstream Luna-max-vs-Sol challenge. Updated the rerun report, ledger, and central passthrough audit; frozen fixtures, key, rubric, historical results, and official artifacts remain unchanged. All generated JSON and mapping links validated; both workflow scripts passed `node --check`; `git diff --check` passed.
