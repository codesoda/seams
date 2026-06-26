# Verification Policy

**The implementer never runs verification commands directly.** Send a `run_verification` dispatch message to the test-runner with the commands to run. Listen for `verification_result`. Include the results in your seam report.

```json
{"type": "run_verification", "seam_id": "0001", "context": "...", "commands": ["./scripts/cargo-agent.sh fmt", "cargo test -p cadence-providers"]}
```

Default to the smallest verification loop that gives meaningful confidence for the current seam.

## Preferred Order

Run these in order, stopping when confidence is sufficient for the seam's tier and risk:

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

## Reporting

In the seam report, list every command run and its result. If verification was scoped rather than full, state exactly what was and was not covered. If something could not be run, explain why.
