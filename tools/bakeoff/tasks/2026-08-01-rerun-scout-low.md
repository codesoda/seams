# Work order: scout effort and model validation

Read governing docs and the central passthrough audit.

Decision informed: whether support scouts may retain exact `openai-codex/gpt-5.6-luna` at low and whether the Luna low/xhigh effort-cliff claim survives. Reuse the three frozen lookup tasks/key unchanged. Run separate one-variable comparisons with >=5 samples/cell: Luna low vs Luna xhigh (same exact model), then model comparison against exact `anthropic/claude-haiku-4-5` low. Use exact three-vendor judges (`anthropic/claude-opus-4-8`, `openai-codex/gpt-5.6-sol`, `openrouter/google/gemini-3.1-pro-preview`) where judging is required, high judge effort.

Dry-pass every candidate model/effort and judge; inspect persisted exact identity and effective thinking; fail closed on alias/fallback/provider mismatch. Preregister: Luna low ties xhigh and beats Haiku on quality/speed/cost; null means no effort cliff or no model win. Apply >=3 domains x >=5 x 3 judges, recall/precision/fabrication gate, state $12–25 estimate before launch, record cost/tokens/duration, preserve frozen inputs, append Outcome and ledger/audit link.
