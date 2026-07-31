# STUB — bugatti-driver (P2, EXTERNAL — not this harness)

**Work order**: `tasks/2026-07-31-bugatti-driver-ab.md`.

**Question**: sonnet-5 (incumbent) vs opus-5 medium as the Bugatti inner
agent (`agent-tests/bugatti.config.toml` `agent_args` in cadence).

**Why not this harness**: quality here is suite pass/fail in a live browser
session — no artifact to blind-judge. Run as a Bugatti A/B instead.

**Design**: 3 representative cadence suites — `ftue.test.toml` (OAuth+TOTP),
`stripe-checkout-durability.test.toml` (iframe stress),
one invite-lifecycle suite. 5 runs per suite per model (checkpoint-restored,
same seed data). Score: pass rate, wall time, token spend per passing run,
and failure taxonomy (harness invocation vs app regression vs agent error —
`command_names: []` = harness failure). Context: OSWorld-Verified shows
sonnet-class at/near frontier for computer use with a small opus gap
(83.6 vs 81.5 scaffolded), so expect parity — the question is cost/flakiness.

**Needs**: nothing here — a runbook + results table belong in the cadence
repo next to `agent-tests/`. Record the decision back in BAKEOFFS.md.

**Decision it informs**: `agent_args` model pin in bugatti.config.toml
(also relevant: browser CLI vs agent-browser migration decision).
