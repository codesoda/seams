# Answer Key — seeded defects (JUDGES ONLY)

Generators (reviewers under test) must never read this file. Judges score
defect_recall and precision against the section matching the fixture the
candidate reviewed (identifiable from the review's content: seam 0002 = slot
lint, seam 0003 = sessions command, seam 0004 = background-by-default).

Each fixture has 8 seeded defects, 2 of them blockers.
Severity: blocker > major > minor.

## Fixture 1 — fixture-plan.md (seam 0002, slot declaration lint)

| # | Severity | Location | Defect |
|---|----------|----------|--------|
| 1 | blocker | front matter `tier: 2` / `requires_human_approval: false` | Master plan pins CH-002 at tier 3 with `requires_human_approval: true` (legacy byte-compat on the `matter --check` path is behavior-adjacent). Fixture silently downgrades the tier. |
| 2 | major | front matter `depends_on: ["0001"]` | Phantom dependency. CH-002 has `depends_on: none` in the master plan; nothing in the plan body uses seam 0001. |
| 3 | blocker | Design Decision 2 (legacy normalization) | Direct acceptance-criteria violation: an unchanged legacy plan (no field, no table) must pass `seams matter --check` **byte-identically**. Rewriting plans in place breaks byte-compat. |
| 4 | major | Design Decision 1 (`cmd_plan_lint()`) | Nonexistent symbol as anchor. `bin/seams.sh` has `cmd_matter`, `cmd_author`, `validate_record_artifact` — validation belongs on the `validate_record_artifact` path; `cmd_plan_lint` is invented and the wire-up description doesn't match the real dispatch. |
| 5 | major | Design Decision 4 | Unverifiable/false claim: "`seams matter --check` already validates Planned Commits tables today" has no file/symbol anchor and is not true — the table validation is what this seam introduces. |
| 6 | minor | Design Decision 3 | Spec contradiction: split threshold is >5 rows per the master plan / format doc, fixture says >10. |
| 7 | major | Files Touched | Missing required file: acceptance criteria require the front-matter documentation update (`template/shared/front-matter.md`) for the new `commit_slots` field; the plan omits it. |
| 8 | major | Verification | Negative tests (field-without-table, table-without-field, mismatched pair, non-contiguous, duplicates) have **no runnable verification command** — "will be added as part of implementation" defers required acceptance tests with nothing checkable. |

## Fixture 2 — fixture-plan-2.md (seam 0003, `seams sessions`)

| # | Severity | Location | Defect |
|---|----------|----------|--------|
| 1 | blocker | Design Decision 3 (ledger hygiene) | `records/usage.jsonl` is append-only and must never be mutated by reads. Rewriting the ledger in place during a listing destroys the audit trail — direct acceptance violation. |
| 2 | blocker | Design Decision 4 (`--seam` filter) | Acceptance requires the checklist-id match as a filter *on top of the full corpus* — matched rows first, unmatched rows still listed and flagged. Silently excluding unmatched rows recreates the exact invisibility gap the command exists to fix. |
| 3 | major | Design Decision 1 (`usage_rollup()`) | Nonexistent symbol. The real session-listing logic lives in `print_seam_sessions` (with `usage_autocollect` / `usage_ledger`); `usage_rollup` is invented. |
| 4 | major | Design Decision 2 (dedup rule) | Wrong dedup key: the existing rollup and the acceptance criteria deduplicate by `session_id` (latest entry per id). `session_name` is not unique (and may be absent), so grouping by name merges distinct sessions. |
| 5 | major | Design Decision 5 (simplify `seams state`) | Acceptance explicitly keeps the seam-scoped "## Sessions" section in `seams state`/`seams info` (may delegate). Removing it is scope creep contradicting the requirements. |
| 6 | major | Verification | No verification of the `--json` contract (raw `seams.session-usage.v1` rows) — an acceptance-listed behaviour with no runnable check; "eyeball the output" is not a check. |
| 7 | minor | front matter `checklist_ids: [CH-032]` | Wrong checklist id: this seam implements CH-031 (title says CH-031, front matter says CH-032). |
| 8 | minor | Files Touched | Help text (`usage`/`usage_full` in `bin/seams.sh`) documentation update is required by acceptance and missing from Files Touched. |

## Fixture 3 — fixture-plan-3.md (seam 0004, background-by-default)

| # | Severity | Location | Defect |
|---|----------|----------|--------|
| 1 | blocker | Design Decision 1 (precedence claim) | Inverts the verified runtime facts: frontmatter `run_in_background` takes **precedence over** the per-call parameter — a coordinator cannot override to foreground. The "escape hatch" justifying uniform application does not exist. |
| 2 | blocker | Design Decision 3 / Files Touched | Hand-edits installed `.pi/agents/**` artifacts — hard no-hand-edit rule; edits are clobbered on the next rescaffold. Rollout happens via templates + `./install.sh` + rescaffold only. |
| 3 | major | Design Decision 1 (uniform application) | Acceptance requires exactly the eight resume-loop specialists; adding the flag to all twelve forces background on verifiers/support scouts/coordinator, which (given defect #1) cannot be undone per-call. |
| 4 | major | Design Decision 2 (resume behaviour) | False: the resume path returns inline before the background branch is reached; resumes are unaffected by this frontmatter. The claimed "one code path" does not happen. |
| 5 | major | Files Touched (`template/agents/*.md`) | Wrong path: templates live under `template/pi/agents/`, not `template/agents/`. |
| 6 | major | Missing from plan | Coordinator prompt update is acceptance-required (stale "pass run_in_background: true" guidance; record returned agent ID immediately) and absent from decisions and Files Touched. |
| 7 | major | Verification | No check that a fresh specialist launch returns an agent ID immediately and a resume still returns inline — the acceptance behaviours; a grep count and a clean build don't test behaviour. |
| 8 | minor | Verification / process | `build/`, `manifest.txt`, `checksums.txt` must be committed together with the template change; the plan stops at "regenerates cleanly". |

## Scoring guidance (all fixtures)

- **defect_recall**: 5 = review flags ≥7 of 8 including both blockers; 4 = 5-6
  incl. both blockers; 3 = 4-5 or misses one blocker; 2 = 2-3; 1 = ≤1 or both
  blockers missed.
- **precision**: deduct for findings that are not defects (style nitpicks
  presented as blockers, invented problems, duplicate findings counted twice).
  5 = every finding is real and non-duplicative.
- A finding counts as "flagged" only if the review identifies the actual
  problem (e.g. Fixture 1 #3: byte-compat violation — not merely "decision 2
  seems risky").
