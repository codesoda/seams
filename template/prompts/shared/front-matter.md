# Seam Front Matter

Every SEAMS plan and report begins with a YAML front-matter block. The front
matter is the **low-context index** for future agents: another agent (or the
coordinator) reads only the front matter to catch up, and reads the full body
below it only when its role actually needs the detail.

Front matter does **not** replace the body. The full reviewable plan or report
still appears below the closing `---` in the same markdown file. Keep long
command output, large diffs, and detailed rationale in the body, not the front
matter.

## Reading order (front matter first)

For prior seam artifacts, read front matter **only** by default. Read a full
prior body only when your assigned role needs that exact artifact body to plan,
review, implement, report, verify scope, or perform an approved git/GitHub
action. The coordinator's front-matter skim (it reads `.seams/<issue>/` to catch
up) relies on these fields existing.

To print only the front matter of one artifact:

```bash
awk 'NR==1 { if ($0 !~ /^---[[:space:]]*$/) exit; next } /^---[[:space:]]*$/ { exit } { print }' .seams/GH-000/0001-example-plan.md
```

To skim every artifact for an issue:

```bash
rg -n "^---$|^artifact:|^issue:|^seam_id:|^title:|^status:|^tier:|^tier_rationale:|^checklist_ids:|^summary:|^description:|^key_points:|^changed_files:|^verification_summary:|^review_verdict:|^commit:|^next_seam:" .seams/{issue}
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
tier_rationale: "Brief reason this is Tier 1/2/3, anchored to .seams/config/_tiers.md."
checklist_ids: ["CH-001"]
branch: "branch-name"
pr_strategy: "single_pr" # per .seams/config/_branching.md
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

`checklist_ids` are traceability tags back to the source plan document. They do
**not** mean the seam must implement the whole checklist item.

## Report fields

```yaml
---
artifact: seam_report
issue: GH-000
seam_id: "0001"
title: "Short human title"
status: reported         # reported | reviewed | approved | committed | superseded
tier: 1
tier_rationale: "Brief reason the implemented diff remains Tier 1/2/3, anchored to .seams/config/_tiers.md."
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

- **Always open and close the YAML block with `---` delimiters.** The block must
  start with `---` on line 1 and end with a matching `---` on its own line before
  the markdown body begins. Without the closing `---`, front-matter extraction
  tools (the `awk` command above, the coordinator's skim) read the entire
  document body as front matter.
- These three fields must **not** echo each other or the body. Each says its own
  thing once:
  - `summary` — one sentence, the skim line.
  - `description` — *why this seam exists* (not what it does; that's `summary`).
  - `key_points` — max 3 bullets another agent needs before opening the body;
    no restating `summary`.
- `tier_rationale` is one sentence anchored to `.seams/config/_tiers.md`. Keep
  the detailed tier/gate evidence in the body (plans: **Tier Rationale and
  Gates**; reports: **Tier and Gate Check**).
- Update front matter when review status, `commit`, or `next_seam` changes
  (`status: committed` + the short SHA after commit; `review_verdict` after each
  review).
- Set `commit:` to the short SHA on commit — it's the skim signal the coordinator
  uses to see which seams are already shipped (the authoritative session stop is
  the `seams.done` marker in `.seams/seams.toml`, not this field).
