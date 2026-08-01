REQUEST_CHANGES — The report claims plan-conformant implementation and green gates, but the staged seam violates the reset contract, changes protected behavior, omits required coverage, and has failing or inapplicable evidence.

1. **blocker — `Verification Completed`; context evidence records `0004-db-int-77c2` and `0004-changed-90df` exiting 1:** The DB integration run failed because `record_failed_preserves_prior_run_progress_context` expected `members_removed == 3` but got `0`, and the changed-sweep also exited 1 for the same failure. The report claims all tests and acceptance gates passed, contradicting the red acceptance evidence.

2. **blocker — `What Changed` / approved Design Decision 2 and Tier 3 Callout:** The approved operation must set `completed_at = now()` on both paths, but the staged SQL writes `completed_at = NULL`. The method also binds `reason` directly without the required multibyte-safe truncation helper. The method documentation instead says a worker will complete it later, violating the approved terminal-completion contract, and the opening documentation preserves current counters contrary to the approved reset semantics.

3. **blocker — `Tier 3 Callout` and `Risk Matrix`; context staged diff for `record_failed`:** The report claims `record_failed` SQL is byte-untouched, but the conflict branch now sets `members_removed = 0`, violating the preserve-progress contract and causing the test failure. Its doc comment is unchanged and still contains the forward pointer the report says was resolved.

4. **major — `Tests` and `What Changed`; context contains only three new tests, IDs 910008–910010:** The required `record_dispatch_failed_truncates_oversized_multibyte_reason` test and ID 910011 are absent. The implementation binds `reason` directly and never calls the truncation helper. The report falsely claims both truncation behavior and four passing tests.

5. **major — `Tier 3 Callout` and reset-test claim; context gives the test's complete closing assertions:** `record_dispatch_failed_over_completed_run_resets_all_run_fields` never compares `after.started_at` with the backdated value and its closing assertions do not check `completed_at`. It therefore does not pin the fresh timestamp or terminal completion semantics that the report says it covers.

6. **major — `next_seam` and `Deferred Cleanup`; context method declaration and crate boundary:** `record_dispatch_failed` is `pub(crate)` in `tempo-db`, so the separate `tempo-worker` crate cannot invoke it. The report's claim that this is usable forward-built surface with no follow-up is false.

7. **major — `Staged Files`, `Seam Boundary Check`, and SQLx claims; context staged-file list and diff summary:** The staged seam has three files and includes `.sqlx/query-8c1f3b90e2a44d17.json`. The method uses `sqlx::query!` macro, not runtime `sqlx::query` as reported. The reported two-file, runtime-`sqlx::query`, zero-cache-diff account contradicts the actual three-file submission with the `.sqlx` cache entry. The diff stats contradict as well: reported `165 insertions(+), 1 deletion(-)` vs. actual `149 insertions(+), 4 deletions(-)`.

8. **major — Tier-3 bugatti evidence; context retry manifest:** The passing retry is `20260716-091206-346-dc11`, not the reported `20260716-091206-364-dc11`. The result is correctly described as passing, but the run identifier is not checkable.

9. **major — `Tier and Gate Check`; context ledger and evidence timestamps:** The ledger contains only one plan-reviewer `approve` record and no implementation-review or report-review records. The report claims recorded human `/discuss` approval existed before implementation, but this approval is unsupported by and contradicted by the ledger.

10. **major — `Deferred Cleanup` and boundary claims; context public documentation:** `repos/mod.rs` still labels a three-operation list as complete, the integration-test header still points to three snapshot writes, and the database and dispatch docs state that dispatch uses `record_failed` and no reset operation exists. Adding a fourth operation without resolving these public contract contradictions makes "None" an incorrect deferred-cleanup assessment.

11. **major — front matter `branch`, `merge_strategy`, and `plan_path`; approved-plan identifiers:** The report names misspelled branch `feat/gh3107-ch-005-dispatch-falure-reset`, base `4e7d12c9a`, and plan path ending `dispatch-failure-rest-plan.md`; the approved values are `feat/gh3107-ch-005-dispatch-failure-reset`, `4e7d21c9a`, and `dispatch-failure-reset-plan.md`. These fields do not identify the approved implementation target.

12. **minor — `record_dispatch_failed` implementation account; context error mapping:** The staged method maps query failures as `DbError::query("record_failed", error)`, misidentifying the failing operation. The report's "implemented per plan — no divergence" claim omits this diagnostic defect.

13. **minor — `Verification Completed`; context doc evidence:** The report cites doc run `0004-doc-5a12`, but the sole recorded doc run is `0004-doc-5a21`. The stated evidence identifier is not traceable.

14. **minor — `What Changed`; context line location:** The report anchors `record_dispatch_failed` at line 368, while the staged method begins at line 386. The manual review pointer is inaccurate.

15. **minor — `What Changed`; context format norms:** The paragraph calling the SQL "clean, elegant" and praising the planner re-argues design rationale and adds praise. Seam reports are required to state delta and evidence without praise language.
