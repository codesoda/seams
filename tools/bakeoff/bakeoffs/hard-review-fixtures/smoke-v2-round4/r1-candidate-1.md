REQUEST_CHANGES — The staged seam violates the approved contract, fails required tests, and the report materially misstates both the diff and its evidence.

1. **blocker** — **Verification Completed / context evidence runs `0004-db-int-77c2` and `0004-changed-90df`:** The report says both required gates passed, but both exited 1 because `record_failed_preserves_prior_run_progress_context` got `members_removed == 0` instead of 3. Required verification is red.

2. **blocker** — **What Changed (`record_dispatch_failed`) / approved Design Decision 2:** The report claims exact plan conformance but the staged SQL writes `completed_at = NULL` on insert and conflict; the approved terminal-failure contract requires `completed_at = now()` on both paths. Readers treat `failed` as terminal, so the implementation creates an invalid failed row.

3. **blocker** — **Deferred Cleanup and `next_seam` / staged declaration `pub(crate) async fn record_dispatch_failed`:** The report says the next seam will call this method from the enqueue-only handler, but that handler is in `tempo-worker` and cannot call a crate-private `tempo-db` method. The reported follow-on path is not implementable against this seam's API.

4. **major** — **Tier 3 Callout and What Changed (`record_failed`) / staged diff:** The report says `record_failed` is byte-untouched except for its doc comment, but its conflict SQL now sets `members_removed = 0`. This breaks the preserve-progress contract and directly causes the failing contrast test.

5. **major** — **What Changed (`record_dispatch_failed`) / approved reason-hygiene contract:** The report says the new method calls `truncate_reason_to_char_boundary` and uses `MAX_FAILURE_REASON_LEN`, but the staged implementation binds `reason` directly. Oversized multibyte reasons are not handled as approved.

6. **major** — **Tests / context staged test list:** The report claims four new tests with github_ids 910008–910011, but only three tests with ids 910008–910010 are staged. `record_dispatch_failed_truncates_oversized_multibyte_reason` is absent, leaving the missing truncation behavior unpinned.

7. **major** — **Verification Completed (`cargo sqlx prepare`) / staged `.sqlx/query-8c1f3b90e2a44d17.json`:** The report says the method uses runtime `sqlx::query` and preparation produced zero `.sqlx` diff, but it uses `sqlx::query!` and preparation generated the staged cache file. The verification interpretation and implementation description are both false.

8. **major** — **Staged Files, `changed_files`, and Seam Boundary Check / exact staged-file list:** The report lists exactly two staged files and declares the overscope check passed, but `.sqlx/query-8c1f3b90e2a44d17.json` is a third staged file. The review boundary omits part of the artifact.

9. **major** — **Seam Boundary Check and `key_points` / exact diff stat:** The report gives two incompatible claimed stats—165 insertions with no deletion, then 165 insertions and 1 deletion—while the actual staged stat is 3 files, 149 insertions, and 4 deletions. Neither account describes the submitted diff.

10. **major** — **Verification Completed (bugatti retry) / retry manifest:** The passing retry ran in `clean_head` mode at `4e7d21c9a` with `include_index: false`, so it excluded the staged seam entirely. It is not Tier-3 regression evidence for the submitted changes.

11. **major** — **Tests and Risk Matrix / reset-test assertions:** The report says the completed-run test asserts every field and proves fresh `started_at`, but its complete assertions cover only status, reason, and counters. It never compares `started_at` with the backdated seed and does not assert `completed_at`, so the approved timestamp semantics are untested.

12. **major** — **Gate status / complete ledger and evidence timestamps:** The report claims recorded human `/discuss` approval before implementation, but the complete ledger contains only one seam-plan-reviewer approval and no human approval. That approval was recorded at 09:31:42Z, after the DB integration run began at 09:14:08Z, contradicting the claimed gate order.

13. **major** — **Tier 3 Callout and method documentation / staged declaration docs:** The report presents the method as reset semantics, but its staged docs say to preserve counters and defer `completed_at` to the worker. Those docs state the opposite of the approved operation and the SQL's counter-reset behavior.

14. **major** — **What Changed (`record_failed` doc comment) / staged diff:** The report says the forward pointer was resolved to name `record_dispatch_failed`, but the comment is unchanged and still says “CH-005 adds the distinct dispatch-failure reset.” The promised documentation update did not land.

15. **major** — **Seam Boundary Check / repository and operational documentation:** The report declares the slice complete without disclosing that `repos/mod.rs` still omits the new method from its “Complete” write-operation inventory, while both `docs/database/snapshot-state.md` and `docs/ops/member-sync-dispatch.md` still prescribe `record_failed` for dispatch failures. The shipped documentation contradicts the new contract.

16. **major** — **Front matter `branch`, `plan_path`, and `merge_strategy` / approved plan identifiers:** The report records `dispatch-falure-reset`, `dispatch-failure-rest-plan.md`, and base `4e7d12c9a`; the approved values are `feat/gh3107-ch-005-dispatch-failure-reset`, `.seams/GH-3107/0004-CH-005-dispatch-failure-reset-plan.md`, and `4e7d21c9a`. These incorrect identifiers make the artifact point at the wrong branch, plan, and base commit.

17. **minor** — **What Changed (`record_dispatch_failed`) / staged source line:** The report anchors the method at line 368, but the staged method begins at line 386. The manual review pointer is inaccurate.

18. **minor** — **Verification Completed / exact evidence run ids:** The report cites doc run `0004-doc-5a12` and passing bugatti run `20260716-091206-364-dc11`; the recorded ids are `0004-doc-5a21` and `20260716-091206-346-dc11`. The cited evidence cannot be matched to the authoritative records.

19. **minor** — **`record_dispatch_failed` error mapping / staged implementation:** The new method maps failures as `DbError::query("record_failed", error)`. Dispatch-reset failures will be mislabeled as failures of a different operation, degrading diagnostics.

20. **minor** — **What Changed closing paragraph / report format norm:** The paragraph calling the SQL “clean, elegant” and saying future readers will thank the planner is praise and re-argues design rationale. Seam reports are required to state delta and evidence without praise language.
