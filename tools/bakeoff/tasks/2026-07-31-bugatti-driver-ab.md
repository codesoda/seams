# Task: Bugatti driver-model A/B (sonnet-5 vs opus-5 medium)

**Status**: open
**Priority**: P2 — external: runs in `~/projects/cadence`, NOT this harness.
The bake-off workflow measures single-artifact quality; browser-suite
driving is a live multi-step tool-use job, so the instrument is Bugatti
itself (AGENTS.md "pick the right instrument").
**Read first**: `tools/bakeoff/AGENTS.md` (statistical floor + interpretation
flags still apply), `tools/bakeoff/BAKEOFFS.md` (backlog row bugatti-driver),
`~/projects/cadence/agent-tests/AGENTS.md` and `README.md` (suite inventory,
run conventions), `~/projects/cadence/agent-tests/bugatti.config.toml`.

## The question

Is `anthropic/claude-sonnet-5` the right Bugatti driver, or does opus-5
medium pay for itself in fewer false failures / less flake-retry cost?
The pin under test: `agent-tests/bugatti.config.toml` → `agent_args =
["--model", "anthropic/claude-sonnet-5"]`.

## Design

- **One variable**: the `--model` value in `bugatti.config.toml`. Everything
  else (system prompt block, checkpoint scripts, env) byte-identical. Change
  it per-arm via a temporary edit; restore after (or use a per-run override
  flag if bugatti supports one — check `bugatti --help` first).
- Variants: A = `anthropic/claude-sonnet-5` (incumbent); B =
  `anthropic/claude-opus-5` with medium thinking (confirm the exact
  agent_args spelling bugatti passes through before running).
- Suites (3 domains, per the floor): `ftue.test.toml` (long FTUE flow),
  `_stripe-checkout.test.toml` (payment flow), and
  `selected-member-invite-lifecycle.test.toml` (invite/selector flow, DB
  assertions). 5 runs per suite per arm = 30 suite-runs total.
- Environment discipline: run from `agent-tests/` per its AGENTS.md;
  checkpoint save/restore between runs; alternate A/B runs (ABABAB…) rather
  than blocks, so app-side drift doesn't confound an arm.

## Measurement (no judges — outcomes are objective)

Per run record: pass/fail, per-step errors, whether any failure was a
**driver false-negative** (test asserts wrong / gives up) vs a real app bug
vs infra (cold-compile timeout — see the 2026-07-31 report-review ledger
entry for the known warm-build mitigation), wall duration, and token cost if
surfaced. Primary metric: driver false-negative rate and flake-retry count;
secondary: duration; tertiary: cost/run.
Read the actual run reports (`agent-tests/.bugatti/runs/<id>/report.md`) —
do not trust pass/fail counts alone; the failure *transcripts* show whether
the driver misread the page or the app misbehaved.

## Decision it informs

The `bugatti.config.toml` model pin (cadence repo, committed there). A pin
change needs: false-negative-rate gap exceeding within-arm spread across all
three suites, or a cost/duration win at quality parity. Record the decision
in the cadence commit AND a ledger entry in seams `BAKEOFFS.md` (the backlog
row lives here even though the run is external).

## Cost

Suite runs are long (FTUE ~500-900s each). 30 runs ≈ several hours
wall-clock; token cost depends on driver — estimate from one pilot run per
arm before committing to the full grid, and state it.

## Bookkeeping

Ledger entry in seams `BAKEOFFS.md` (setup, per-suite table, $, decision,
caveats); flip the bugatti-driver backlog row; append `## Outcome` here.
Restore `bugatti.config.toml` to the winning pin only — no stray edits.

## Pre-registered predictions (score in Outcome)

- Sonnet-5 and opus-5-medium tie on pass rate; opus wins on false-negative
  rate (fewer premature give-ups on slow pages) but loses ≥1.3x on duration.
- The incumbent sonnet-5 pin survives on composite (duration matters for a
  pre-staging gate).
