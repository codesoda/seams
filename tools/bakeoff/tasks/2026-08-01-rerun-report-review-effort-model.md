# Work order: report-review models at exact effort

Read `../AGENTS.md`, `../README.md`, `../BAKEOFFS.md`, the existing
`bakeoffs/report-review-fixture/` report/config, and
`../audits/2026-08-01-thinking-passthrough-impact.md`.

Decision informed: whether the Luna report-reviewer model pin and its effort
remain valid on the actual seeded-defect report job. Reuse the three frozen
report context-pack/fixture pairs, answer key, and rubric unchanged. Candidate
A is exact `openai-codex/gpt-5.6-sol` at high; candidate B is exact
`openai-codex/gpt-5.6-luna` at the effort selected by the completed Luna effort
gate (do not substitute a requested label). Use >=5 samples/cell, >=3 report
domains, and exact judges `anthropic/claude-opus-4-8`,
`openai-codex/gpt-5.6-sol`, and `openrouter/google/gemini-3.1-pro-preview` at
high.

Dry-pass every candidate model/effort and every judge. Inspect persisted exact
provider/model and effective thinking for each child; fail closed on aliases,
fallback, provider mismatch, or missing effort. Preregister: Luna retains
report recall/precision parity with its cost/speed advantage; alternative is a
quality or omission/blocker regression requiring Sol. Apply >=3 domains x >=5
samples x 3 judges, blocker/no-regression and quality-vs-SD gates. State an
expected $12–25 cost before launch; record tokens, duration, and cost; preserve
all frozen inputs and original outputs; append Outcome and update the ledger
and central audit link. No Gemini outside the approved judge panel.
