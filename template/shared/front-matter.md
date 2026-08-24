# Seam Front Matter

Every SEAMS master plan, seam plan, and seam report opens with a YAML front-matter block: the **low-context skim index** for future agents. An agent or the coordinator reads only the front matter to catch up, opening the full body below it only when its role needs the detail.

Front matter is **static identity and description only**. Workflow state — reviews, human approvals, implementation checkpoints, commits, handoff — lives in the append-only records ledger written by `seams record` and read back by `seams state` / `seams progress`. Front matter is never evidence that a gate passed, and editing it never advances (or repairs) workflow state.

Front matter does **not** replace the body. The full reviewable plan/report appears below the closing `---` in the same file. Keep long command output, large diffs, and detailed rationale in the body.

## Reading order (front matter first)

For prior seam artifacts, read front matter **only** by default. Open a full prior body only when your role needs that exact body to plan, review, implement, report, verify scope, or perform an approved git/GitHub action.

Read one artifact's front matter (no `awk`/`grep` needed):

```bash
seams matter <file>                 # add --fields seam_id,title,tier to select keys
```

Catch up on every seam for the issue (lifecycle comes from the records ledger):

```bash
seams progress                      # rollup: shipped (committed) / in flight / where to look
seams matter --all --fields seam_id,title,tier   # raw per-artifact skim
```

## Master-plan fields

```yaml
---
artifact: master_plan
issue: GH-000
title: "Descriptive title"
created_by: master_planner
created_at: "YYYY-MM-DD"
---
```

Record the path with `seams set plan <path>` as soon as the draft exists — the draft path is recorded **first**; review and human approval are recorded **after**, by the reviewer and the completed `/discuss` session, via `seams record`. A new master plan does not unlock seam carving until both approvals are in the ledger.

**The approved plan document is immutable.** Approval records bind the file's SHA-256 digest; any hand edit makes both approvals stale and `seams state` routes the plan back to review. Progress, checklist ticks, and traceability are *derived* by `seams progress` from each seam's static `checklist_ids` plus the ledger's commit/handoff records — shipping seams never requires editing the approved plan.

## Seam-plan fields

```yaml
---
artifact: seam_plan
issue: GH-000
seam_id: "0001"
title: "Short human title"
tier: 1                  # 1 | 2 | 3
tier_rationale: "Brief reason this is Tier 1/2/3, anchored to **Approval Tiers**."
checklist_ids: ["CH-001"]
branch: "branch-name"
pr_strategy: "single_pr" # per **Branching Strategy**
seam_pr_shape: null      # independent_pr | stacked_pr | null
merge_strategy: "continue current branch / existing PR sequence"
plan_doc: docs/plans/example.md
description: "One paragraph: what this plan contains and why this seam exists."
summary: "One sentence summary for skim context."
key_points:
  - "The most important planned change."
  - "The main risk or boundary."
  - "The verification focus."
depends_on: []
expected_files: []
risk_flags: []
requires_human_approval: false
seam_kind: implementation # implementation | plan_only
created_by: seam_planner
created_at: "YYYY-MM-DD"
---
```

Agents never hand-write this block: `seams plan` / `seams report` compose it from flags and **default the boilerplate fields** (`seam_pr_shape: null`, `depends_on: []`, `expected_files: []`, `risk_flags: []`, `requires_human_approval` — auto-`true` for Tier 3 — `seam_kind: implementation`, `created_by`, `created_at`; reports: `changed_files: []`, `followups: []`, `next_seam: null`). A missing optional field is a CLI concern, never a review finding.

For slot-declaring plans, `commit_slots` is optional static identity: an
unquoted integer ≥ 1 written by `seams plan --commit-slots N`. Declaring it
requires the matching Planned Commits table defined by **Seam Plan Format**.
When absent, the artifact is a legacy single-commit seam. For `commit_slots: N > 1`, intermediate slots `c1..c(N-1)` are recorded on the **plan** during implementation with the two-phase pair `committing --slot c<k> --source agent-session:<id>` then `committed --slot c<k> --source commit:<sha> --evidence <run-id>` -- the evidence is the run-id from `seams verify --seam <id> --slot c<k>` and is validated at record time. Each `committed --slot` persists the reviewed table row as a `slot_row` snapshot -- shown by `seams record --show` and `seams info`, immutable thereafter. The final slot `cN` is the ordinary report-owned commit. Copy slot commands from `seams state`; exactly one slot record is legal at a time.

`checklist_ids` are traceability tags back to the master plan document. Tagging an ID does not by itself mean the seam implements the whole item -- a multi-slot seam commonly covers a full checklist item, and partial coverage stays legal. `seams progress` derives the checklist rollup from these IDs plus the ledger's committed/complete records.

## Report fields

```yaml
---
artifact: seam_report
issue: GH-000
seam_id: "0001"
title: "Short human title"
tier: 1
tier_rationale: "Brief reason the implemented diff remains Tier 1/2/3, anchored to **Approval Tiers**."
checklist_ids: ["CH-001"]
branch: "branch-name"
pr_strategy: "single_pr"
seam_pr_shape: null
merge_strategy: "continue current branch / existing PR sequence"
plan_doc: docs/plans/example.md
plan_path: .seams/GH-000/0001-CH-001-example-plan.md
description: "One paragraph: what this report contains and what actually changed."
summary: "One sentence completion summary for skim context."
key_points:
  - "The most important completed change."
  - "The main verification result."
  - "The remaining risk or follow-up."
changed_files: []
verification_summary: "Not run yet."
followups: []
next_seam: null
created_by: seam_reporter
created_at: "YYYY-MM-DD"
---
```

## Research-report fields (research seams only)

A **research seam** is report-only: no seam plan exists for it. Its report is
the seam-report block above minus the plan/branch plumbing, plus:

```yaml
seam_kind: research            # marks the report-only research lifecycle
question: "One-line inquiry this report answers."
proposed_items: []             # checklist items the findings imply (mirrored
                               # into the draft master plan; free while draft)
```

Lifecycle is two records: `started` when the inquiry opens (the question in
front matter), `complete` when it closes with findings — both with
`--source agent-session:<session-id>`. The report **accretes** between the
two: unlike every other artifact, the stale `started` digest is deliberately
harmless while the inquiry runs — findings are appended freely and only the
closing `complete` record advances state. Research seams never record
`verified`, never commit, and carry no review gate while a human is in the
loop. A refuted hypothesis is a finding — record it so no later session
re-explores the dead end.

## Durable state: the records ledger

All workflow boundaries are recorded with the one mutating command:

```bash
seams state                                          # durable route + the exact legal record commands
seams record <artifact> --outcome <value> --source <structured-evidence>
```

Never compose a record command from memory: `seams state` prints every record that is legal right now, each with a one-line "use when". Outcomes cover reviewer verdicts (`approved`, `approved_with_notes`, `changes_requested` — reports carry `--target implementation|report`), human `/discuss` verdicts (`approved`, `changes_requested`, plus `failed`/`cancelled` attempts that never advance the artifact), implementation checkpoints (`started`, `verified`), the two-phase commit (`committing`, then `committed --source commit:<sha>` validated against the repository; per intermediate slot with `--slot c<k>` and required evidence on multi-slot plans), post-commit handoff (`complete`), and terminal abandonment (`superseded`).

Every record binds the artifact's canonical path and its SHA-256 content digest at recording time. Editing an artifact therefore makes its prior approvals stale and re-enters review automatically — there is no separate "back to review" event. Evidence is structured (`agent-session:`, `discuss-session:`, `verifier-session:`, `monitor:`, `commit:`, `pr:`); PR prose, checkboxes, chat statements, and front-matter fields are rejected.

**Two integrity guarantees, two bindings.**

- **Approval integrity** ("the artifact I approved hasn't changed"): review and
  human approvals bind the **artifact's content digest**. Editing an approved
  plan or report stales its approval and routes it back to review — exactly as
  above.
- **Execution integrity** ("the code I verified is the code being committed"):
  `verified` records bind the **tree hash of the staged/cumulative change** —
  the code the run actually checked — never any document's bytes. Report and
  plan **prose edits have no effect on verified currency**; any **staged code
  change** flips affected `verified` records stale and demands a fresh verify.
  `committing`/`committed` require a `verified` record whose tree hash equals
  the exact tree being committed.

Evidence citations resolve by **coverage, not run-id identity**: a report's
citation of a verification is satisfied whenever a `verified` record covers the
current tree, regardless of which run-id the prose names — `seams state` shows
`citation satisfied by run <id>`. Never re-run verification just to refresh a
run-id in prose.

## Rules

- **Always open and close the YAML block with `---` delimiters.** Start with `---` on line 1, end with a matching `---` on its own line before the body. Without the closing `---`, front-matter extraction (`seams matter`, `seams progress`) reads the whole body as front matter.
- These three fields must **not** echo each other or the body. Each says its thing once:
  - `summary` — one sentence, the skim line.
  - `description` — *why this seam exists* (not what it does; that's `summary`).
  - `key_points` — max 3 bullets another agent needs before opening the body; no restating `summary`.
- `tier_rationale` is one sentence anchored to **Approval Tiers**. Keep detailed tier/gate evidence in the body (plans: **Tier Rationale and Gates**; reports: **Tier and Gate Check**).
- **No lifecycle fields.** Do not add `status`, `review_verdict`, `human_approval`, `implementation_status`, `commit`, `handoff_status`, or `revision_target` to front matter — the CLI ignores them, and writing them signals a false-approval attempt. Record boundaries with `seams record`; confirm the resulting route with `seams state`.
- Reviewer approval and human approval are separate ledger facts. Tier 1/2 need reviewer approval only; master plans and Tier 3 artifacts also stop at the human `/discuss` gate until its completed verdict is recorded.
- Starting implementation, completing verification, beginning a commit, recording its SHA, and completing the PR/CI/review handoff are distinct records. A recorded commit whose handoff is incomplete remains in flight.
- A `changes_requested` record invalidates prior approval and any completed handoff; reports carry `--target implementation|report` so a restart routes findings to the right specialist. A finished session must first be explicitly reopened with `seams set done false`.
- `approved_with_notes` is an **approval**: its notes bind the *next* stage's owner, never edits to the approved artifact itself (which would invalidate the approval via the digest binding). Feedback that requires editing the artifact is always `changes_requested`.
- Whoever owns the evidence records the outcome: reviewers and verifiers run `seams record` themselves as the final act of their own session, rather than reporting a verdict for the coordinator to transcribe.
- The authoritative session-done marker is set separately with `seams set done true`, which refuses while a non-superseded seam is incomplete.
