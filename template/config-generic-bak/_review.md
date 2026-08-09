# Review Process

This file defines how seam plans and reports are reviewed before work progresses. The reviewer agent reads this file at startup alongside the shared quality standards.

## Review Tool

By default, reviews are performed by the reviewer agent via dispatch. The coordinator sends the artifact path and the reviewer reads it alongside the relevant context.

<!-- To use a custom review tool or script instead, specify it here:
review_command: ./scripts/seam-review.sh
-->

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

### Tier 1 — Light Review

Focus on:
- Is the tier classification correct? (Could this actually be Tier 2 or 3?)
- Does the scope match the checklist items claimed?
- Are there any obvious errors in the plan or report?

Typical duration: one pass, 1-2 minutes.

### Tier 2 — Standard Review

Everything in Tier 1, plus:
- Verify claims against the actual diff (for reports).
- Check that the approach is sound and doesn't introduce unnecessary risk (for plans).
- Confirm deferred cleanup markers exist and point to valid checklist items.
- Spot-check code quality in the diff.

Typical duration: one pass, sometimes a follow-up round. 3-5 minutes.

### Tier 3 — Deep Review

Everything in Tier 2, plus:
- Trace downstream assumptions through the code that runs after changed blocks.
- Verify transaction and loop consistency.
- Check for contract changes (additive vs breaking).
- Validate the risk matrix covers all material scenarios.
- Confirm the test plan is proportionate to the risk.
- Read every changed line in the diff, not just spot-check.

Typical duration: one or two passes with findings. 5-10 minutes.

## Default Review Criteria

These apply to all reviews regardless of tier. They come from the shared quality standards and are listed here for reference:

- **Claims accuracy** — does the artifact say things that are verifiable and true?
- **Scope discipline** — does the seam stay within its claimed checklist items?
- **Tier classification** — is the tier correct for what this seam does?
- **Deferred cleanup** — are all `// TODO @agent: CH-XXX` markers present and valid?
- **No fabrication** — are verification results real, not guessed?

## Project-Specific Invariants

These are additional checks the reviewer must always perform, specific to this project's architecture and constraints. Add rules here as you discover patterns that reviews should catch.

<!-- Examples — uncomment and edit for your project:

- Every database query must use a scoped connection (e.g., TenantScope, org_id filter). Flag any unscoped query.
- All new error paths must include structured logging with a correlation ID.
- API route handlers must not call repository methods directly — use the service layer.
- Frontend components must not import from `@internal/` packages outside their module boundary.
- Temporal workflow and activity payloads must be backward-compatible (additive only).
- All new environment variables must be documented in .env.example.
- Schema migrations must be reversible (include both up and down).
-->

## Review Verdict Format

The reviewer reports using this structure:

1. **Tier classification** — which tier and why.
2. **Claims verified** — key claims checked and confirmed.
3. **Issues found** — specific findings with file, line, and description. Numbered for easy reference.
4. **Deferred cleanup check** — pass or fail with details.
5. **Verification check** — pass or fail with details (report reviews only).
6. **Verdict** — one of:
   - **Request changes** — any check above failed. A failed check is a blocker, not a note. E2E or integration-level coverage does not substitute for missing unit-level test coverage on individual branches.
   - **Approve** — every check passed with no observations.
   - **Approve with notes** — every check passed, but observations that do not violate any check (e.g., optional style suggestions, future considerations).

## User Reviews

When the coordinator presents a seam plan or report for human review (Tier 3 approval, or informational for Tier 1/2), it must open the review context in `discuss` so the user can walk through everything in one view.

Always launch `discuss` through a persistent monitor-type background tool (or equivalent) that streams its newline-delimited JSON stdout events back to the agent for live takes. The monitor command must start with literal `discuss` so it is auto-approved; do not prefix it with `cd`, environment assignments, or a pipe, which forces user approval. Never pass `--no-open`, because the browser must open for the user.

### Presenting for Review

1. **Stage the review artifacts** alongside the code changes so they appear in the diff:
   ```bash
   # Stage the overall plan, seam plan, and seam report (if it exists)
   git add --intent-to-add .seams/{issue}/NNNN-{ids}-{slug}-plan.md
   git add .seams/{issue}/NNNN-{ids}-{slug}-plan.md
   git add --intent-to-add .seams/{issue}/NNNN-{ids}-{slug}-report.md
   git add .seams/{issue}/NNNN-{ids}-{slug}-report.md
   git add --intent-to-add docs/plans/{plan-file}.md
   git add docs/plans/{plan-file}.md
   ```

2. **Open the staged review in discuss with a final verdict**. Verdict flags must appear before the `diff` subcommand:
   ```bash
   discuss \
     --verdict-options 'approved:Approve:positive|changes_requested:Request changes:negative!' \
     --verdict-prompt 'Approve this staged SEAMS review?' \
     diff
   ```

3. **Wait for the user to complete the review.** The user reviews the staged diff (code changes + plan + seam artifacts together) and opens line-anchored threads. The coordinator participates by posting takes; `session.done.payload.verdict` supplies the final decision and the completed transcript preserves feedback with file and line context. Do not ask for another decision in the agent console.

### Processing Feedback

4. **Unstage the review artifacts** -- only the seam files and plan, not the code changes:
   ```bash
   git reset HEAD .seams/ docs/plans/
   ```

5. **Act on unresolved feedback.** The threads carry file paths and line context, so the coordinator can relay specific findings to the implementer or reviewer as needed.

### Why This Works

- The user sees code changes, the seam plan, the seam report, and the overall plan in one unified diff view.
- Threads are captured with file/line context, not free text -- the agent gets structured feedback it can act on.
- The monitored `discuss` session reports exactly when the review is complete without polling.
- `git reset HEAD .seams/ docs/plans/` is surgical -- only unstages, does not delete.

## Iteration Limit

If a seam requires more than three review rounds (plan or report), the reviewer should flag this to the coordinator as a signal that the seam may be too large or the approach may need rethinking. This is a guideline, not a hard stop -- some complex seams legitimately need extra rounds.
