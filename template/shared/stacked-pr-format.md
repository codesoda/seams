# Stacked PR Naming & Description Standard

How to title and describe seam PRs — especially **stacked** PRs (each PR merges
into the one below it; the **base** merges into `main`). A PR maps to one or
more seams — the smallest independently *mergeable* unit. Usually one seam = one PR; its branch carries the seam's single commit or,
for a multi-slot `commit_slots` seam, the recorded slot commits plus the
final commit. If a seam can't merge alone, group it with its
dependencies into one PR and title it with the range (`0001–0002
(CH-001–CH-002)`). The **seam number** (`NNNN`, from `.seams/{issue}/NNNN-…`)
is the canonical per-PR id; the `CH-id` is context.

## The base PR is the master-plan PR

The **base PR** is opened right after the master plan is approved, from a
commit whose diff is the approved plan document (`docs/plans/…`) — before any
implementation seam. It is the stack's landing page:

- **Title**: it reads like the top-level issue, not like a seam —
  `{issue}: {issue title}` (e.g. `GH-605: Deterministic flusher backpressure`).
  A human scanning the PR list sees the issue; hovering the stack list on the
  base PR shows every child's title, merge state, and approval status.
- **Diff**: the master-plan commit only. Implementation never rides the base.
- **Body**: the full nested stack list plus the stack-wide context (plan link,
  why the work exists). Children stay one-line thin because the base is rich.
- **Merge target**: `main`. Every seam PR stacks on the base branch (directly
  or on a sibling above it).

The SEAMS ledger enforces the order: after human approval the master plan
routes `commit → handoff` (`seams state` shows the records), and
implementation seams unlock only once the base PR handoff is recorded.

## Title

Base PR:

```
{issue}: {issue title}
```

Seam (child) PRs:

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

**Base PR** (the master-plan PR; merges into `main`) — full nested list, each
child indented under its parent, `#NN` links so GitHub cross-links them (and
hover shows each child's state/approval):

```markdown
### Stack · {issue}
- **#NN — {issue}: {issue title} ← this PR (base: master plan)**
  - #NN — 0001 (CH-001): {title}
    - #NN — 0002 (CH-002): {title}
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

The base PR carries the stack-wide context (its own diff is the plan document):

1. **Stack list** — the full nested list above. Keep it current as every later
   seam PR opens.
2. **Plan / Ticket** — link the plan (`docs/plans/{date}-{slug}.md`), session
   dir (`.seams/{issue}/`), and parent ticket/issue.
3. **Why this work exists** — the problem and the outcome the stack delivers,
   2–3 sentences.
4. **Review hotspots** — the empty case is expected and stated (`none — 0
   source entities changed`, a plan/docs-only diff).

## Sections — every seam PR

1. **What this seam contains** — the concrete change, 1–3 sentences. Link the
   seam plan/report. On a multi-slot seam, follow with the output of
   `seams info <seam_id> --mermaid` — a derived flowchart of the slot chain
   with recorded commit SHAs that GitHub renders inline; paste it verbatim
   (it is already fenced) and never hand-edit it.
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
the `inspect` CLI only when the inherited `seams tools` snapshot declares
`inspect: available`; do not re-probe. When unavailable or unconfigured,
hand-write the table from the riskiest changed entities and note the triage was
manual:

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

**Requires the `inspect` CLI** — use the inherited tools-snapshot line; skip
(and say so) when unavailable or unconfigured, without probing. Pull
blast-radius data from `inspect pr <n> --remote <owner>/<repo> --context` and
`inspect predict <range>`, then post as a single review:

```bash
inspect comment <number> --remote <owner>/<repo> --comments-file hotspot-comments.json
```

Each comment (`{path, line, body}`) states, in code terms, the dependency
consequence the diff line alone doesn't show — e.g. "Public API struct: 6
dependents across `web/` bindings; changing field optionality ripples to every
consumer." Same source-only filter and ~6 cap as the table; navigation aids,
not a gate — never "request changes".
