# Naming and Describing Stacked PRs

This doc defines how we title and describe pull requests that come out of a
SEAMS session — especially **stacked** PRs, where a single piece of work is
split across several PRs that merge into each other rather than all into `main`.

The goal is that anyone landing on one of these PRs — a reviewer, a future
agent doing a cold start, or you in three weeks — can immediately answer:

- What stack is this part of?
- Where does this PR sit in the stack (head, middle, tail)?
- What does *this specific seam* change, and why?
- Where's the plan, the ticket, and the rest of the stack?

## Background: seams and stacks

A **seam** is the single smallest reviewable change — one commit — sliced out
of a plan's checklist item (`CH-001`, `CH-002`, …). Seam artifacts live at
`.seams/{issue}/NNNN-{ids}-{slug}-plan.md` and `…-report.md`, where `NNNN` is
the seam's ordinal in the session and `{ids}` are the checklist IDs it covers.

**Seam vs. checklist item — and what a PR maps to.** These are not the same
unit. A checklist item (`CH-NNN`) is a coarse outcome; the seam planner slices
each one into the smallest changes that still compile and review, so **one
checklist item becomes one *or more* seams**. A PR maps to **one or more
seams** — the smallest independently *mergeable* unit — so:

- Usually a PR is a **single seam** (one commit). But if a seam isn't mergeable
  on its own, group it with the seams it depends on into one PR; that grouping
  *is* the signal that the piece couldn't stand alone. Only split into separate
  stacked PRs when each part can merge independently.
- The thing that *uniquely* identifies a PR is its **seam number(s)** (`NNNN`),
  not the checklist ID — a single `CH-002` can span several PRs.
- The `CH-id` is useful *context* (which checklist item this advances), so we
  keep it, but as a parenthetical rather than the primary identifier.
- A PR that happens to be a whole one-seam checklist item still reads cleanly:
  `0003 (CH-002)`. A PR covering several seams uses a range — `0003–0005
  (CH-002)` within one item, or `0001–0002 (CH-001–CH-002)` across items.

A **stack** is a chain of PRs where each PR merges into the one below it, and
the bottom of the chain merges into `main` (or the integration branch). We use
stacks when the work is too big for one reviewable PR but the pieces have a
strict dependency order — seam N+1 builds on seam N and can't be reviewed or
merged before it.

Terminology used below:

- **Head of the stack** — the *top* PR: the last seam, furthest from `main`.
  It's the one whose branch contains (transitively) every other PR in the
  stack. This is where we put the stack-wide overview.
- **Parent PR** — for any given PR, the PR *directly below it* that it merges
  into. The head's parent is another stack PR; the bottom PR's "parent" is
  `main`.
- **Base of the stack** — the *bottom* PR: the first seam, the one that merges
  into `main`.

> Note on "head": we treat the head as the top of the stack (the overview PR),
> because that's the PR a reviewer opens to see the whole thing. If your team
> reads stacks bottom-up, keep the *content* rules the same and just make sure
> exactly one PR carries the full stack overview.

## Title format

Every stacked PR title follows:

```
Stack {issue}: {seam number/id} {descriptive title}
```

- `{issue}` — the ticket / issue number the stack belongs to (e.g. `142`). If
  there's no ticket, use the plan slug (e.g. `spike-first`).
- `{seam number/id}` — **lead with the seam number** (`NNNN`, the ordinal from
  `.seams/{issue}/NNNN-…`), which is what uniquely pins this PR, and add the
  checklist ID as context in parentheses: `0003 (CH-002)`. If a PR covers
  several seams of one item, use a range: `0003–0005 (CH-002)`. For the head
  PR, summarize the span of the whole stack, e.g. `0001–0005 (CH-001–CH-004)`.
- `{descriptive title}` — a short, human description of the work in this seam
  (or, for the head, the stack as a whole). Imperative and specific; not
  "changes" or "part 2".

Examples:

```
Stack 142: 0001 (CH-001) Add ledger record schema for handoff boundaries
Stack 142: 0003 (CH-003) Route edited artifacts back through review
Stack 142: 0004–0005 (CH-003) Split ledger writes across writers
Stack 142: 0001–0005 (CH-001–CH-004) Persist SEAMS boundaries as records   ← head
```

Keep titles stable once opened — reviewers and tooling key off them.

## Description format

Every description starts with **one** stack-position line, then the sections
for that PR type.

### Opening line

**If this PR is the head of the stack:**

> This is a stacked PR. It is comprised of the following sub-pull requests:
>
> - #NN — Stack 142: 0001 (CH-001) …  *(base → `main`)*
> - #NN — Stack 142: 0002 (CH-002) …
> - #NN — Stack 142: 0003 (CH-003) …
> - **this PR** — Stack 142: 0004 (CH-004) … *(head)*

List every PR in the stack in merge order (base first, head last), each as a
`#NN` link so GitHub cross-links them. Mark the base and head.

**If this PR is *not* the head:**

> This is part of a PR stack. It belongs to the stack starting with #HEAD, and
> this PR merges into #PARENT.

Where `#HEAD` links the head/overview PR and `#PARENT` links the PR directly
below this one (or says "merges into `main`" for the base PR).

### Sections for the HEAD PR

The head carries the stack-wide context. Include:

1. **Plan** — link the plan file (`docs/plans/{date}-{slug}.md`) and, if
   relevant, the session dir (`.seams/{issue}/`). This is the source of truth
   for the checklist and locked decisions.
2. **Ticket** — link the parent ticket/issue if one exists.
3. **Why this work exists** — the problem being solved and the outcome the
   stack delivers. A few sentences, not the whole PRD.
4. **How to review** — CI owns the tests; this section points reviewers at the
   *code to look at*, not commands to run. Give the read order (base → up) and
   what to verify by reading, then a **Review hotspots** block for this PR's own
   diff (see [Review hotspots](#review-hotspots-required)).

### Sections for the NON-HEAD PRs (each seam)

Each seam PR describes only its own slice:

1. **What this seam contains** — the concrete change in this PR. Link the seam
   plan/report (`.seams/{issue}/NNNN-{ids}-{slug}-*.md`).
2. **Why this piece was done** — why this is its own seam, and how it fits the
   dependency order (what it unblocks above it).
3. **What it changes** — files/areas touched, schema or API changes, any
   deferred cleanup (`// TODO @agent: CH-XXX will remove this`).
4. **How to review** — CI owns the tests, so do not list test commands or a
   test plan. Focus on what code to look at: one or two sentences on what to
   verify by *reading* the change (and any real deploy/blast-radius risk, in
   code terms), then the **Review hotspots** block (see below).

## Review hotspots (required)

The "How to review" section assumes CI runs the tests — it exists to direct the
reviewer's attention to the right *code*, not to restate a test plan. Every seam
PR description ends it with a **Review hotspots** block: an entity-level risk
triage of *this PR's own diff*, so the reviewer knows which functions/types/
blocks to read first instead of scanning the whole diff top to bottom. We
generate it with the `inspect` CLI.

Standard command (run against the PR, from a checkout of the repo):

```bash
inspect pr <number> --remote <owner>/<repo> --min-risk medium --context --format json
```

- `--min-risk medium` drops low-signal noise; only medium+ entities surface.
- `--context` resolves dependency blast-radius (dependents/dependencies), so a
  small edit to a widely-used entity is flagged as higher-consequence.
- `--format json` is for scripting the block below; use `--format markdown`
  (or the default `terminal`) to eyeball it.

**Rules for the block:**

- **Source entities only.** Filter out the SEAMS artifacts and generated/cache
  noise the tool also parses: anything under `.seams/`, `.sqlx/`,
  `docs/plans/`, `node_modules`, any `*-plan.md` / `*-report.md` / `*.md`, and
  test/spec files and entities (`/tests/`, `*.test.*`, `*_tests.rs`,
  `test_*`/`*_test` names). Reviewers already read the plan/report as prose;
  hotspots point at the code.
- **Cap it.** Top ~6 entities by risk score. If there are none, say so
  explicitly — that's a real signal (docs/config/test-only seam).
- **Say what the numbers are.** Lead with the Medium/High/Critical counts, and
  tag each entity with `public API`, `structural`, and `blast N` / `N
  dependents` when `--context` reports them.
- **Don't name the tool in the PR body.** The rendered block says "entity-level
  risk triage" — the `inspect` command lives here in the standard, not in the
  description reviewers read.
- **Link each file into the PR's Files-changed tab.** Wrap the path as
  `[`path`](https://github.com/{owner}/{repo}/pull/{n}/files#diff-{sha256(path)})`.
  The anchor is the SHA-256 hex of the file path
  (`printf '%s' "<path>" | shasum -a 256 | cut -d' ' -f1`), which is how GitHub
  addresses each file's diff. This lets the reviewer jump straight to it.

Rendered form (goes inside the review section — no tool name; paths link into
the PR diff):

```markdown
**Review hotspots** (entity-level risk triage — Medium 7 / High 0 /
Critical 0; source entities only). Focus here first:
  - `AdminOrgUserEntry` (struct, modified) in [`crates/api/src/routes/admin.rs`](https://github.com/{owner}/{repo}/pull/{n}/files#diff-<sha256>) — Medium, score 0.42 · public API · structural
  - `list_org_users_with_roles` (function, added) in [`crates/db/src/repos/org.rs`](https://github.com/{owner}/{repo}/pull/{n}/files#diff-<sha256>) — Medium, score 0.36 · public API
```

When the filtered set is empty:

```markdown
**Review hotspots**: none — 0 source entities changed in this diff, confirming
a docs/config-only seam. Review the prose itself.
```

## Templates

### Head PR template

```markdown
This is a stacked PR. It is comprised of the following sub-pull requests:

- #NN — Stack {issue}: {id} {title}  (base → `main`)
- #NN — Stack {issue}: {id} {title}
- #NN — Stack {issue}: {id} {title}
- **this PR** — Stack {issue}: {id} {title}  (head)

## Plan
- Plan: `docs/plans/{date}-{slug}.md`
- Session: `.seams/{issue}/`

## Ticket
- {link to parent ticket, or "No ticket — {slug} spike"}

## Why this work exists
{The problem, and the outcome this stack delivers.}

## How to review
{Start at the base (#NN) and walk up. Review each PR against its own seam
report. Once assembled, verify: …}

{Review hotspots block for this PR's diff — see "Review hotspots (required)".}
```

### Seam (non-head) PR template

```markdown
This is part of a PR stack. It belongs to the stack starting with #HEAD, and
this PR merges into #PARENT.

## What this seam contains
{The concrete change. Seam artifacts: `.seams/{issue}/NNNN-{ids}-{slug}-plan.md`
and `…-report.md`.}

## Why this piece was done
{Why it's its own seam; what it unblocks above it in the stack.}

## What it changes
{Files/areas, schema/API changes, deferred cleanup.}

## How to review
{CI runs the tests. What code to look at and verify by reading — plus any real
deploy/blast-radius risk in code terms.}

{Review hotspots block — see "Review hotspots (required)".}
```

## Checklist before opening / updating a stacked PR

- [ ] Title matches `Stack {issue}: {seam number/id} {descriptive title}`.
- [ ] First line states stack position (head overview list, or "part of a
      stack starting with #HEAD, merges into #PARENT").
- [ ] Head PR lists every sub-PR in merge order with `#NN` links.
- [ ] Non-head PRs link both the head and their direct parent.
- [ ] Plan and ticket linked (head), seam plan/report linked (each seam).
- [ ] "How to review" points at code to read (CI owns the tests) — no test
      plan/command list.
- [ ] **Review hotspots** block present, from `inspect pr --context`, source
      entities only, capped at ~6 (or an explicit "none" for docs/config-only
      seams).
