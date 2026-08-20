# Naming and Describing Stacked PRs

How we title and describe pull requests that come out of a SEAMS session —
especially **stacked** PRs, where one piece of work is split across several PRs
that merge into each other rather than all into `main`.

Anyone landing on one of these PRs — a reviewer, a future agent doing a cold
start, or you in three weeks — should immediately be able to answer:

- What stack is this part of, and where does this PR sit in it?
- What does *this specific seam* change, and why?
- Where's the plan, the ticket, and the rest of the stack?

## Background: seams and stacks

A **seam** is the largest coherent slice that still represents one outcome a human can approve at one gate and review as one cumulative diff — one commit by default, or the N planned commits a `commit_slots` seam plan declares. It advances or completes one or more plan checklist items (`CH-001`, `CH-002`, …). Seam artifacts live at `.seams/{issue}/NNNN-{ids}-{slug}-plan.md` and `…-report.md`.

A PR maps to **one or more seams** — the smallest independently *mergeable*
unit. Usually one seam = one PR; its branch carries the seam's single commit or, for a multi-slot `commit_slots` seam, the recorded slot commits plus the final commit. If a seam can't merge alone, group it with
its dependencies into one PR and title it with the range (`0003–0005
(CH-003)`); only split into separate stacked PRs when each part can merge on
its own. The **seam number** (`NNNN`) uniquely pins a PR — a single `CH-NNN`
can span several PRs — so lead with it and keep the `CH-id` as parenthetical
context.

A **stack** is a chain of PRs where each PR merges into the one below it, and
the bottom merges into `main`. Terminology:

- **Base PR** — the *bottom* PR: the **master-plan PR**, opened right after
  the plan is approved and before any implementation seam. Its diff is the
  approved plan document; its title reads like the top-level issue; it merges
  into `main`. This is where the full stack overview lives — the natural
  entry point for reading the stack bottom-up, and the one place that shows
  every child's title, merge state, and (on hover) approval status.
- **Parent PR** — for any given PR, the PR directly below it that it merges
  into. The base's "parent" is `main`.
- **Child PR** — any non-base PR in the stack (every seam PR is a child).

The SEAMS ledger enforces the order: after human approval the master plan
routes `commit → handoff` (`seams state` shows the records), and
implementation seams unlock only once the base PR handoff is recorded.

## Title format

Base PR — it reads like the issue, not like a seam:

```
{issue}: {issue title}
```

Seam (child) PRs:

```
Stack {issue}: {seam number/id} {descriptive title}
```

- `{issue}` — the ticket the stack belongs to (or the plan slug if none).
- `{seam number/id}` — lead with the seam number, checklist ID in parens:
  `0003 (CH-003)`. Multi-seam PR → range: `0003–0005 (CH-003)` or
  `0001–0002 (CH-001–CH-002)`.
- `{descriptive title}` — short, imperative, specific; not "changes" or
  "part 2".

Examples:

```
Stack 142: 0001 (CH-001) Add ledger record schema for handoff boundaries
Stack 142: 0003 (CH-003) Route edited artifacts back through review
Stack 142: 0004–0005 (CH-003) Split ledger writes across writers
```

Keep titles stable once opened — reviewers and tooling key off them.

## Writing style — concise and developer-friendly

Reviewers skim. Every section: short sentences, bullets over prose, no
restating the seam plan/report (link them instead). Target a body a developer
can read in under a minute.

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

**Base PR** — full nested list, each child indented under its parent, `#NN`
links so GitHub cross-links them:

```markdown
### Stack · {issue}
- **#NN — {issue}: {issue title} ← this PR (base: master plan)**
  - #NN — 0001 (CH-001): {title}
    - #NN — 0002 (CH-002): {title}
```

Keep it current: when a later PR joins the stack, update the **base PR's
list** (children don't need touching).

**Child PR** — one line plus a minimal snippet showing only parent → this PR:

```markdown
This is part of a PR stack based at #BASE; this PR merges into #PARENT.

### Stack · {issue}
- #PARENT — {id}: {title} (parent)
  - **#NN — {id}: {title} ← this PR**
```

## Sections for the BASE PR

The base PR carries the stack-wide context (its own diff is the plan
document):

1. **Stack list** — the full nested list above. Keep it current as every
   later seam PR opens.
2. **Plan / Ticket** — link the plan (`docs/plans/{date}-{slug}.md`), session
   dir (`.seams/{issue}/`), and parent ticket/issue.
3. **Why this work exists** — the problem and the outcome the stack delivers,
   2–3 sentences.
4. **Review hotspots** — the empty case is expected and stated (`none — 0
   source entities changed`, a plan/docs-only diff).

## Sections for every seam PR

1. **What this seam contains** — the concrete change, 1–3 sentences. Link the
   seam plan/report.
2. **Why this piece was done** — why it's its own seam and what it unblocks,
   1–2 sentences.
3. **What it changes** — short bullets: areas touched, schema/API changes,
   deferred cleanup (`// TODO @agent: CH-XXX will remove this`). Full file
   list goes in a `<details>` block if long.
4. **How to review** — read order and what to verify by *reading* (name any
   real deploy/blast-radius risk in code terms). Don't restate a test plan or
   mention CI — reviewers know CI covers tests. End with the **Review
   hotspots** table.

## Review hotspots (required)

End "How to review" with an entity-level risk triage of *this PR's own diff*,
as a table, so the reviewer reads the highest-risk entities first instead of
scanning the whole diff. Generate with the `inspect` CLI only when the inherited
`seams tools` snapshot declares `inspect: available`; do not re-probe. When
unavailable or unconfigured, hand-write the table from the riskiest changed
entities and note the triage was manual.

```bash
inspect pr <number> --remote <owner>/<repo> --min-risk medium --context --format json
```

- `--min-risk medium` drops low-signal noise; `--context` resolves dependency
  blast radius; `--format json` is for scripting the block.

**Rules for the block:**

- **Source entities only.** Drop `.seams/`, `.sqlx/`, `docs/plans/`,
  `node_modules`, any `*.md`, and test files/entities (`/tests/`, `*.test.*`,
  `*_tests.rs`, `test_*`/`*_test`).
- **Cap ~6** by risk score; lead with the Medium/High/Critical counts; put
  `public API`, `structural`, and `blast N` / `N dependents` in the Signals
  column.
- **Don't name the tool in the PR body** — the rendered block reads
  "entity-level risk triage"; the command lives here in the standard.
- **Link each file into the PR's Files-changed tab**:
  `https://github.com/{owner}/{repo}/pull/{n}/files#diff-{sha256(path)}`,
  where the anchor is the SHA-256 hex of the file path
  (`printf '%s' "<path>" | shasum -a 256 | cut -d' ' -f1`).
- **If empty, say so** — that's a real signal (docs/config/test-only seam).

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
comments put that guidance **where they read** — on the diff lines. After
opening/updating the PR, post **one** non-blocking PR review annotating each
hotspot line with why it's risky and what depends on it.

**Requires the `inspect` CLI** — use the inherited tools-snapshot line; skip
it, and note that you did, when unavailable or unconfigured, without probing.
Pull blast-radius data from `inspect pr <n> --remote <owner>/<repo> --context`
(dependents of changed entities) and `inspect predict <range>`
(unchanged entities at risk downstream), then post as a single review:

```bash
inspect comment <number> --remote <owner>/<repo> --comments-file hotspot-comments.json
```

Each comment (`{path, line, body}`) states, in code terms, the dependency
consequence the diff line alone doesn't show — e.g. "Public API struct: 6
dependents across the `web/` bindings; changing field optionality ripples to
every consumer." Same source-only filter and ~6 cap as the table; navigation
aids, not a gate — never "request changes".

## Templates

### Base PR template

```markdown
### Stack · {issue}
- **#NN — {issue}: {issue title} ← this PR (base: master plan)**
  - #NN — {id}: {title}
    - #NN — {id}: {title}

## Plan
- Plan: `docs/plans/{date}-{slug}.md` · Session: `.seams/{issue}/`
- Ticket: {link, or "No ticket — {slug} spike"}

## Why this work exists
{The problem, and the outcome this stack delivers. 2–3 sentences.}

## How to review
{The diff is the approved master plan — read the plan itself; the stack list
above is the review surface for the implementation.}

**Review hotspots**: none — 0 source entities changed in this diff (plan-only
base PR).
```

### Child PR template

```markdown
This is part of a PR stack based at #BASE; this PR merges into #PARENT.

### Stack · {issue}
- #PARENT — {id}: {title} (parent)
  - **#NN — {id}: {title} ← this PR**

## What this seam contains
{1–3 sentences. Seam plan/report links.}

## Why this piece was done
{Why it's its own seam; what it unblocks above it.}

## What it changes
{Short bullets. Long file list → <details> block.}

## How to review
{Read order; what to verify by reading. Novel detail → <details> block.}

{Review hotspots table.}
```

## Checklist before opening / updating a stacked PR

- [ ] Title: base PR matches `{issue}: {issue title}`; seam PRs match
      `Stack {issue}: {seam number/id} {descriptive title}`.
- [ ] Base PR carries the full nested stack list; it's refreshed whenever a
      new PR joins the stack.
- [ ] Child PRs open with the one-line parent reference (`based at #BASE …
      merges into #PARENT`) plus the minimal parent → this-PR snippet — no
      full list.
- [ ] Plan and ticket linked (base), seam plan/report linked (each seam).
- [ ] Body is skimmable: short bullets, no restated plan/report; genuinely
      novel details in `<details>` blocks.
- [ ] "How to review" points at code to read — no test plan/command list and
      no "CI runs the tests" preamble.
- [ ] **Review hotspots** table present (source entities only, capped at ~6,
      or an explicit "none") — from `inspect pr --context` when available,
      else hand-written and noted as manual.
- [ ] **Pre-placed review comments** posted as one non-blocking review when
      `inspect` is available (skip + note otherwise).
