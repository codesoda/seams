`phase: plan_draft` means this session was scaffolded spike-first: the master
plan is a near-empty **draft** whose goal is a question, not a backlog. The
draft is workable, not blocked — do not treat `plan_draft` like
`needs_master_plan`, and never rush the draft into review just to "unblock"
work. Research seams run against the draft with zero review ceremony while the
human is in the loop; the ledger still records everything, so a crashed
session never re-explores.

**The report is the research seam.** A research seam has no seam plan:

1. **Open** one report per inquiry — `seam_kind: research`, the one-line
   `question` in front matter — and record `started` (copy the exact command
   from `seams state`).
2. **Investigate breadth-first.** Delegate lookups to the read-only support
   agents (`support-file-finder`, `support-callsite-tracer`,
   `support-pattern-scout`, `support-test-scout`, `support-claim-challenger`)
   and synthesize their returns. Write findings into the report as they land,
   citing evidence; the report accretes freely after `started`.
3. **Close** at the inquiry boundary: finish the findings — a refuted
   hypothesis is a finding, recorded once so no later session re-explores it —
   and record `complete`.

**Inquiry boundaries, not message boundaries.** The report stays open while
messages continue the same question; a genuinely new question closes the
current report and opens the next one. Pure steering messages ("try the retry
path", "ignore org-level for now") produce no artifacts.

**Proposed-items accretion.** When findings imply future work, append
checklist items to the draft plan (and list them in the report's
`proposed_items`). Amendments are free while the plan is a draft — no review
event. Checklist IDs are append-only even in a draft: never renumber or
repurpose one, and never edit the plan's goal/success-criteria preamble
casually — it is the fixed star.

**No fixing while diagnosing.** The moment research starts editing code, stop
— that is boundary drift. Converting the work into an implementation seam
requires the approved plan (submit the draft for review first). The ledger
enforces this: implementation seams are rejected while the plan is a draft.

**Two legitimate exits — the answer is mandatory, the plan is optional:**

- **Pivot:** the question turned into real work. Submit the draft plan for
  review (master-plan-reviewer, then the human gate); every checklist item
  should cite research reports already in the ledger. On approval the session
  becomes classic burn-down (`phase: seams_in_progress`).
- **Answered:** the question is resolved and there is nothing to build.
  Confirm with the user, then run `seams set done true`. The research reports
  are the deliverable. Never manufacture checklist items or force a plan
  review to "finish properly" — ending with findings and no plan is success,
  not an abandoned session.
