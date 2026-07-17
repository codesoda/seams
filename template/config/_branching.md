# Branching Strategy

## Default: Fresh Branch Per Seam

Each seam starts on a fresh branch cut from the latest `origin/main`:

```bash
git fetch origin main
git checkout -b feat/gh364-{checklist-id}-{short-slug} origin/main
```

After a seam PR merges, start the next seam from fresh `origin/main`. Do not stack by default.

The **base PR** (the issue-titled master-plan PR, opened at plan approval on
its own base branch) exists in both modes. Non-stacked seam PRs still target
`main`, but every seam PR is listed in the base PR's nested stack list — the
base PR is the landing page for the whole body of work.

## When to Stack

Stack only when:

- Seams have strict ordering dependencies (each depends on the previous).
- The work is a release blocker and must ship as a sequence.
- The plan explicitly calls for stacking.

When stacking:

1. Implement Seam A on a branch cut from the **base branch** (the master-plan
   base PR's branch); Seam A's PR targets the base branch.
2. Push a draft PR for Seam A.
3. Branch off Seam A's branch for Seam B.
4. Push a draft PR for Seam B.
5. When the base PR merges, rebase Seam A onto `origin/main`; when Seam A
   merges, rebase Seam B onto `origin/main`.

Track the stack in the **base PR's** nested stack list (e.g., `#444 -> #446 -> #447`).

## Show the Stack in Each PR Body

Title and describe every stacked seam PR per the **Stacked PR Naming &
Description Standard** (shared partial `stacked-pr-format.md`) — that is the
authoritative format for titles, the stack-position opening line, base vs
child sections (only the base PR carries the full nested stack list; children
reference their parent), and the required **Review hotspots** block. GitHub's
native stacked-PR UI is still preview/waitlist, so the base branch plus that
explicit stack section are how reviewers see the chain today.

Project-specific mechanics that support it:

- Resolve the parent/sibling PRs from the base branch:
  `gh pr list --head <base-branch> --json number,title`.
- Use `#NNN` refs so GitHub auto-links them (cross-references appear in each PR's
  timeline, navigable both directions).
- Keep current: when you open a later seam PR in the stack, refresh the
  **base PR's** nested stack list (children only reference their parent).

## Merge Tiers Within a Stack

When stacking, classify seams:

- **Release blockers (must stack)** -- ordered, each depends on the previous.
- **Should stack (not release blockers)** -- benefit from stacking but can be reordered.
- **Independent after merge gate** -- can branch from `origin/main` once the gate PR merges.

## Merge Commit Strategy

This repo uses merge commits (not squash-merge) for PRs. Each seam's commits are preserved, keeping the seam-by-seam narrative intact and making `git log` useful for tracing changes back to checklist IDs.

## Branch Naming

```
feat/gh{issue}-{checklist-id}-{short-slug}
feat/gh364-pr1a-009a-identity-provenance-migration
feat/gh364-pr1a-010-canonicalize-inviter-activation
```
