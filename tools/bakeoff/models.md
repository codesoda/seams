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
- Model availability and pricing must be rechecked immediately before a run.
  These bake-offs use synthetic/fake artifacts only, so ZDR is not required for
  the registered shadow runs. If a future run includes proprietary artifacts,
  require a currently available ZDR endpoint, enforce ZDR routing, and stop if
  the policy cannot be proven.

## Registry

| Family | Exact route(s) | Approved use | Nuance |
|---|---|---|---|
| Luna | `openai-codex/gpt-5.6-luna` | Approved generation/review roles where pinned | Direct OpenAI subscription route; verify effective effort in the persisted run record. |
| Sol | `openai-codex/gpt-5.6-sol` | Approved plan-review roles and official judging | Direct OpenAI subscription route; verify effective effort in the persisted run record. |
| Anthropic Opus 5 | `anthropic/claude-opus-5` | Approved planner generation and bake-off synthesis where explicitly pinned | Direct Anthropic subscription route; current seam-planner pin is medium; verify effective effort in persisted run records. |
| Anthropic Opus 4.8 | `anthropic/claude-opus-4-8` | Official frontier judging | Direct Anthropic subscription route; exact identity required. |
| Gemini 3.1 Pro Preview | `openrouter/google/gemini-3.1-pro-preview` | Official frontier judging only | OpenRouter route; exact identity and ZDR policy must be verified per run. |
| Kimi K3 | `openrouter/moonshotai/kimi-k3` | **Not scoped / do not use** | Tested as a shadow judge, but removed from the active registry. See the excluded-model note below. |

## Excluded models

### Kimi K3 — `openrouter/moonshotai/kimi-k3`

Kimi K3 was tested as a synthetic-data shadow judge on 2026-08-02. It showed
useful blocker/defect-recall signal, but effort clamping and structured-output
/ response-format reliability were not adequate for the current bake-off
harness. It is **not considered for testing at this time**. Do not use this
model, including as a shadow judge, unless the user specifically instructs us
to do so.

## Effort identity gate

Before any effort-sensitive run, launch a disposable workflow against the exact
route at every supported effort. Inspect the persisted run record and child
output for provider, model, and effective reasoning level. Fail closed on an
alias, provider mismatch, fallback, clamping, unavailable route, or missing
effort persistence. Record the run ID and cost in the relevant bake-off ledger
and audit.
