# Work order: Luna versus Sol plan review at exact effort

Read governing docs, the two historical plan-review reports, the existing Luna-max prerequisite, and the central audit.

Decision informed: whether Luna can replace Sol for plan review at production effort, without recall/blocker regression. Run only after Luna-max and Sol-effort identity gates pass. Use the four frozen hardened review fixtures/key unchanged, >=5 samples/cell and 3 domains. Arms must be explicit and preregistered: A exact `openai-codex/gpt-5.6-sol` high; B exact `openai-codex/gpt-5.6-luna` at the effort selected by the completed Luna effort experiment (do not substitute a requested label). Exact three-vendor judge panel: `anthropic/claude-opus-4-8`, `openai-codex/gpt-5.6-sol`, `openrouter/google/gemini-3.1-pro-preview`, high judges.

Dry-pass both candidates and all judges, inspect persisted exact identity/effective effort, fail closed on mismatch/fallback. Preregister: Luna meets recall/blocker gate and quality is within SD; alternative is Sol retains gate. Require >=3x5x3, blocker/no-regression and quality-weighted decision gate, state $25–45 estimate before launch, preserve fixtures/keys and prior outputs, record cost/tokens/duration, append Outcome and update ledger/audit. No Gemini outside judging.
