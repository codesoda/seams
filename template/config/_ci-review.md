# CI and Review Tools

How agents interact with CI checks and automated review tools on pull requests for the ai-barometer project.

## CI Checks

CI checks appear in the GitHub checks tab on a PR. The agent must wait for all required checks to pass before considering the PR ready.

```
# Required checks:
- build       -- cargo build / compile check
- test        -- cargo test suite
- lint        -- clippy
- fmt-check   -- cargo fmt --check
```

## Automated Review Tools

### GitHub Copilot

- **Appears as**: A PR review comment.
- **Started signal**: Comment appears on the PR.
- **Completed signal**: Review is submitted (approve, comment, or request changes).
- **How to handle**: Read each comment. Address actionable findings in the code, reply to each thread explaining what was done, and resolve the thread. Re-request review from Copilot after pushing fixes if needed.

### Sentry

- **Appears as**: A PR comment.
- **Started signal**: Adds :eyes: reaction to the PR description.
- **Completed signal**: Posts a comment with findings or "no issues found."
- **How to handle**: Review any flagged issues. Address or explicitly dismiss each one with a justification.

### Cadence

- **Appears as**: A PR comment.
- **Started signal**: Adds :eyes: reaction to the PR description.
- **Completed signal**: Posts a comment with findings.
- **How to handle**: Review findings. Address actionable items, reply to threads explaining what was done.

## "All Clear" Definition

A PR is ready for human review when:

1. All required CI checks are green.
2. GitHub Copilot has submitted its review.
3. Sentry has posted its comment (findings or "no issues found").
4. Cadence has posted its comment.
5. All actionable findings have been addressed or explicitly dismissed.
6. The agent has replied to every review comment thread.

## Handling Failures

When CI fails or a review tool flags issues:

1. Read the failure details or comment.
2. Fix the issue locally.
3. Push the fix. No new seam report is needed for PR fixups.
4. Wait for checks to re-run.
5. Re-request review from Copilot after pushing if its review was addressed.

Repeat until all clear.
