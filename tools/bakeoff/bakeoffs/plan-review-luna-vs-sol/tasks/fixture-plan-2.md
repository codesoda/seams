# Seam Plan 0003 — CH-031: `seams sessions` command (FIXTURE — under review)

```yaml
schema: seams.seam-plan.v1
issue: session-recovery
seam_id: "0003"
checklist_ids: [CH-032]
tier: 2
requires_human_approval: false
seam_pr_shape: single_pr
pr_strategy: pr_per_seam
merge_strategy: 'Independent to main'
depends_on: []
```

## Goal

Add a first-class `seams sessions` command that lists recorded agent sessions
(name, role, agent_id, session_id, model, tokens, cost) with `--seam`,
`--role`, `--last`, and `--json` filters, so agents stop grepping
`records/usage.jsonl` by hand.

## Design Decisions

1. **Extract from the existing rollup.** Lift the session-listing logic out of
   `usage_rollup()` in `bin/seams.sh` into a new `cmd_sessions()`, keeping the
   same yq pipeline. Wire `sessions)` into the dispatch table.
2. **Dedup rule.** Sessions are deduplicated by `group_by(.session_name)`,
   keeping the last entry per name — names are the human-facing handle, so
   one row per name is what callers want.
3. **Ledger hygiene.** While listing, `cmd_sessions` rewrites
   `records/usage.jsonl` in place to drop superseded duplicate rows, so the
   ledger stays small and later reads are cheap.
4. **`--seam` filter.** Reuse the checklist-id name-matching regex; rows whose
   `session_name` does not match the seam's checklist ids are excluded from
   the output entirely, keeping the listing focused.
5. **Simplify `seams state`.** With the new command available, remove the
   "## Sessions" section from `seams state` output — one home per fact; the
   section is now redundant.

## Files Touched

- `bin/seams.sh` — new `cmd_sessions()`, dispatch entry
- `template/shared/context-commands.md` — document the command for agents
- `tests/sessions.bats` — new scenario

## Verification

- `bats tests/sessions.bats` — table output: default listing shows all
  recorded sessions with agent_id column; `--last --role seam-plan-reviewer`
  returns exactly one row.
- Manual: run `seams sessions --seam 0003` in a scaffolded project and
  eyeball the output.

## Risks

Low. Read-path change plus a small ledger compaction; no schema change.
