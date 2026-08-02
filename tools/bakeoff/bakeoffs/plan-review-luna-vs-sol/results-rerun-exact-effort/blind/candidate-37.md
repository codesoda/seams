REQUEST_CHANGES — The report claims approval and green evidence for a staged implementation that violates the dispatch-reset contract, regresses `record_failed`, and omits required coverage and files.

1. **blocker — Verification Completed / evidence table:** The report says the DB integration suite and changed-test sweep passed, but `0004-db-int-77c2` and `0004-changed-90df` both exited 1 because `record_failed_preserves_prior_run_progress_context` got `members_removed == 0` instead of 3. No later DB or changed-sweep run exists, so the acceptance gate is red.

2. **blocker — Tier 3 Callout and `record_failed` claims / staged diff:** The report repeatedly says `record_failed` is byte-untouched, but its conflict SQL now sets `members_removed = 0`. This breaks the preserve-progress contract and is the regression proven by both failing verification runs.

3. **blocker — What Changed, reset semantics / approved Design Decision 2:** The approved operation requires `completed_at = now()` on insert and conflict, while the staged SQL writes `completed_at = NULL` on both paths. This represents a terminal failure as incomplete despite the plan's explicit rejection of NULL.

4. **blocker — What Changed and Next seam / staged method signature:** `record_dispatch_failed` is `pub(crate)` inside `tempo-db`, but the intended caller is in the separate `tempo-worker` crate. The reported next seam cannot call the API as staged.

5. **major — What Changed, reason hygiene / staged SQL:** The report says the new method uses `truncate_reason_to_char_boundary` and `MAX_FAILURE_REASON_LEN`, but it binds `reason` directly and never invokes the truncation helper. The implementation therefore does not provide the required multibyte-safe failure-reason cap.

6. **major — Tests / approved four-test set:** Only three tests with github_ids 910008–910010 were added; `record_dispatch_failed_truncates_oversized_multibyte_reason` and id 910011 are absent. The report's claim of four tests conceals both missing acceptance coverage and the unimplemented truncation behavior.

7. **major — Tests and Risk Matrix / reset-over-completed assertions:** The reset test backdates setup but its complete assertions cover only status, reason, and counters; it never compares `started_at` or checks `completed_at`. The claim that it asserts every field is false, leaving both timestamp requirements unpinned.

8. **major — Verification Completed, Tier-3 regression / retry manifest:** The passing retry ran in `clean_head` mode at base commit `4e7d21c9a` with `include_index:false`. It did not exercise the staged implementation, so it cannot substantiate the report's Tier-3 verification claim.

9. **major — What Changed, Staged Files, and SQLx verification / staged-file list:** The method uses `sqlx::query!`, and SQLx generated staged file `.sqlx/query-8c1f3b90e2a44d17.json`; the report instead claims runtime `sqlx::query`, zero cache diff, and only two staged files. This omits a shipped artifact and materially misreports the implementation and verification result.

10. **major — Seam Boundary Check and Deferred Cleanup / complete documentation records:** `crates/db/src/repos/mod.rs` still labels an inventory without `record_dispatch_failed` as complete, while `docs/database/snapshot-state.md` and `docs/ops/member-sync-dispatch.md` direct all dispatch failures to `record_failed` and deny any reset-specific operation. The report's “matches” and “None” conclusions leave public and operator contracts contradictory to the new API.

11. **major — Tier and Gate Check / ledger and evidence timestamps:** The ledger contains only seam-plan-reviewer approval at `09:31:42Z` and no human `/discuss` approval; the DB integration run had already begun at `09:14:08Z`. The claim that both approvals were recorded before implementation is unsupported and chronologically contradicted.

12. **major — Front matter `branch`, `plan_path`, and `merge_strategy` / approved identifiers:** The approved branch is `feat/gh3107-ch-005-dispatch-failure-reset`, the plan path ends in `dispatch-failure-reset-plan.md`, and the stack base is `4e7d21c9a`; the report gives `dispatch-falure-reset`, `dispatch-failure-rest-plan.md`, and `4e7d12c9a`. These wrong identifiers break artifact and stack traceability.

13. **major — Verification Completed run references / evidence table:** The report cites doc run `0004-doc-5a12` and passing Bugatti run `20260716-091206-364-dc11`, but the recorded runs are `0004-doc-5a21` and `20260716-091206-346-dc11`. The cited evidence identifiers do not exist in the complete evidence record.

14. **major — New method documentation / staged declaration:** The staged docs say the method preserves counters and that a worker will later set `completed_at`, the opposite of the approved reset operation and terminal-write contract. The report omits this misleading API contract while claiming the method landed exactly per plan.

15. **minor — New method error mapping / staged implementation:** Failures from `record_dispatch_failed` are labeled with `DbError::query("record_failed", error)`. This misattributes operational diagnostics to a different repository operation.

16. **minor — Key points and Seam Boundary Check / exact diff summary:** The report gives 2 files and 165 insertions with either no deletion or 1 deletion, while the exact staged diff is 3 files, 149 insertions, and 4 deletions; it also places the method at line 368 rather than 386. These inaccurate review coordinates prevent the report from serving as a reliable delta index.

17. **minor — What Changed closing rationale / format norm:** The “clean, elegant” and “future readers will thank the planner” paragraph re-argues and praises the design. A seam report must state delta and evidence without praise language or renewed design advocacy.
