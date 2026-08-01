# Work order: planner high vs medium with discovery, fixed passthrough

Read governing bakeoff docs, existing `2026-07-31-planner-thinking-discovery.md`, and the central audit.

Decision informed: whether planner/scoper effort in `template/pi/agents/{master-planner,seam-planner,seam-scoper}.md` should be medium or high. Reuse the three discovery-inclusive frozen task/key domains, without changing fixtures. A: exact `anthropic/claude-opus-5`, high; B: exact same model, medium. >=5 samples/cell, exact three-vendor panel (`anthropic/claude-opus-4-8`, `openai-codex/gpt-5.6-sol`, `openrouter/google/gemini-3.1-pro-preview`), judges high. Dry-pass both candidate efforts and all judges; persisted effective effort is mandatory; no Gemini except the judge panel; fail closed on aliases/fallback.

Preregister: medium is within quality SD and materially cheaper/faster; alternative is high quality lead beyond SD. Decision gate is >=3 domains x >=5 x 3 judges, with trap coverage and overall gaps compared to SD and the prior medium pin changed only if the registered gate selects it. State cost estimate (expect $100–130 due to discovery cache reads), preserve all inputs, record cost/tokens/duration, append Outcome and update ledger/audit.
