# Work order: Sol high vs xhigh after passthrough fix

Read governing bakeoff docs and `tools/bakeoff/audits/2026-08-01-thinking-passthrough-impact.md`.

Decision informed: whether Sol reviewer pins may remain high or move to xhigh in `template/pi/agents/{seam-plan-reviewer,master-plan-reviewer}.md`.

Use the three frozen original sol-thinking fixtures and hidden key, unchanged. A: exact `openai-codex/gpt-5.6-sol`, high; B: exact same model, xhigh. >=5 samples/cell, 3 domains, 3 judges: `anthropic/claude-opus-4-8`, `openai-codex/gpt-5.6-sol`, `openrouter/google/gemini-3.1-pro-preview`. Dry-pass every candidate effort and judge, inspect persisted exact provider/model and effective thinking, fail closed on mismatch/fallback. Preregister: xhigh wins load-bearing recall/calibration beyond SD; null is parity and high remains. Require cost estimate before launch, preserve frozen inputs/original outputs, record per-agent effort/tokens/duration/cost, apply >=3x5x3 and blocker/no-regression gates, append Outcome and ledger/audit link.

## Outcome — 2026-08-02

- Identity gate `msbilrfo-k7hizn` passed: exact Sol high/xhigh candidates and exact Opus/Sol/Gemini judges persisted matching provider/model and effective effort; no fallback, clamping, alias, Kimi, or non-judge Gemini use.
- Full run `msbiofge-s5m90y` completed 30 candidates (3 fixtures × 5 samples × 2 arms), 3 judges, and synthesis in `bakeoffs/sol-thinking-level/results-rerun-exact-effort/`. Persisted spend was **$24.39588103** over 15,521,038 tokens; generation tokens were A 5,236,544 and B 7,518,746. Expected estimate was $25–40.
- A/high led overall quality 4.111 vs B/xhigh 3.973, precision 3.956 vs 3.822, severity calibration 3.244 vs 2.911, and slop 4.044 vs 3.822; coarse recall tied 5.0 and blocker recall tied 100%, but raw seeded-defect coverage favored A 0.972 vs 0.961. B was 68% slower (219.2s vs 130.5s). Composite favored A 0.8444 vs 0.7275.
- Decision gate: xhigh did not win load-bearing recall/calibration beyond within-arm spread and had an overall raw-recall regression. Keep Sol reviewer pins at high; no template or production-pin changes and no downstream bake-off.
- Integrity checks passed: all result JSON parsed, 30 mapping links resolved, frozen fixture/key/rubric/briefing hashes matched pre-run, historical results remained unchanged, workflow scripts checked, and `git diff --check` passed. Ledger entry: `tools/bakeoff/BAKEOFFS.md`; central audit: `tools/bakeoff/audits/2026-08-01-thinking-passthrough-impact.md`.
