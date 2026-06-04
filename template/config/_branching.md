# Branching Strategy

## Default: Fresh Branch Per Seam

Each seam starts on a fresh branch cut from the latest `origin/main`:

```bash
git fetch origin main
git checkout -b feat/gh364-{checklist-id}-{short-slug} origin/main
```

After a seam PR is merged, start the next seam from fresh `origin/main` again. Do not stack branches by default.

## When to Stack

Stacking is the exception, not the default. Use it when:

- Seams have strict ordering dependencies (each depends on the previous).
- The work is a release blocker and must ship as a sequence.
- The plan explicitly calls for stacking.

When stacking:

1. Implement Seam A on a branch from `origin/main`.
2. Push a draft PR for Seam A.
3. Branch off Seam A's branch for Seam B.
4. Push a draft PR for Seam B.
5. When Seam A merges, rebase Seam B onto `origin/main`.

Track the stack reference in the plan (e.g., `#444 -> #446 -> #447`).

## Show the Stack in Each PR Body

Whenever a seam PR is stacked (its base is another PR's branch — e.g. the plan
branch), make the parent/child relationship visible in the PR body. GitHub's native
stacked-PR UI is still preview/waitlist, so the base branch plus an explicit stack
section are how reviewers see the chain today. Put this near the top of the body:

```markdown
### Stack · GH-{issue}
- #{plan_pr} — plan (base)
  - #{seam_pr_a} — {CH-id}: {slug}
  - **#{this_pr} — {CH-id}: {slug} ← this PR**
```

- Resolve the parent (plan) PR from the base branch:
  `gh pr list --head <base-branch> --json number,title`.
- List sibling seam PRs sharing that base, in stack order; **bold** the current PR
  and append `← this PR`.
- Use `#NNN` refs so GitHub auto-links them (cross-references appear in each PR's
  timeline, navigable both directions).
- Keep it current: when you open a later seam PR on the same base, refresh the
  prior siblings' stack sections too.

## Merge Tiers Within a Stack

When stacking, classify seams:

- **Release blockers (must stack)** -- ordered, each depends on the previous.
- **Should stack (not release blockers)** -- benefit from stacking but can be reordered.
- **Independent after merge gate** -- can branch from `origin/main` once the gate PR merges.

## Merge Commit Strategy

This repo uses merge commits (not squash-merge) for PRs. Each seam's individual commits are preserved in the history, which keeps the seam-by-seam narrative intact and makes `git log` useful for tracing changes back to checklist IDs.

## Branch Naming

```
feat/gh{issue}-{checklist-id}-{short-slug}
feat/gh364-pr1a-009a-identity-provenance-migration
feat/gh364-pr1a-010-canonicalize-inviter-activation
```
