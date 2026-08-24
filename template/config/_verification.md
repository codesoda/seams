# Verification Policy

**The verifier owns gate-feeding verification.** The implementer returns the exact commands and which verifier runs them to the coordinator (ordinary unit/integration/sqlx/lint/build → `seam-verifier`; Bugatti/e2e → `seam-e2e-verifier`); the coordinator launches that verifier and routes the results back into the seam report. One carve-out on a multi-slot seam (`commit_slots: N > 1`): the implementer runs each intermediate slot's reviewed check itself with `seams verify --seam <id> --slot c<k>` — the CLI executes that slot's Planned Commits row command verbatim (`--slot` rejects a caller-supplied command), and the captured run-id is the required `--evidence` on the slot's `committed` record, validated at record time. Slot checks are commit-local smoke gates: they never satisfy the verifier-owned extended pass, whose `verified` on a multi-slot seam becomes legal only once all `N-1` intermediate slots are recorded (see the SEAMS Process slot lifecycle).

Default to the smallest verification loop giving meaningful confidence for the seam.

## Preferred Order

Run in order, stopping when confidence suffices for the seam's tier and risk:

1. **Format check** -- `cargo fmt --check`
2. **Targeted tests** -- `cargo test -p cadence-{crate}` for the affected crate(s)
3. **Changed-file test sweep** -- `./scripts/cargo-agent.sh test --changed`
4. **Diff check** -- `git diff --check` and `git diff --cached --check` after staging

## Slow-Path Verification

- **Full cargo suite** -- `./scripts/cargo-agent.sh` (all crates, all tests)
- **Short bugatti regression** -- `bugatti test github-oauth-canonical-only.test.toml`
- **Full FTUE E2E** -- `bugatti test ftue.test.toml`

### When to run slow-path

- **Short bugatti regression**: After every Tier 1 or Tier 2 commit, run in the background. If it fails, stop and flag immediately before starting the next seam.
- **Full cargo suite**: Run `./scripts/cargo-agent.sh` before finishing each user flow and before any PR review request.
- **Full FTUE E2E**: At flow boundaries (after completing all seams in a user flow) and before any PR review request.
- **Tier 3 seams**: Run bugatti as part of verification before staging.

If a seam appears risky enough that slow-path verification would be valuable, call that out in the seam plan and explain why -- but do not run it until approved.

## Bugatti Strategy

**Every seam must consider bugatti.** For each seam, ask:

1. Does this seam change runtime behavior that a bugatti test should assert? If yes, update or extend the relevant bugatti test in the same seam -- not as a follow-up.
2. Does this seam add a new user-visible flow or database state transition? If yes, add bugatti assertions for the expected DB state (correct rows, no duplicates, correct roles/identities).
3. At each user flow boundary (end of Flow 1, Flow 2, etc.), run the full FTUE bugatti test to verify the entire flow end-to-end.

Bugatti runs must be cited with run IDs and evidence paths (e.g., `run 20260407-173627-448-aae3, report at agent-tests/.bugatti/runs/.../report.md`).

### Bugatti invocation (cwd matters)

Bugatti 0.4.x loads `bugatti.config.toml` only from the current working directory. Our config lives at `agent-tests/bugatti.config.toml`, so **every `bugatti test` call must be made from the `agent-tests/` directory** (e.g., `cd agent-tests && bugatti test <suite>.test.toml`). If bugatti is invoked from the repo root, it silently falls back to `Config::default()` — `[commands.reset-db]`, `[commands.ultraman]`, `agent_args`, and the `extra_system_prompt` are all dropped, and every test will fail Phase 0 on "DB is not empty" or missing-services preconditions that the harness commands were supposed to set up. Run metadata under `.bugatti/runs/<run-id>/run_metadata.json` will show `"command_names": []` when this happens — treat that as a hard failure, not a test regression. A future bugatti version may add `--config <path>` (see `codesoda/bugatti-cli#45`); update the examples below to use it once available.

## Project-Specific Commands

```
# Format
cargo fmt --check

# Targeted tests (scope to affected crate)
# Real workspace package names are cadence-* (confirm against crates/*/Cargo.toml).
cargo test -p cadence-api
cargo test -p cadence-db
cargo test -p cadence-github
cargo test -p cadence-domain
cargo test -p cadence-worker
cargo test -p cadence-jobs
cargo test -p cadence-analysis

# Changed-file test sweep
./scripts/cargo-agent.sh test --changed

# Full test suite (slow path)
./scripts/cargo-agent.sh

# Bugatti — always run from agent-tests/ so the harness config is loaded.

# Short bugatti regression (after Tier 1/2 commits)
cd agent-tests && bugatti test github-oauth-canonical-only.test.toml

# Full FTUE E2E (flow boundaries, before PR review)
cd agent-tests && bugatti test ftue.test.toml

# Other bugatti tests
cd agent-tests && bugatti test stripe-checkout-durability.test.toml
cd agent-tests && bugatti test manager-invites-collaborators.test.toml
```

## Integration Test Requirements

- Integration tests for every code change (Rust `#[cfg(test)]` and `crates/*/tests/`).
- Every non-trivial branch in new code must have at least one test exercising it. Untested defensive branches are untested behavior.
- Bugatti E2E assertions for DB state after each user flow (canonical user rows, user_identities, user_orgs with user_identity_id, no duplicates).

## Repair Re-Verification (FR-15)

After a report-round implementation finding (`changes_requested --target implementation`), review outcomes are illegal until the verifier re-runs the extended pass and records a fresh tree-current `verified` with `--evidence <seams-verify-run-id>` on the seam report. `verified` binds the tree hash of the staged/cumulative change — the code fix is what stales it and demands this re-run; report prose edits never do. The only progression record at that stage is that verifier-session `verified` (terminal `superseded` abandonment stays available, as at every pre-handoff stage); the fresh `verified` re-legalizes review (agent reviewer, then the Tier 3 human gate per **Approval Tiers**). Slot-level runs never substitute for this extended pass.

## Reporting

In the seam report, list every command run and its result. If verification was scoped rather than full, state exactly what was and was not covered. If something could not be run, explain why.
