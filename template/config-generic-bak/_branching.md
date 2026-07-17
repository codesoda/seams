# Branching Strategy

## Default: Fresh Branch Per Seam

Each seam starts on a fresh branch cut from the latest `origin/main`:

```bash
git fetch origin main
git checkout -b feat/{issue}-{short-slug} origin/main
```

After a seam PR is merged, start the next seam from fresh `origin/main` again. Do not stack branches by default.

The **base PR** (the issue-titled master-plan PR, opened at plan approval on
its own base branch) exists in both modes. Non-stacked seam PRs still target
`main`, but every seam PR is listed in the base PR's nested stack list.

## When to Stack

Stacking is the exception, not the default. Use it when:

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

Track the stack reference in the plan (e.g., `#444 -> #446 -> #447`).

## Merge Tiers Within a Stack

When stacking, classify seams:

- **Release blockers (must stack)** -- ordered, each depends on the previous.
- **Should stack (not release blockers)** -- benefit from stacking but can be reordered.
- **Independent after merge gate** -- can branch from `origin/main` once the gate PR merges.

## Squash-Merge Considerations

In repos that squash-merge PRs:

- Do not open review PRs from descendant branches of a long-lived integration branch. Git ancestry drifts after squash-merge, creating false conflicts and noisy diffs.
- If you need a long-lived local branch for exploration, keep it private. When a seam is ready for review, cut a fresh branch from `origin/main` and cherry-pick only the intended commits onto it.

## Branch Naming

Use a consistent convention:

```
feat/{issue}-{checklist-id}-{short-slug}
feat/GH-42-CH-001-auth-session-cleanup
```
