# CI and Review Tools

This file configures how agents interact with CI checks and automated review tools on pull requests. Customize it for your project's tooling.

## CI Checks

CI checks appear in the GitHub checks tab on a PR. The agent must wait for all required checks to pass before considering the PR ready.

<!-- Customize: list your required CI checks -->
```
# Required checks (examples):
# - build        -- compile / type check
# - test         -- test suite
# - lint         -- linter
# - format-check -- formatting verification
```

## Automated Review Tools

Review tools may appear as PR comments, review comments, or status checks. Each tool has its own way of signaling that it has started and finished.

<!-- Customize: describe your review tools and their signals -->

### Example: GitHub Copilot

- **Appears as**: A PR review comment.
- **Started signal**: Comment appears on the PR.
- **Completed signal**: Review is submitted (approve, comment, or request changes).
- **How to handle**: Read each comment. Address actionable findings in the code, reply to each thread explaining what was done, and resolve the thread.

### Example: Sentry

- **Appears as**: A PR comment.
- **Started signal**: Adds :eyes: reaction to the PR description.
- **Completed signal**: Posts a comment with findings or "no issues found."
- **How to handle**: Review any flagged issues. Address or explicitly dismiss each one with a justification.

### Example: Custom Linter Bot

- **Appears as**: A status check.
- **Started signal**: Check appears as "pending" in the checks tab.
- **Completed signal**: Check turns green (pass) or red (fail).
- **How to handle**: If red, read the check details, fix the issues, and push.

## "All Clear" Definition

A PR is ready for human review when:

1. All required CI checks are green.
2. All automated review tools have completed.
3. All actionable findings have been addressed or explicitly dismissed.
4. The agent has replied to every review comment thread.

## Handling Failures

When CI fails or a review tool flags issues:

1. Read the failure details or comment.
2. Fix the issue locally.
3. Push the fix. No new seam report is needed for PR fixups.
4. Wait for checks to re-run.
5. If a review tool needs to be re-triggered (e.g., re-request review from Copilot), do so after pushing.

Repeat until all clear.
