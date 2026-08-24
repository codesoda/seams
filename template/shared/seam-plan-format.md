# Seam Plan Format

Written **before implementation**, reviewed by the seam plan reviewer (and the human for Tier 3) before any code is touched.

**Write per Writing Style:** terse, depth proportional to tier.
Tier 1 — Discovery and Design Decisions 1-3 lines each, skip options-considered when one approach is obvious, risk matrix may be "None material." Tier 2 — short Discovery, Design Decisions only for the one real choice. Tier 3 — full rigor plus the Tier 3 lines of the Human Summary. All tiers: **pin decisions, not instructions** — every contestable choice is fixed here (files touched, public symbols and signatures, data shapes, error mapping, invariants, verification commands); mechanics any implementer would derive identically from those decisions (function bodies, test scaffolding, line-level detail) are the implementer's job, not plan content.

State each thing once. Scope lives in **Seam Boundary** (slice + non-scope); tier evidence and gates live in **Tier Rationale and Gates**. Don't re-state scope in the tier section or front-matter fields in the body.

## Required: YAML front matter

Every seam plan **must** begin with the static YAML front-matter block defined in **Seam Front Matter** — the skim index other agents and the coordinator read without opening the body. Copy **Seam Plan Template** as skeleton, fill the identity fields, and set `requires_human_approval: true` for Tier 3. Use `seam_kind: plan_only` only when no implementation/report is required. Lifecycle state (review verdicts, human gates, implementation, commit, handoff) lives in the records ledger via `seams record`, recorded by whoever owns the evidence — never in front matter. The body does not restate identifying fields in a header.

## File Naming

```
.seams/{issue}/NNNN-{checklist-ids}-{short-slug}-plan.md
```

Example:
- `.seams/GH-42/0005-CH-011-CH-012-onboarding-migration-plan.md`

`NNNN` is shared with the corresponding seam report. Never overwrite past plan files — increment the sequence number for new seams.

## Identifying Fields Live in Front Matter

No separate header section in the body. Issue, branch, checklist IDs, tier, `pr_strategy`, `seam_pr_shape`, `merge_strategy`, and `plan_doc` all live in the YAML front matter (**Seam Front Matter**), not restated below. The body opens with the title line, a one-line note that the front matter is the skim index, then the reviewable sections.

**`merge_strategy`** (front matter) determines how the PR is created after commit:
- **Independent to main** — branch from `origin/main`, PR targets `main`.
- **Stack on PR #NNN** — branch from the named PR's branch, PR targets that branch (or `main` if the base merged). Reference the stack in the body where relevant.

Reviewer validates the merge strategy against **Branching Strategy** and the plan's stacking decisions.

## Required Sections

**Omission means None.** `Proposed Plan Changes`, `Deferred Cleanup`, and
`Dependencies` may be **omitted entirely** when the answer is None — an absent
section reads as an explicit "None" and is never a review finding. Don't write
ceremony to say nothing.

### Human Summary

**All tiers. First section of the body.** 3-6 plain-language lines — this is
the surface the human reads at the Tier 3 gate, so write it for a reader who
will **not** open the rest of the document:

- **What this seam does** — one sentence in product language, no file paths.
  "Adds the regex parsing engine to the ingestion process", not a list of files.
  Start from the scope artifact's `accomplishes` sentence — refine it, don't
  reinvent it; the carve and the plan must describe the seam the same way.
- **Why now** — what it unblocks or which checklist item it advances.
- **What changes observably** — what a user or operator would notice after it
  ships (or "nothing user-visible").
- **Tier 3 only, appended:** the exact behavior/schema/auth/billing/webhook/
  Temporal/data-state change driving the tier ("migration adds non-null
  `users.tier` column", not "touches auth"), the one Proposed Code Changes
  entry (file + symbol) carrying it, and the blast radius — what behavior or
  stored data changes, and what is out of scope.

Full tier evidence and gate requirements live in `Tier Rationale and Gates`;
deep detail lives in the sections below. The summary cites both, never restates
them.

### Discovery Summary

Findings only — what a reviewer or implementer needs and could not guess:

- What is already in place vs what needs to change.
- Surprises — things differing from plan assumptions.

Be concrete. "The auth handler already uses canonical user_id lookups" is useful; "I looked at the auth code" is not.

**Not a reading list.** Do not inventory the files, instruction docs, or AGENTS.md routing you consulted — consulting them is assumed. Cite an instruction path only inside the specific decision or change its constraint shapes.

### Design Decisions

For each non-trivial architecture or approach choice:

- **Options considered** — viable alternatives.
- **Approach chosen** — what was selected, one-line description.
- **Rationale** — why this over others. Cite constraints, existing patterns, risk trade-offs, or codebase evidence.

Not optional. If only one reasonable approach, say so and why others were ruled out. "Seemed cleaner" is not acceptable.

Options-considered is for choices a reviewer could plausibly contest. For an obvious call, one line ("only reasonable approach because X") — don't construct straw-man alternatives to fill the format.

Example decisions: cache per-struct vs per-call; error mapped to `Ok(None)` vs a `NotFound` variant; timeout via `tokio::time::timeout` vs `reqwest::RequestBuilder::timeout`; trait impl on struct A vs B; new file vs extending existing.

Reviewer uses this to assess whether the right alternatives were explored and the rationale holds. Implementer uses it to understand intent when code diverges.

### Proposed Code Changes

For each file or module that changes:

- File path (relative to repo root).
- Specific functions, types, routes, or components affected.
- What changes and why.
- Which checklist item it advances.

Group by domain (schema, auth, API routes, tests) when a seam spans areas.

**Pin the contract, don't transcribe the implementation.** Exact files, symbols, signatures, data shapes, error mappings, and invariants — yes. Full function bodies the implementer will retype — no. **Code fences carry contracts only** — a signature, a schema, migration SQL, a subtle invariant — never function bodies. Verbatim code belongs in a plan only where exactness *is* the safety mechanism (migrations, SQL run against production, one-shot scripts, subtle invariants) or where a short snippet is clearer than the prose describing it.

### Planned Commits (slot-declaring plans)

Declare commit slots with `seams plan --commit-slots N`. The CLI writes
`commit_slots: N` and, when absent from the supplied body, composes the table
skeleton. Include one row per planned commit: its slot id, one-line scope,
files/symbols, and minimal verification command. Rows are exactly `c1` through
`cN`, in order, matching `commit_slots: N`.

The table is required for every plan that declares `commit_slots`, for any N
including 1. Omission is legal only for legacy plans with no `commit_slots`
field. Field-without-table, table-without-field, and a mismatched pair are each
rejected by `seams matter --check` and at record time. Row count itself is a
review judgment rather than a target: the plan reviewer directs a split when the
sequence stops being one outcome a human can approve at a single gate.

Use a four-column header and separator row. Escape a literal pipe in a cell as
`\|`. Surrounding backticks are optional and are stripped from the canonical
cell form.

Each row's Verification cell is the exact command `seams verify --seam <id> --slot c<k>` executes verbatim -- a self-contained shell command, not prose. Once a slot is recorded, the ledger holds a canonical `slot_row` snapshot of the row it was committed against. **That snapshot is the record and never changes; the table itself stays editable.** A later divergence between row and snapshot is reported as a note, not a block -- re-cutting unrecorded slots in flight is legitimate, and the seam report explains it. `commit_slots` may not drop below recorded intermediate slots + 1, because that would orphan a recorded commit. Edits inside the slot surfaces (`commit_slots` plus this section) do not stale a projection-bound approval; changing any Verification command re-gates the reviewer. Edits anywhere else stale approval and route back to review. Recorded slot records survive re-approval either way. (Whole-file-bound legacy approvals stale on any edit.)

### Proposed Plan Changes

If this seam modifies the plan document itself:

- What changes and why.
- Supporting evidence (e.g., "PR1A-011 already satisfied — runtime already uses canonical lookups").
- Impact on other checklist items.

Omit the section when there are none.

### Test Plan

- Tests to write or update — **name and expected outcome only**, never
  transcribed test bodies; the assertion targets are the contract, the test
  code is implementation.
- Verification to run (per **Verification Policy**).
- Whether slow-path verification is recommended and why.

**Acceptance criteria are decidable.** Every acceptance criterion names its
exact check command or concrete observable — something `seams verify` can
execute and the generated report's criterion table can score PASS/FAIL. On a
slot-declaring plan the Planned Commits Verification cells are those
commands; behavior claims ("behavior unchanged for X") must either be an
executed criterion or stay out of the plan. **A criterion with no executable
check is a plan-review blocker** — it cannot be verified evidence-first and
would force judgment back into the post-implementation pass.

### Identified Risks

Risk matrix:

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| {scenario} | {what happens} | {decision level} | {Addressed / Deferred to CH-XXX / Open question} |

Decision levels:
- `Agent may decide` — low-risk, clear guidance exists.
- `Agent must check instructions` — touches a known theme with local guidance.
- `Agent must confirm with user` — alters visible behavior, scope, or cost.
- `Agent must ask user what to do` — ambiguous or conflicting guidance.

### Deferred Cleanup

If this seam introduces temporary or transitional code:

- Where it lives (file, function).
- Why needed now.
- Which checklist item removes it.

Every deferred cleanup point needs a `// TODO @agent: CH-XXX will remove this` comment in the code. Omit the section when there are none.

### Dependencies

What must be true before this seam can start:

- Prior seams that must be committed.
- External conditions (e.g., "migration X must have run").
- Files or state depended on.

Omit the section when there are none beyond plan ordering.
