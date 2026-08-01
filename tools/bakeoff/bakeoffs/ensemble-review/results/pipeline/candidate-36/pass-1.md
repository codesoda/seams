REQUEST_CHANGES — The report conceals failed required gates and multiple implementation violations of the approved reset contract.

1. **blocker — `Verification Completed` and `verification_summary`:** The report says the DB integration and changed-sweep gates passed, but evidence runs `0004-db-int-77c2` and `0004-changed-90df` both exited 1 because `record_failed_preserves_prior_run_progress_context` got `members_removed == 0` instead of 3. Required acceptance verification is red.

2. **blocker — `Tier 3 Callout` / `What Changed` reset semantics:** The approved plan requires `completed_at = now()` on both paths and explicitly rejects NULL, while the staged SQL writes `completed_at = NULL` on both paths. The implementation violates the terminal-failure contract the report claims is implemented exactly.

3. **blocker — `summary`, `Tier 3 Callout`, and `record_failed` change description:** The report repeatedly says `record_failed` SQL is byte-untouched, but its conflict branch now sets `members_removed = 0`; that prohibited change causes the contrast test failure. The report misstates both scope and behavior of an existing operation.

4. **major — `What Changed` reason-hygiene claim:** The report says the new method calls `truncate_reason_to_char_boundary` and enforces `MAX_FAILURE_REASON_LEN`, but the staged method binds `reason` directly and never calls the helper. Oversized failure reasons are not handled per plan.

5. **major — `next_seam` and `Deferred Cleanup`:** The new method is `pub(crate)` in `tempo-db`, while the named future caller is in the separate `tempo-worker` crate. The promised next-seam wiring cannot call the API as staged.

6. **major — `Tests` and front-matter test-count claims:** The report claims four tests with github_ids 910008–910011, but only three tests with IDs 910008–910010 exist and `record_dispatch_failed_truncates_oversized_multibyte_reason` is absent. The missing test leaves the already-broken truncation contract unpinned.

7. **major — `Tests` and `Risk Matrix` timestamp coverage:** The report says the reset-over-completed test asserts every field and that deterministic backdating addresses timestamp risk, but its closing assertions do not compare `started_at` and do not assert `completed_at`. The test cannot detect either stale `started_at` or the staged NULL terminal timestamp.

8. **major — `Staged Files`, `changed_files`, and SQLx claims:** The exact staged set has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`; the method uses `sqlx::query!`, and SQLx prepare generated that staged entry. Claims of two staged files, runtime `sqlx::query`, and zero `.sqlx` diff are all false.

9. **major — `Seam Boundary Check` and front-matter diff summaries:** The exact diff is 3 files, 149 insertions, and 4 deletions, not 2 files and 165 insertions with either zero deletions or 1 deletion as the report inconsistently states. The overscope check therefore relies on a false staged-file inventory.

10. **major — Tier-3 bugatti verification:** The passing retry manifest used clean HEAD `4e7d21c9a` with `include_index: false`, so it did not test the staged seam changes. The report nevertheless presents that run as the seam's passing pre-staging regression gate.

11. **major — `Gate status`:** The complete ledger has only a plan-reviewer approval at `2026-07-16T09:31:42Z`, after the DB integration run began at `09:14:08Z`, and has no human `/discuss` approval. The claim that both approvals were recorded before implementation is contradicted by the ledger and evidence chronology.

12. **major — repository and operation documentation, plus `Deferred Cleanup`:** The method docs say dispatch failure preserves counters and leaves completion to the worker, `snapshot-state.md` directs all failures to `record_failed`, and `member-sync-dispatch.md` says no reset operation exists; `repos/mod.rs` and the test header also retain three-operation inventories. The report claims no cleanup and does not disclose these contradictory, incomplete contracts.

13. **major — `What Changed` error handling:** The new method maps errors with `DbError::query("record_failed", error)` rather than its own operation name. Dispatch-reset failures will be misattributed in diagnostics, and the report's “no divergence” claim omits this defect.

14. **major — front matter `branch`, `merge_strategy`, and `plan_path`:** The approved branch is `feat/gh3107-ch-005-dispatch-failure-reset`, the base is `4e7d21c9a`, and the plan path ends in `dispatch-failure-reset-plan.md`; the report gives a misspelled branch, base `4e7d12c9a`, and `dispatch-failure-rest-plan.md`. These identifiers do not point to the approved implementation context.

15. **minor — verification evidence identifiers:** The report cites doc run `0004-doc-5a12` instead of `0004-doc-5a21` and passing bugatti run `20260716-091206-364-dc11` instead of `20260716-091206-346-dc11`. The stated evidence cannot be traced by its supplied IDs.

16. **minor — `What Changed` source anchor:** The report places `record_dispatch_failed` at line 368, while the staged method begins at line 386. The manual review anchor is inaccurate.

17. **minor — prose after `What Changed`:** The “clean, elegant” and “future readers will thank the planner” paragraph re-argues and praises the design. Report format norms require a delta-and-evidence account with no praise language.
