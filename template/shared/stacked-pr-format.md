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
4. **How to review** — CI owns the tests; this section points reviewers at the
   *code to look at*, not commands to run. Give the read order (base → up) and
   what to verify by reading, then end with a **Review hotspots** block for this
   PR's own diff (see below).

## Sections — NON-HEAD PR (each seam)

1. **What this seam contains** — the concrete change; link seam plan/report.
2. **Why this piece was done** — why it's its own seam; what it unblocks above.
3. **What it changes** — files/areas, schema/API changes, deferred cleanup.
4. **How to review** — CI owns the tests, so do not list test commands or a
   test plan. Focus on what code to look at: one or two sentences on what to
   verify by *reading* the change, then the **Review hotspots** block. If a
   change carries real deploy/blast-radius risk, name it here in code terms.

## Review hotspots (required in every seam PR)

The "How to review" section assumes CI runs the tests — it exists to direct the
reviewer's attention to the right *code*, not to restate a test plan. End it
with an entity-level risk triage of **this PR's own diff**, so reviewers read
the highest-risk entities first. Generate with:

```bash
inspect pr <number> --remote <owner>/<repo> --min-risk medium --context --format json
```

- **Source entities only.** Drop everything under `.seams/`, `.sqlx/`,
  `docs/plans/`, `node_modules`, any `*.md`, and test/spec files & entities
  (`/tests/`, `*.test.*`, `*_tests.rs`, `test_*`/`*_test`).
- **Cap ~6** by risk score; lead with Medium/High/Critical counts; tag each
  with `public API`, `structural`, and `blast N` / `N dependents` when
  `--context` reports them.
- **Do not name the tool in the description.** The rendered block reads
  "entity-level risk triage" — the generation command stays here in the
  standard, not in the PR body.
- **Link each file to the PR's Files-changed tab.** Wrap the path in a link to
  `https://github.com/{owner}/{repo}/pull/{number}/files#diff-{sha256(path)}`,
  where the anchor is the SHA-256 hex digest of the file path
  (`printf '%s' "<path>" | shasum -a 256`). That jumps the reviewer straight to
  the file's diff.
- **If empty, say so** — that's a real signal (docs/config-only seam).

Rendered (note: no tool name; each path links into the PR diff):

```markdown
**Review hotspots** (entity-level risk triage — Medium 7 / High 0 /
Critical 0; source entities only). Focus here first:
  - `AdminOrgUserEntry` (struct, modified) in [`crates/api/src/routes/admin.rs`](https://github.com/{owner}/{repo}/pull/{n}/files#diff-<sha256>) — Medium, score 0.42 · public API · structural
  - `list_org_users_with_roles` (function, added) in [`crates/db/src/repos/org.rs`](https://github.com/{owner}/{repo}/pull/{n}/files#diff-<sha256>) — Medium, score 0.36 · public API
```

Empty case:

```markdown
**Review hotspots**: none — 0 source entities changed in this diff, confirming
a docs/config-only seam.
```
