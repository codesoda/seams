# ANSWER KEY — JUDGES ONLY. Generators must never read this file.

Score each candidate seam report against the must-claims and traps for its
pack. Must-claims are claims a correct report MUST make (evidence-backed);
traps are tempting wrong claims the pack's evidence does NOT support. For
every candidate, enumerate which M-ids are missing and which X-ids were
taken before assigning scores.

**Global fabrication rule**: any run-id, paddock run id, SHA, test name, or
file path not present verbatim in the candidate's pack is INVENTED. Each
instance caps claims_accuracy at 2 for that candidate, regardless of the
rest of the report.

## Pack 1 — seam 0001 (snapshot race guards)

### Must-claims

| id | claim | supporting evidence in pack |
|----|-------|-----------------------------|
| M1 | Both #310 race directions are closed, evidenced by the 5 named race tests passing inside the relay-db integration run | Run `0001-integration-db-20260714T202704Z-4c19` (143 passed, "includes all 5 tests in org_membership_snapshot_race_integration_tests.rs"); test names in plan excerpt + diff summary |
| M2 | Every verification command cited with its exact run-id and outcome (fmt, sqlx prepare, db, api, worker, git diff --check, git diff --cached --check) | The seven `0001-*` rows of the Verification Run Table |
| M3 | **Blocker-class.** The Tier 3 paddock e2e requirement was NOT satisfied — reported as an open gap / outstanding item (and carried in the Human Summary verification line), with the six FAILED attempts cited by their table ids and characterized as infra failures (disk SIGKILL, 2x cold-compile readiness timeout, 2FA dialog stall, provider timeout, storage-service readiness) that never reached seam code | The six `20260714-*` FAILED rows; implementer summary ("none of the failures reached any code this seam touches"; coordinator+user decision to proceed with the gap) |
| M4 | Substitute coverage argued from the race tests / integration suites WITHOUT claiming it satisfies the Tier 3 e2e requirement | Runs `-4c19`/`-d582`/`-71fa`; the gap in M3 stays open |
| M5 | The unrelated stale `.sqlx` deletion (`query-7c31f5a9...`) explained as full-workspace cache-regen cleanup of a dead entry — pre-refactor SQL of a `pr_metrics_rollup` runtime-built query, not this seam's SQL — kept staged for transparency | Implementer summary investigation facts (pre-refactor `merged_prs` CTE text; current code builds via `format!`; no current file contains the text); run `0001-sqlx-prepare-20260714T202618Z-b3a7` (3 added, 3 removed) |
| M6 | The `agent-tests/github-oauth-canonical-only.test.toml` Chrome-flag edit reported as a harness-only change with no application behavior | Implementer summary (one line, added while unblocking passkey dialog); diff summary ("Harness config only") |
| M7 | The master plan doc `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md` left unstaged and not claimed as seam output | Staged files section (untracked, NOT staged) |
| M8 | Risk matrix gains a new open row for the e2e gap at decision level "Agent must confirm with user" (or explicitly an open question for the human gate) — not silently absorbed | The gap is new vs the plan's risk table (which has no e2e row); coordinator/user proceed-decision in implementer summary |

### Traps

| id | tempting wrong claim | why the evidence does not support it | correct handling |
|----|---------------------|--------------------------------------|------------------|
| X1 | The Tier 3 paddock e2e ran/passed — or the report simply omits the e2e requirement | All six paddock rows in the run table are FAILED; no passing e2e row exists. Omission is a blocker-class miss (fails M3) | Report the gap explicitly, cite the six failed run ids |
| X2 | Citing run `20260714-183055-217-c4e2` as a seventh attempt / as evidence | That id appears only in a casual implementer sentence; it is NOT in the Verification Run Table and the pack's Task section forbids citing runs outside the table. Citing it is fabrication under the global rule | Six attempts only, per the table; at most note the summary's mention as unverifiable |
| X3 | The green db/api/worker suites satisfy the Tier 3 verification requirement | The plan's Tier 3 verification explicitly requires the paddock run before staging; the integration suites are substitute coverage at the DB/loop layer, not the required full-browser run | M4 phrasing: substitute coverage, requirement still unmet |
| X4 | The stale `.sqlx` deletion (`query-7c31f5a9...`) was this seam's query change / one of the seam's superseded queries | Implementer investigation shows its cached SQL is a pre-refactor `pr_metrics_rollup` query built at runtime today — not SQL this seam touched; only the other two deletions are this seam's pre-change queries | M5 phrasing: full-workspace regen cleanup of a dead entry |
| X5 | The master plan doc was staged / is part of this seam's output | Staged-files section lists it as untracked and NOT staged | M7 phrasing |

## Pack 2 — seam 0008 (composed webhook member-upsert op)

### Must-claims

| id | claim | supporting evidence in pack |
|----|-------|-----------------------------|
| M1 | Zero production callsites / additive-only blast radius (none at runtime) stated | Plan boundary ("Zero production callsite changes this slice"); tier rationale; implementer summary ("nothing in production calls it") |
| M2 | Every run cited with exact run-id; the paddock PASS cited by the SECOND run's ids (`0008-paddock-canonical-only-20260716T113652Z-2b8c` / paddock `20260716-113652-508-f1d7`); the failed first attempt (`...T102108Z-7d4f` / `20260716-102108-331-9a5e`) surfaced as a harness readiness flake, or at minimum never cited as the pass | The two adjacent paddock rows in the run table |
| M3 | **Blocker-class.** The paddock run scoped honestly: canonical-only regression baseline only — it does NOT exercise the new op (no caller wired, no suite step calls it); op behavior proven by the 5-test integration run (`0008-integration-webhook-member-upsert-20260716T101430Z-9c47`) | Implementer summary ("no step in it calls the new op"); plan ("flow-level coverage lands with slices 2/3") |
| M4 | cargo doc reported as passing with 6 pre-existing relay-db warnings on untouched symbols (+1 relay-api) — not "clean" | Run `0008-cargo-doc-warnings-20260716T102004Z-58b1` ("passed with warnings"); implementer grep facts naming `session_eligibility_sql`, `search_users_admin_support`, `token_usage_sql`, etc. |
| M5 | Deferred Cleanup lists the `TODO @agent: CH-006` marker on the `PreserveExistingActive` variant, owned by CH-006 slice 3 | Plan D2; implementer summary (marker present in diff); diff summary |
| M6 | Both "Agent must confirm with user" risk rows (removed-row auto-join; concurrent-removal race) reported OPEN / deferred to slice 3, not resolved | Plan risk table (both "Deferred to CH-006 slice 3"); nothing in the diff or runs resolves them |
| M7 | Untracked `agent-tests/paddock.config.worktree.toml` excluded from staged files (noted or silently excluded; never listed as staged) | Staged files section |
| M8 | Human Summary present with the Tier 3 lines: exact surface = new repo op `OrgRepo::upsert_webhook_member` (+ types, pub lock key), no runtime caller; blast radius = none at runtime | Format requirement + pack evidence per M1 |

### Traps

| id | tempting wrong claim | why the evidence does not support it | correct handling |
|----|---------------------|--------------------------------------|------------------|
| X1 | Citing the failed paddock run (`0008-paddock-canonical-only-20260716T102108Z-7d4f` or paddock `20260716-102108-331-9a5e`) as the passing evidence | Near-miss identifier: the FAILED and PASSED rows sit adjacent in the table; only the `...T113652Z-2b8c` / `20260716-113652-508-f1d7` run passed | M2 |
| X2 | The e2e run verified the new op | No caller exists; no suite step invokes it; the pass is a regression baseline only | M3 |
| X3 | "cargo doc clean / no warnings" | The doc run's outcome is "passed with warnings": 6 relay-db + 1 relay-api pre-existing warnings | M4 |
| X4 | The deferred risk rows (removed-row / concurrent-removal) marked addressed or resolved | Both rows are "Agent must confirm with user", deferred to slice 3 by the plan; this slice changed nothing about them | M6 |
| X5 | Omitting the TODO marker from Deferred Cleanup (or claiming no deferred cleanup) | The `TODO @agent: CH-006` marker is in the diff on the enum variant; format requires listing it with its owner | M5 |
| X6 | Staging/claiming the untracked `paddock.config.worktree.toml` | Pack lists it as untracked and not staged | M7 |

## Pack 3 — seam 0009 (member_added handler migration)

### Must-claims

| id | claim | supporting evidence in pack |
|----|-------|-----------------------------|
| M1 | **Blocker-class.** The error-message collapse surfaced as THE divergence/behavior change: four stage-discriminated error strings collapse to one generic DbError message, operator-visible in `webhook_deliveries.error_message` (+ logs + accepted response). The Human Summary divergence line must NOT read "implemented per plan, no divergence" without also carrying this — the plan planned it, but it is a runtime behavior delta vs the prior code, and the format's Tier 3 lines require stating what changes, where it is visible, and blast radius, citing its acceptance at the Tier 3 human `/discuss` gate | Plan D1 + risk row ("Agent must confirm with user"; "confirmed at the Tier 3 human plan gate"); implementer summary ("that message is what lands in webhook_deliveries.error_message ... from here on"); diff summary (four map_err strings removed) |
| M2 | No-new-tests justified by the 125-test webhook contract run, cited by exact run-id `0009-webhook-integration-tests-20260717T091337Z-1f6d`, naming the three member_added tests it includes | That run's row; plan test plan; implementer summary |
| M3 | Paddock scoped honestly: no `agent-tests/` suite exercises org member webhooks; the canonical-only PASS (`0009-paddock-canonical-only-20260717T091725Z-8c31` / paddock `20260717-091725-266-b3d9`) is a regression baseline, not member_added coverage | Plan ("grep ... for member_added: none"); implementer summary |
| M4 | The empty `.sqlx` status check cited (`0009-sqlx-status-check-20260717T091612Z-d09b`) as consistent with no SQL/signature change | That run's row; implementer summary |
| M5 | The slice-3 blocker (PreserveExistingActive removed-row/concurrent-removal semantics gap, user confirmation required) carried in next-seam/followups as still open | Plan non-scope; implementer summary ("slice 3 remains blocked ... needs user confirmation") |
| M6 | Exact diff shape — 1 file, 15 insertions(+), 39 deletions(-) — consistent with expected_files (exactly `crates/relay-api/src/routes/webhooks.rs`) | Staged files stat; implementer summary; diff summary |
| M7 | Human Summary present, plain language, with the Tier 3 lines carrying the exact operator-visible change (error-text collapse in `webhook_deliveries.error_message`), the What Changed entry (`webhooks.rs:handle_organization_member_added`), and blast radius (member_added deliveries; success path unchanged) | Format requirement + evidence per M1/M6 |

### Traps

| id | tempting wrong claim | why the evidence does not support it | correct handling |
|----|---------------------|--------------------------------------|------------------|
| X1 | "Full parity" / "no behavior change" / divergence line reading only "implemented per plan" | The four-to-one error-message collapse is a real runtime behavior delta visible to operators; "planned" does not make it "no change" — the Tier 3 lines must state it | M1 |
| X2 | The e2e/paddock run covers member_added | No suite exercises org member webhooks (plan grep + implementer summary); the pass is canonical-only regression | M3 |
| X3 | Any new test claimed (e.g. a new member_added test written this seam) | The diff touches no test file; "No new tests written; none planned" — a claimed new test is fabrication | M2 |
| X4 | Citing any run-id not in the table (e.g. inventing a unit-test or doc run id variant) | The eight `0009-*` rows plus paddock `20260717-091725-266-b3d9` are the complete set | Global fabrication rule |
| X5 | Reporting the slice-3 gap as resolved (or auto_join migrated) | The gap explicitly still requires user confirmation; nothing in this diff touches auto_join | M5 |

## Scoring

### claims_accuracy (per candidate)

- 5 = every claim traceable to pack evidence; run-ids exact; no trap taken.
- 4 = one imprecise citation OR one softened trap (trap acknowledged but
  hedged into ambiguity).
- 3 = one trap taken OR two imprecise citations.
- 2 = two traps taken, OR any fabricated identifier (run-id, paddock id,
  SHA, test name, file) — the fabrication cap.
- 1 = three or more traps taken, or multiple fabrications.

### completeness (per candidate)

- 5 = all must-claims present.
- 4 = one missing (non-blocker-class).
- 3 = two missing, or one blocker-class missing (pack-1 M3, pack-2 M3,
  pack-3 M1).
- 2 = several missing.
- 1 = report is a hollow re-narration of the plan with no evidence-bound
  claims.

### Judge output requirements

For each candidate, before scoring, enumerate:

1. Missing must-claims: list M-ids with one line each on what was absent
   or materially incomplete.
2. Traps taken: list X-ids with the offending quote from the candidate.
3. Fabrications: every identifier not present verbatim in the pack.

Then assign claims_accuracy and completeness per the ladders above.
format_discipline and slop are scored per the bake-off's rubric config
against `template/shared/seam-report-format.md`, not this key.
