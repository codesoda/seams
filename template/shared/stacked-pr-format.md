# Stacked PR Naming & Description Standard

How to title and describe seam PRs — especially **stacked** PRs (each PR merges
into the one below it; the **base** merges into `main`). A PR maps to one or
more seams — the smallest independently *mergeable* unit. Usually one seam =
one PR (one commit); if a seam can't merge alone, group it with its
dependencies into one PR and title it with the range (`0001–0002
(CH-001–CH-002)`). The **seam number** (`NNNN`, from `.seams/{issue}/NNNN-…`)
is the canonical per-PR id; the `CH-id` is context.

## Title

```
Stack {issue}: {seam number/id} {descriptive title}
```

Lead with the seam number, `CH-id` in parens: `Stack 605: 0003 (CH-003) …`.
Multi-seam PR → range: `0003–0005 (CH-003)`. Keep titles stable once opened.

## Writing style — concise and developer-friendly

Reviewers skim. Every section: short sentences, bullets over prose, no
restating the seam plan/report (link them instead). Target a body a developer
can read in under a minute; push anything longer into a collapsible block.

- **Don't repeat stack-wide context in every child** — the base PR carries it.
- **Don't inline long file lists or verification trails** — collapse them.
- **Genuinely novel details** — a tricky invariant, a non-obvious mechanism, a
  workaround with a story — go in a `<details>` block so they're available
  without burying the summary:

```markdown
<details>
<summary>Deterministic trigger-safe backdate (why it's needed)</summary>

{The full explanation lives here, not in the main body.}
</details>
```

## Stack section (opening)

Every stacked PR opens with its stack position. **Only the base PR carries the
full nested stack list**; children reference their parent with one line.

**Base PR** (merges into `main`) — full nested list, each child indented under
its parent, `#NN` links so GitHub cross-links them:

```markdown
### Stack · {issue}
- **#NN — 0001 (CH-001): {title} ← this PR (base)**
  - #NN — 0002 (CH-002): {title}
    - #NN — 0003 (CH-003): {title}
```

Keep it current: when a later PR joins the stack, update the **base PR's list**
(children don't need touching).

**Child PR** — one line plus a minimal snippet showing only parent → this PR:

```markdown
This is part of a PR stack based at #BASE; this PR merges into #PARENT.

### Stack · {issue}
- #PARENT — {id}: {title} (parent)
  - **#NN — {id}: {title} ← this PR**
```

## Sections — BASE PR

The base is a seam PR *plus* the stack-wide context:

1. **Stack list** — the full nested list above.
2. **Plan / Ticket** — link the plan (`docs/plans/{date}-{slug}.md`), session
   dir (`.seams/{issue}/`), and parent ticket if any.
3. **Why this work exists** — the problem and the outcome the stack delivers,
   2–3 sentences.
4. Then the standard seam sections below, for its own diff.

## Sections — every seam PR

1. **What this seam contains** — the concrete change, 1–3 sentences. Link the
   seam plan/report.
2. **Why this piece was done** — why it's its own seam and what it unblocks,
   1–2 sentences.
3. **What it changes** — short bullets: areas touched, schema/API changes,
   deferred cleanup. Full file list goes in a `<details>` block if long.
4. **How to review** — read order and what to verify by *reading* (name any
   real deploy/blast-radius risk in code terms). Don't restate a test plan or
   mention CI. End with the **Review hotspots** table.

## Review hotspots (required in every seam PR)

End "How to review" with an entity-level risk triage of **this PR's own diff**,
as a table, so reviewers read the highest-risk entities first. Generate with
the `inspect` CLI **if available** (`command -v inspect`); otherwise hand-write
the table from the riskiest changed entities and note the triage was manual:

```bash
inspect pr <number> --remote <owner>/<repo> --min-risk medium --context --format json
```

- **Source entities only.** Drop `.seams/`, `.sqlx/`, `docs/plans/`,
  `node_modules`, any `*.md`, and test files/entities (`/tests/`, `*.test.*`,
  `*_tests.rs`, `test_*`/`*_test`).
- **Cap ~6** by risk score; lead with Medium/High/Critical counts; put
  `public API`, `structural`, and `blast N` / `N dependents` in the Signals
  column.
- **Don't name the tool in the PR body** — the block reads "entity-level risk
  triage".
- **Link each file to the PR's Files-changed tab**:
  `https://github.com/{owner}/{repo}/pull/{n}/files#diff-{sha256(path)}` where
  the anchor is the SHA-256 hex of the path
  (`printf '%s' "<path>" | shasum -a 256`).
- **If empty, say so** — that's a real signal (docs/config/test-only seam).

```markdown
**Review hotspots** — entity-level risk triage of this PR's diff (Medium 7 /
High 0 / Critical 0; source entities only). Read these first:

| Entity | File | Risk (score) | Signals |
|---|---|---|---|
| `AdminOrgUserEntry` (struct, modified) | [`crates/api/src/routes/admin.rs`](https://github.com/{owner}/{repo}/pull/{n}/files#diff-<sha256>) | Medium (0.42) | public API · structural · blast 6 |
```

Empty case:

```markdown
**Review hotspots**: none — 0 source entities changed in this diff, confirming
a docs/config-only seam.
```

## Pre-placed review comments (inline blast-radius annotations)

After opening/updating the PR, post **one** non-blocking PR review annotating
each hotspot line with why it's risky and what depends on it, so a reviewer
scrolling the Files tab sees guidance where they read.

**Requires the `inspect` CLI** — skip (and say so) when it isn't installed.
Pull blast-radius data from `inspect pr <n> --remote <owner>/<repo> --context`
and `inspect predict <range>`, then post as a single review:

```bash
inspect comment <number> --remote <owner>/<repo> --comments-file hotspot-comments.json
```

Each comment (`{path, line, body}`) states, in code terms, the dependency
consequence the diff line alone doesn't show — e.g. "Public API struct: 6
dependents across `web/` bindings; changing field optionality ripples to every
consumer." Same source-only filter and ~6 cap as the table; navigation aids,
not a gate — never "request changes".
