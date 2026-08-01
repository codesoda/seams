# Work order: Sol high vs xhigh after passthrough fix

Read governing bakeoff docs and `tools/bakeoff/audits/2026-08-01-thinking-passthrough-impact.md`.

Decision informed: whether Sol reviewer pins may remain high or move to xhigh in `template/pi/agents/{seam-plan-reviewer,master-plan-reviewer}.md`.

Use the three frozen original sol-thinking fixtures and hidden key, unchanged. A: exact `openai-codex/gpt-5.6-sol`, high; B: exact same model, xhigh. >=5 samples/cell, 3 domains, 3 judges: `anthropic/claude-opus-4-8`, `openai-codex/gpt-5.6-sol`, `openrouter/google/gemini-3.1-pro-preview`. Dry-pass every candidate effort and judge, inspect persisted exact provider/model and effective thinking, fail closed on mismatch/fallback. Preregister: xhigh wins load-bearing recall/calibration beyond SD; null is parity and high remains. Require cost estimate before launch, preserve frozen inputs/original outputs, record per-agent effort/tokens/duration/cost, apply >=3x5x3 and blocker/no-regression gates, append Outcome and ledger/audit link.
