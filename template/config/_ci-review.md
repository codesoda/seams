# CI and Review Tools

How agents interact with CI checks and automated review tools on cadence PRs.

## CI Checks

CI checks appear in the GitHub checks tab. Wait for all required checks to pass
before considering the PR ready. Waiting means **one blocking
`seams ci-watch <pr>` call** — never `sleep`, never repeated `gh pr checks`
polls.

```
# Required checks:
- build       -- cargo build / compile check
- test        -- cargo test suite
- lint        -- clippy
- fmt-check   -- cargo fmt --check
```

## Automated Review Tools

**Draft PRs suppress every tool below.** None of them run until the PR is
published (`gh pr ready <pr>`), so a draft can sit "green" with zero review
coverage. Publish after CI passes, then wait for the bots with one blocking
call:

```
seams ci-watch <pr> --await-review copilot-pull-request-reviewer \
  --await-review sentry --await-review cadence --timeout 900
```

The logins above are the **review author** logins as GitHub's API reports them
(the `[bot]` suffix is dropped; verified on cadence PRs #1154/#1199/#1209).
The bots' *started* signal is a reaction on the PR description (from
`cadence[bot]`/`sentry[bot]`); their *completed* signal — what `--await-review`
waits for — is the submitted PR review or comment. A missing bot report means
the tool never ran — treat it as pending, never as "no findings."

| Tool | Appears as | Started signal | Completed signal | How to handle |
|------|-----------|----------------|------------------|---------------|
| GitHub Copilot | PR review comment | Comment appears on PR | Review submitted (approve, comment, or request changes) | Read each comment. Address actionable findings in code, reply to each thread explaining what was done, resolve the thread. Re-request review from Copilot after pushing fixes if needed. |
| Sentry | PR comment | Adds :eyes: reaction to PR description | Posts comment with findings or "no issues found." | Review flagged issues. Address or explicitly dismiss each with a justification. |
| Cadence | PR comment | Adds :eyes: reaction to PR description | Posts comment with findings | Review findings. Address actionable items, reply to threads explaining what was done. |

## "All Clear" Definition

PR ready for human review when:

1. The PR is published (not a draft).
2. All required CI checks are green.
3. GitHub Copilot has submitted its review.
4. Sentry has posted its comment (findings or "no issues found").
5. Cadence has posted its comment.
6. All actionable findings have been addressed or explicitly dismissed.
7. The agent has replied to every review comment thread.

## Handling Failures

When CI fails or a review tool flags issues:

1. Read the failure details or comment.
2. Fix the issue locally.
3. Push the fix. No new seam report is needed for PR fixups.
4. Wait for checks to re-run (`seams ci-watch <pr>`, one call).
5. Re-request review from Copilot after pushing if its review was addressed.

Repeat until all clear.
