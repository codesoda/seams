# Stacked PR Naming & Description Standard

How to title and describe seam PRs — especially **stacked** PRs (each PR merges
into the one below it; the bottom merges into `main`). A PR maps to **one or
more seams** — the smallest independently *mergeable* unit. Usually that's a
single seam (one commit); when a seam isn't mergeable on its own, group it with
the seams it depends on into one PR and title it with the range
(`0001–0002 (CH-001–CH-002)`). Only split into separate stacked PRs when each
part can merge on its own. A checklist item (`CH-NNN`) may itself span several
seams, so the **seam number** (`NNNN`, from `.seams/{issue}/NNNN-…`) is the
canonical per-PR id and the `CH-id` is context.

## Title

```
Stack {issue}: {seam number/id} {descriptive title}
```

Lead with the seam number, `CH-id` in parens: `Stack 605: 0003 (CH-003) …`.
Multi-seam PR → range `0003–0005 (CH-003)`. Head PR → span the stack:
`0001–0005 (CH-001–CH-004)`. Keep titles stable once opened.

## Opening line

- **Head PR** (top of stack, carries the overview): `This is a stacked PR. It
  is comprised of the following sub-pull requests:` then list every PR in merge
  order (base first, head last) as `#NN` links, marking base and head.
- **Non-head PR**: `This is part of a PR stack. It belongs to the stack headed
  by #HEAD, and this PR merges into #PARENT.` (base PR → merges into `main`).

## Sections — HEAD PR

1. **Plan** — link the plan file (`docs/plans/{date}-{slug}.md`) and session
   dir (`.seams/{issue}/`).
2. **Ticket** — link the parent ticket/issue if any.
3. **Why this work exists** — the problem and the outcome the stack delivers.
4. **How to review** — point reviewers at the *code to look at*, not commands
   to run. Don't open with "CI runs the tests" or restate a test plan —
   reviewers know CI covers tests. Give the read order (base → up) and what to
   verify by reading, then end with a **Review hotspots** table for this PR's own
   diff (see below).

## Sections — NON-HEAD PR (each seam)

1. **What this seam contains** — the concrete change; link seam plan/report.
2. **Why this piece was done** — why it's its own seam; what it unblocks above.
3. **What it changes** — files/areas, schema/API changes, deferred cleanup.
4. **How to review** — point reviewers at the code to read; don't restate a
   test plan or mention CI. One or two sentences on what to verify by *reading*
   the change (name any real deploy/blast-radius risk in code terms), then the
   **Review hotspots** table.

## Review hotspots (required in every seam PR)

Direct the reviewer's attention to the right *code* — don't open with "CI runs
the tests" or restate a test plan. End "How to review" with an entity-level risk
triage of **this PR's own diff**, rendered as a **table** so reviewers read the
highest-risk entities first. Generate with the `inspect` CLI **if it's available**
(`command -v inspect`); if it isn't installed, fall back to a hand-written table
of the riskiest changed entities and note that the triage was manual:

```bash
inspect pr <number> --remote <owner>/<repo> --min-risk medium --context --format json
```

- **Source entities only.** Drop everything under `.seams/`, `.sqlx/`,
  `docs/plans/`, `node_modules`, any `*.md`, and test/spec files & entities
  (`/tests/`, `*.test.*`, `*_tests.rs`, `test_*`/`*_test`).
- **Cap ~6** by risk score; lead with Medium/High/Critical counts; put
  `public API`, `structural`, and `blast N` / `N dependents` (when `--context`
  reports them) in the table's Signals column.
- **Do not name the tool in the description.** The rendered block reads
  "entity-level risk triage" — the generation command stays here in the
  standard, not in the PR body.
- **Link each file to the PR's Files-changed tab.** Wrap the path in a link to
  `https://github.com/{owner}/{repo}/pull/{number}/files#diff-{sha256(path)}`,
  where the anchor is the SHA-256 hex digest of the file path
  (`printf '%s' "<path>" | shasum -a 256`). That jumps the reviewer straight to
  the file's diff.
- **If empty, say so** — that's a real signal (docs/config-only seam).

Rendered as a table (note: no tool name; each path links into the PR diff):

```markdown
**Review hotspots** — entity-level risk triage of this PR's diff (Medium 7 /
High 0 / Critical 0; source entities only). Read these first:

| Entity | File | Risk (score) | Signals |
|---|---|---|---|
| `AdminOrgUserEntry` (struct, modified) | [`crates/api/src/routes/admin.rs`](https://github.com/{owner}/{repo}/pull/{n}/files#diff-<sha256>) | Medium (0.42) | public API · structural · blast 6 |
| `list_org_users_with_roles` (function, added) | [`crates/db/src/repos/org.rs`](https://github.com/{owner}/{repo}/pull/{n}/files#diff-<sha256>) | Medium (0.36) | public API |
```

Empty case:

```markdown
**Review hotspots**: none — 0 source entities changed in this diff, confirming
a docs/config-only seam.
```

## Pre-placed review comments (inline blast-radius annotations)

The hotspots table tells reviewers *which* entities to read first; inline
comments put that guidance **where they read** — on the diff lines themselves.
After opening/updating the PR, post **one** PR review that annotates each
hotspot spot with what makes it risky and its blast radius, so a reviewer
scrolling the Files tab sees a pre-placed comment on every spot that needs
attention.

This step **requires the `inspect` CLI** — skip it (and say so) when `inspect`
isn't installed. Pull the blast-radius data from `inspect pr <n> --remote
<owner>/<repo> --context` (dependents of changed entities) and `inspect predict
<range>` (unchanged entities at risk downstream), then post the comments as a
single review:

```bash
inspect comment <number> --remote <owner>/<repo> --comments-file hotspot-comments.json
```

Each comment (`{path, line, body}`) targets a hotspot line and says, in code
terms, **why the spot is risky and what depends on it** — e.g. "Public API
struct: 6 dependents across `web/` bindings; changing field optionality here
ripples to every consumer." Rules:

- **One review, non-blocking** — post as review comments, not "request
  changes"; these are navigation aids, not a gate.
- **Same source-only filter and ~6 cap** as the table (no `.seams/`, `.sqlx/`,
  `*.md`, tests).
- **Blast radius, not restatement** — each comment adds the dependency
  consequence the diff line alone doesn't show; don't just echo the table.
