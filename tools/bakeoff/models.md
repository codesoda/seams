# Bake-off model routing

This is the bake-off model registry and routing policy. Model IDs are exact,
provider-qualified IDs. Never replace one with a fuzzy alias or allow silent
provider fallback.

## Current policy

- **Anthropic and OpenAI models:** use the exact direct subscription routes
  (`anthropic/...` and `openai-codex/...`) when the model is approved for the
  role. Do not route them through OpenRouter.
- **Gemini and Kimi models:** use exact `openrouter/...` routes only for
  frontier judging or an isolated shadow judge. They are not approved for
  candidate generation, merging, scouting, repository work, or other roles.
  A shadow judge remains shadow-only until answer-key accuracy, independence,
  schema reliability, and privacy/retention requirements justify a separately
  approved panel change.
- Model availability, pricing, and endpoint data-retention policy must be
  rechecked immediately before a run. For proprietary artifacts, require an
  endpoint that is currently available and zero-data-retention (ZDR), enforce
  ZDR routing, and stop if the policy cannot be proven.

## Registry

| Family | Exact route(s) | Approved use | Nuance |
|---|---|---|---|
| Luna | `openai-codex/gpt-5.6-luna` | Approved generation/review roles where pinned | Direct OpenAI subscription route; verify effective effort in the persisted run record. |
| Sol | `openai-codex/gpt-5.6-sol` | Approved plan-review roles and official judging | Direct OpenAI subscription route; verify effective effort in the persisted run record. |
| Anthropic Opus | `anthropic/claude-opus-4-8` | Official frontier judging | Direct Anthropic subscription route; exact identity required. |
| Gemini 3.1 Pro Preview | `openrouter/google/gemini-3.1-pro-preview` | Official frontier judging only | OpenRouter route; exact identity and ZDR policy must be verified per run. |
| Kimi K3 | `openrouter/moonshotai/kimi-k3` | Shadow judging only (currently) | OpenRouter lists Moonshot as the provider. In workflow `msbe4m8a-829z19` (2026-08-02), requested `low`, `medium`, and `high` persisted unchanged, while requested `xhigh` and `max` both persisted as effective `high`. **For Kimi K3, `high` is currently the effective ceiling; do not claim xhigh/max.** The route's sole provider had no visible ZDR tag in the provider listing, so no proprietary shadow judging is approved until ZDR-constrained routing is independently verified. |

## Effort identity gate

Before any effort-sensitive run, launch a disposable workflow against the exact
route at every supported effort. Inspect the persisted run record and child
output for provider, model, and effective reasoning level. Fail closed on an
alias, provider mismatch, fallback, clamping, unavailable route, or missing
effort persistence. Record the run ID and cost in the relevant bake-off ledger
and audit.
