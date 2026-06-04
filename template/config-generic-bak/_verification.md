# Verification Policy

Default to the smallest verification loop that gives meaningful confidence for the current seam.

## Preferred Order

Run these in order, stopping when confidence is sufficient for the seam's tier and risk:

1. **Format check** -- run the project formatter.
2. **Targeted tests** -- tests directly related to the changed code.
3. **Narrow compile/type check** -- scoped to the affected package or module.
4. **Diff check** -- `git diff --check` and `git diff --cached --check` after staging.

## Slow-Path Verification

The following are considered slow-path and should only be run when explicitly appropriate:

- Full test suite across all packages.
- Broad integration sweeps beyond the seam's direct tests.
- End-to-end test suites.

Run slow-path verification:
- At flow boundaries (after completing all seams in a user journey flow).
- Before any PR review request.
- When the seam is Tier 3 and the risk warrants it.
- When explicitly requested.

If a seam appears risky enough that slow-path verification would be valuable, call that out in the seam plan and explain why -- but do not run it until approved.

## Project-Specific Commands

<!-- Customize these for your project. Examples: -->

```
# Format
# npm run format
# cargo fmt
# ruff format .

# Targeted tests
# npm test -- --grep "auth"
# cargo test -p my-crate
# pytest tests/test_auth.py

# Full compile / type check
# npm run typecheck
# cargo check --all-targets
# mypy src/

# Full test suite (slow path)
# npm test
# cargo test
# pytest

# End-to-end tests (slow path)
# npm run e2e
# playwright test
```

## Reporting

In the seam report, list every command run and its result. If verification was scoped rather than full, state exactly what was and was not covered. If something could not be run, explain why.
