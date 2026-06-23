# Review Process

How seam plans and reports are reviewed for the ai-barometer project.

## Review Tool

Reviews are performed by the reviewer agent via dispatch. The coordinator sends the artifact path and the reviewer reads it alongside the relevant context.

## What the Reviewer Receives

### For Plan Reviews

The reviewer reads:
1. The seam plan file.
2. The plan document (to understand the checklist item's scope and intent).
3. Prior seam plans and reports in sequence (to understand what has already been done).
4. `git log --oneline -20` (to see recent commits).

### For Report Reviews

The reviewer reads:
1. The seam report file.
2. The corresponding seam plan (to understand what was intended).
3. The staged diff (`git diff --cached`).
4. The plan document.
5. Prior seam plans and reports in sequence.

## Review Depth by Tier

### Tier 1 -- Light Review

Focus on:
- Is the tier classification correct? (Could this actually be Tier 2 or 3?)
- Does the scope match the checklist items claimed?
- Are there any obvious errors in the plan or report?

Typical duration: one pass, 1-2 minutes.

### Tier 2 -- Standard Review

Everything in Tier 1, plus:
- Verify claims against the actual diff (for reports).
- Check that the approach is sound and doesn't introduce unnecessary risk (for plans).
- Confirm deferred cleanup markers exist and point to valid checklist items.
- Spot-check code quality in the diff.
- Verify bugatti was considered and appropriate tests were run or planned.

Typical duration: one pass, sometimes a follow-up round. 3-5 minutes.

### Tier 3 -- Deep Review

Everything in Tier 2, plus:
- Trace downstream assumptions through the code that runs after changed blocks.
- Verify transaction and loop consistency (same txn handle for reads/writes, dedup in loops).
- Check for contract changes in API route handlers, Temporal workflow/activity payloads, and webhook handlers (additive vs breaking).
- Validate the risk matrix covers all material scenarios.
- Confirm the test plan is proportionate to the risk.
- Read every changed line in the diff, not just spot-check.
- Verify bugatti tests were updated or extended if runtime behavior changed.

Typical duration: one or two passes with findings. 5-10 minutes.

## Default Review Criteria

These apply to all reviews regardless of tier:

- **Claims accuracy** -- does the artifact say things that are verifiable and true?
- **Scope discipline** -- does the seam stay within its claimed checklist items?
- **Tier classification** -- is the tier correct for what this seam does?
- **Deferred cleanup** -- are all `// TODO @agent: CH-XXX` markers present and valid?
- **No fabrication** -- are verification results real, not guessed?
- **Bugatti coverage** -- did the seam consider bugatti? Were runs cited with run IDs and evidence paths?
- **Ownership boundaries** -- does the artifact put responsibilities in the right layer (for example provider-specific derivations in backend/API read models, not frontend components; tenant scoping in repository/bootstrap primitives, not ad hoc route SQL; identity semantics behind backend contracts, not UI inference)? When the work touches a boundary that is already organized incorrectly, the plan/report must either include the boundary repair in the change or explicitly justify deferring it with a concrete follow-up. Existing drift is not a reason to leave the responsibility in the wrong layer.

## Project-Specific Invariants

These checks must be performed on every review:

- Every database query must use `TenantScope` or an explicitly documented scope-bootstrap method. Flag any unscoped query. If the seam introduces a new unscoped query or scope-bootstrap method, it must be documented and justified in the seam report.
- Do not hand-edit the `.sqlx` cache. It is generated and must be regenerated via the proper tooling.
- Temporal workflow and activity payloads must be backward-compatible (additive only). Breaking changes to payloads require all callers updated in the same seam or tracked with a checklist ID.
- Schema migrations must use sequential numbering. Verify the new migration number does not collide with existing migrations.
- Schema migrations must be reversible (include both `.up.sql` and `.down.sql`).
- All new error paths must log to Sentry. Verify new error handling complies with the project's observability rules.
- Before changing code in a new area, the implementer must have consulted `AGENTS.md` and any relevant docs in `docs/agents/`. The seam plan/report must cite what was consulted.
- Query patterns should use targeted repo primitives. Flag queries that load unnecessary data when a more targeted method exists.
- Read/write consistency across transaction boundaries -- pool reads cannot see uncommitted transaction writes.
- Provider- or integration-specific display derivations should be owned by backend/API read models. For example, frontend code should consume an `avatar_url` returned by the API, not construct GitHub avatar URLs from provider IDs or usernames. If a seam touches the relevant identity/display/read-model path, correcting this ownership is in scope unless a concrete deferral is justified.

## Review Verdict Format

The reviewer reports using this structure:

1. **Tier classification** -- which tier and why.
2. **Claims verified** -- key claims checked and confirmed.
3. **Issues found** -- specific findings with file, line, and description. Numbered for easy reference.
4. **Deferred cleanup check** -- pass or fail with details.
5. **Bugatti check** -- pass or fail with details.
6. **Verification check** -- pass or fail with details (report reviews only).
7. **Verdict** -- one of:
   - **Request changes** -- any check above failed. A failed check is a blocker, not a note. E2E/Bugatti coverage does not substitute for missing unit/integration test coverage on individual branches.
   - **Approve** -- every check passed with no observations.
   - **Approve with notes** -- every check passed, but observations that do not violate any check (e.g., optional style suggestions, future considerations).

## Review Efficiency (the bar comes first)

A correctness, scope, test-coverage, or claims-accuracy problem is **always** a blocker -- never downgrade one to a note or wave it through to save a round. The adversarial catch is the entire point of the review.

Given that, avoid *avoidable* rounds:

- **Review completely in one pass.** List every finding the first time; do not drip-feed issues you could have surfaced together. Most extra rounds trace to a finding round 1 should have caught.
- **Cosmetic-only ⇒ note, not bounce.** If the *only* thing left is genuinely cosmetic (a typo, a wrong doc citation, a stale sentence), prefer `Approve with notes` over another full revision round. Anything touching behavior, scope, or tests stays a blocker.
- **Boundary ownership drift is not cosmetic.** If the artifact touches functionality whose current implementation puts responsibility in the wrong layer, reviewers should require the natural boundary repair as part of the plan/report. This applies even when the drift predates the change. For example, when work touches provider-backed person/member display fields, the backend should derive and return provider avatar URLs in API responses; frontend code should not craft GitHub avatar URLs. This is a requirements/code-organization issue, not an optional style note, unless the artifact gives a concrete, evidence-backed reason to defer it.
- **On revision rounds, re-verify prior findings and still raise any real blocker** -- newly introduced or missed earlier. Do not re-raise resolved findings or invent fresh cosmetic nitpicks.

## User Reviews

When the coordinator presents a seam plan or report for human review (Tier 3 approval, or informational for Tier 1/2), use `/discuss` for markdown narrative artifacts and `revdiff` for staged code diffs.

### Presenting for Review

**Seam plans and reports** (markdown narrative):
```
/discuss {absolute_path_to_seam_plan_or_report}
```
The user opens threads on specific lines and the coordinator participates. When the session ends, ask the user if there is any feedback to act on before proceeding.

**Staged code diffs**:
```bash
revdiff --staged --line-numbers --word-diff -o /tmp/seam-report-review-feedback.md
```
After `revdiff` exits, read the output file for annotations and act on them.

### Processing Feedback

After `/discuss` and/or `revdiff`, ask the user if there is anything to address. Relay findings to the implementer or reviewer as needed.

## Iteration Limit

If a seam requires more than three review rounds (plan or report), the reviewer should flag this to the coordinator as a signal that the seam may be too large or the approach may need rethinking. This is a guideline, not a hard stop -- some complex seams legitimately need extra rounds.
