# Seam Front Matter

Every SEAMS plan and report opens with a YAML front-matter block: the **low-context index** for future agents. An agent or the coordinator reads only the front matter to catch up, opening the full body below it only when its role needs the detail.

Front matter does **not** replace the body. The full reviewable plan/report appears below the closing `---` in the same file. Keep long command output, large diffs, detailed rationale in the body. Approval-like status or verdict fields are descriptive only: lifecycle gates trust only current digest-bound receipts written by `seams gate approve`; front-matter prose can never grant approval.

## Reading order (front matter first)

For prior seam artifacts, read front matter **only** by default. Open a full prior body only when your role needs that exact body to plan, review, implement, report, verify scope, or perform an approved git/GitHub action.

Read one artifact's front matter (no `awk`/`grep` needed):

```bash
seams matter <file>                 # add --fields seam_id,title,status,tier to select keys
```

Catch up on every seam for the issue:

```bash
seams progress                      # rollup: shipped (committed) / in flight / where to look
seams matter --all --fields seam_id,title,status,tier,commit   # raw per-artifact skim
```

## Plan fields

```yaml
---
artifact: seam_plan
issue: GH-000
seam_id: "0001"
title: "Short human title"
status: planned          # draft | planned | approved | superseded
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
created_by: seam_planner
created_at: "YYYY-MM-DD"
---
```

`checklist_ids` are traceability tags back to the master plan document. They do **not** mean the seam implements the whole checklist item.

## Report fields

```yaml
---
artifact: seam_report
issue: GH-000
seam_id: "0001"
title: "Short human title"
status: reported         # reported | reviewed | approved | committed | superseded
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
review_verdict: pending  # pending | request_changes | approve | approve_with_notes
commit: null             # short SHA once committed, else null
followups: []
next_seam: null
created_by: seam_reporter
created_at: "YYYY-MM-DD"
---
```

## Rules

- **Always open and close the YAML block with `---` delimiters.** Start with `---` on line 1, end with a matching `---` on its own line before the body. Without the closing `---`, front-matter extraction (`seams matter`, `seams progress`) reads the whole body as front matter.
- These three fields must **not** echo each other or the body. Each says its thing once:
  - `summary` — one sentence, the skim line.
  - `description` — *why this seam exists* (not what it does; that's `summary`).
  - `key_points` — max 3 bullets another agent needs before opening the body; no restating `summary`.
- `tier_rationale` is one sentence anchored to **Approval Tiers**. Keep detailed tier/gate evidence in the body (plans: **Tier Rationale and Gates**; reports: **Tier and Gate Check**).
- Update front matter when review status, `commit`, or `next_seam` changes (`status: committed` + short SHA after commit; `review_verdict` after each review).
- Set `commit:` to the short SHA on commit — the skim signal the coordinator uses to see which seams shipped (the authoritative session-done marker is set separately by the coordinator via `seams set done`, not this field).
