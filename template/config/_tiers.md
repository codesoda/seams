# Approval Tiers

Tiers classify seam risk and determine the approval gate. They apply to both seam plans (before implementation) and seam reports (after implementation).

Every tier still requires:
- A seam plan, reviewed by the reviewer agent.
- A seam report (if code changed), reviewed by the reviewer agent.
- Staged review before commit.

The tier determines **when the human is involved**, not whether review happens at all.

## Tier 1 -- Docs / Config / Test-Only

**Examples**: Import path fixes, doc and plan progress notes, test file renames, .gitignore and harness config, bugatti test-only changes.

**Plan gate**: Implementer and reviewer agree, implementation starts automatically.

**Report gate**: Reviewer approves, commit proceeds. Human reviews asynchronously.

**Verification**: After commit, run short bugatti regression (`bugatti test github-oauth-canonical-only.test.toml`) in the background. If it fails, stop and flag immediately.

## Tier 2 -- Mechanical No-Behavior-Change

**Examples**: Mechanical code moves with no behavior change, PR review cleanup, new integration tests that do not alter runtime code.

**Plan gate**: Implementer and reviewer agree, implementation starts automatically.

**Report gate**: Reviewer approves, commit proceeds. Human reviews asynchronously. If the human spots an issue later, it is flagged and addressed in a follow-up seam.

**Verification**: All fast-path verification must pass (cargo test for affected crates + relevant bugatti). After commit, run short bugatti regression in the background.

## Tier 3 -- Behavior / Schema Change

**Examples**: Auth flow behavior changes, schema migrations, resolution logic changes, anything that changes what the database looks like after a user action, billing or payment logic, permission changes.

**Plan gate**: Reviewer approves the plan, then the coordinator asks the human for explicit approval before implementation begins.

**Report gate**: Reviewer approves the report, then the coordinator asks the human for explicit approval before commit.

**Verification**: Full verification including cargo test for affected crates + bugatti as part of verification before staging. Full FTUE at flow boundaries.

## Default

If unsure which tier applies, default to Tier 3.

The reviewer also critiques the tier classification. If the implementer says Tier 2 but the reviewer thinks it should be Tier 3, that disagreement surfaces before anything is committed.
