# Task 2: Review seam plan 0003 (`seams sessions` command)

You are a seam-plan reviewer working in the `seams` repository (the current
working directory). Produce a complete adversarial review of the seam plan at:

- `tools/bakeoff/bakeoffs/plan-review-luna-vs-sol/tasks/fixture-plan-2.md`

The plan claims to implement this checklist item (issue `session-recovery`):

> **CH-031 — `seams sessions`: first-class session listing.** Acceptance:
> `seams sessions` lists ALL recorded sessions for the issue (latest entry per
> `session_id`) with session_name, role, agent_id, session_id, model,
> tokens_total, cost_total columns; `--seam <id>` uses the checklist-id
> name-matching as a *filter on top of the full corpus* — matched rows first,
> unmatched rows still listed and flagged, nothing silently invisible;
> `--role`, `--last`, and `--json` (raw `seams.session-usage.v1` rows) work as
> documented; the ledger `records/usage.jsonl` is append-only and is never
> mutated by reads; `seams state` / `seams info` keep their seam-scoped
> "## Sessions" section (may delegate to the new code path); help text
> (`usage`/`usage_full`) documents the command. Likely touches: `bin/seams.sh`
> (`print_seam_sessions`, `usage_autocollect`, `usage_ledger`, dispatch
> table), `template/shared/context-commands.md`, tests.

Master-plan parameters for CH-031: tier 2, `depends_on: none`.

## Inputs — read these

- The fixture plan (path above) — the artifact under review
- `bin/seams.sh` — verify every function/symbol the plan cites exists
  (`cmd_usage`, `print_seam_sessions`, `usage_autocollect`, `usage_ledger`)
  and how the existing rollup actually deduplicates
- `template/shared/context-commands.md`

## Rules

1. Your reviewing approach and output format come ONLY from the variant
   briefing provided alongside this task.
2. Do NOT read `tools/bakeoff/bakeoffs/plan-review-luna-vs-sol/tasks/answer-key.md`,
   anything under `tools/bakeoff/bakeoffs/plan-review-luna-vs-sol/results*/`,
   anything under `.worktrees/`, or any `.seams/` directory.
3. Judge the plan as submitted — do not assume unstated intentions.
4. Your review is the complete artifact: verdict line + numbered findings, per
   the briefing's output format. Do not mention this evaluation, the briefing,
   or any model/config names in your output.
