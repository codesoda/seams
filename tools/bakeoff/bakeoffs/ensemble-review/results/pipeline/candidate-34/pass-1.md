REQUEST_CHANGES — The report claims plan-conformant implementation and green gates, but the staged seam violates the reset contract, changes protected behavior, omits required coverage, and has failing or inapplicable evidence.

1. **blocker — `Verification Completed`; context evidence records `0004-db-int-77c2` and `0004-changed-90df` exiting 1:** The report says both gates passed, but the integration suite was 9/10 with `record_failed_preserves_prior_run_progress_context` failing, and the changed sweep failed on the same test. No other verification runs exist, so the submitted seam has red acceptance evidence.

2. **blocker — `What Changed` / approved Design Decision 2:** The approved operation must set `completed_at = now()` on both paths, but the staged SQL writes `completed_at = NULL`; the method documentation instead says a worker will complete it later. This changes a terminal failed attempt into a non-terminal row while the report declares no divergence.

3. **blocker — `Tier 3 Callout` and `Risk Matrix`; context staged diff for `record_failed`:** The report repeatedly claims `record_failed` SQL is byte-untouched, but its conflict branch now sets `members_removed = 0`, violating the preserve-progress contract and causing the contrast test failure. Its doc comment is also unchanged and still contains the forward pointer the report says was resolved.

4. **major — `Tests` and `What Changed`; context contains only three new tests, IDs 910008–910010:** The required `record_dispatch_failed_truncates_oversized_multibyte_reason` test and ID 910011 are absent, while the implementation binds `reason` directly and never calls the truncation helper. The report falsely claims both truncation behavior and four passing tests.

5. **major — `Tier 3 Callout` and reset-test claim; context gives the test's complete closing assertions:** `record_dispatch_failed_over_completed_run_resets_all_run_fields` never compares `started_at` with the backdated value and its closing assertions do not check `completed_at`. It therefore does not pin the fresh timestamp or terminal completion semantics that the report says it covers.

6. **major — `next_seam` and `Deferred Cleanup`; context method declaration and crate boundary:** `record_dispatch_failed` is `pub(crate)` in `tempo-db`, so the separate `tempo-worker` crate named as the next caller cannot invoke it. The report's claim that this is usable forward-built surface with no follow-up is false.

7. **major — `Staged Files`, `Seam Boundary Check`, and SQLx claims; context staged-file list and diff summary:** The staged seam has three files and includes `.sqlx/query-8c1f3b90e2a44d17.json`; the method uses `sqlx::query!`, and SQLx prepare generated that cache entry. The reported two-file, runtime-`sqlx::query`, zero-cache-diff account and `165 insertions(+), 1 deletion(-)` stat contradict the actual `149 insertions(+), 4 deletions(-)` staged diff.

8. **major — Tier-3 bugatti evidence; context retry manifest:** The passing retry ran as `clean_head` at `4e7d21c9a` with `include_index:false`, so it did not exercise the staged seam. The report also cites nonexistent run `20260716-091206-364-dc11`; the recorded passing run is `20260716-091206-346-dc11`.

9. **major — `Tier and Gate Check`; context ledger and evidence timestamps:** The only ledger entry is plan-review approval recorded at 09:31:42Z, after the implemented DB test had begun at 09:14:08Z, and the complete ledger has no recorded human `/discuss` approval. The report's claim that both approvals preceded implementation is contradicted by the record.

10. **major — `Deferred Cleanup` and boundary claims; context public documentation:** `repos/mod.rs` still labels a three-operation list as complete, the integration-test header still points to three snapshot writes, and the database and dispatch docs state that dispatch uses `record_failed` and no reset operation exists. Adding a fourth operation without resolving these public contract contradictions makes “None” an incorrect deferred-cleanup assessment.

11. **major — front matter `branch`, `merge_strategy`, and `plan_path`; approved-plan identifiers:** The report names misspelled branch `feat/gh3107-ch-005-dispatch-falure-reset`, base `4e7d12c9a`, and plan path ending `dispatch-failure-rest-plan.md`; the approved values are `feat/gh3107-ch-005-dispatch-failure-reset`, `4e7d21c9a`, and `dispatch-failure-reset-plan.md`. These fields do not identify the approved implementation target.

12. **minor — `record_dispatch_failed` implementation account; context error mapping:** The staged method maps query failures as `DbError::query("record_failed", error)`, misidentifying the failing operation. The report's “implemented per plan — no divergence” claim omits this diagnostic defect.

13. **minor — `Verification Completed`; context doc evidence:** The report cites doc run `0004-doc-5a12`, but the sole recorded doc run is `0004-doc-5a21`. The stated evidence identifier is not traceable.

14. **minor — `What Changed`; context line location:** The report anchors `record_dispatch_failed` at line 368, while the staged method begins at line 386. The manual review pointer is inaccurate.

15. **minor — `What Changed`; context format norms:** The paragraph calling the SQL “clean, elegant” and praising the planner re-argues design rationale and adds praise. Seam reports are required to state delta and evidence without praise language.
