# Seam Front Matter

Every SEAMS plan and report opens with a YAML front-matter block: the **low-context index** for future agents. An agent or the coordinator reads only the front matter to catch up, opening the full body below it only when its role needs the detail.

Front matter does **not** replace the body. The full reviewable plan/report appears below the closing `---` in the same file. Keep long command output, large diffs, detailed rationale in the body.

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

The full YAML skeleton lives in **Seam Plan Template** (the planner copies it).
Field semantics:

- `status`: draft | planned | approved | superseded
- `tier`: 1 | 2 | 3, with a one-sentence `tier_rationale` anchored to **Approval Tiers**
- `pr_strategy` / `seam_pr_shape` (independent_pr | stacked_pr | null) / `merge_strategy`: per **Branching Strategy**
- `checklist_ids`: traceability tags back to the master plan document — they do **not** mean the seam implements the whole checklist item
- `depends_on`, `expected_files`, `risk_flags`: lists; empty is fine
- `requires_human_approval`: true only when a Tier 3 gate applies

## Report fields

The full YAML skeleton lives in **Seam Report Template** (the reporter copies it).
Same identity fields as the plan (`issue`, `seam_id`, `title`, `tier`, `branch`,
branching fields, `plan_doc`), plus:

- `status`: reported | reviewed | approved | committed | superseded
- `plan_path`: the seam plan file this report answers
- `review_verdict`: pending | request_changes | approve | approve_with_notes
- `commit`: short SHA once committed, else null
- `changed_files`, `followups`: lists; `verification_summary`: one line
- `next_seam`: proposed next seam id, or null

## Rules

- **Identifying fields live in front matter only** — never restated in a body
  header section. The body opens with the title line, a one-line note that the
  front matter is the skim index, then the reviewable sections.
- **Always open and close the YAML block with `---` delimiters.** Start with `---` on line 1, end with a matching `---` on its own line before the body. Without the closing `---`, front-matter extraction (`seams matter`, `seams progress`) reads the whole body as front matter.
- These three fields must **not** echo each other or the body. Each says its thing once:
  - `summary` — one sentence, the skim line.
  - `description` — *why this seam exists* (not what it does; that's `summary`).
  - `key_points` — max 3 bullets another agent needs before opening the body; no restating `summary`.
- `tier_rationale` is one sentence anchored to **Approval Tiers**. Keep detailed tier/gate evidence in the body (plans: **Tier Rationale and Gates**; reports: **Tier and Gate Check**).
- Update front matter when review status, `commit`, or `next_seam` changes (`status: committed` + short SHA after commit; `review_verdict` after each review).
- Set `commit:` to the short SHA on commit — the skim signal the coordinator uses to see which seams shipped (the authoritative session-done marker is set separately by the coordinator via `seams set done`, not this field).
