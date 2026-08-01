REQUEST_CHANGES — The report misstates the implemented contract, required test outcomes, staged diff, and approval evidence.

1. **blocker — Tier 3 Callout / What Changed:** The approved operation requires `completed_at = now()` on both paths, but the staged SQL writes `completed_at = NULL`; the report omits this divergence and calls the implementation exact. This violates the terminal-failure contract readers rely on.

2. **blocker — summary / Tier 3 Callout / Verification Completed:** `record_failed` is not byte-untouched: its conflict branch now sets `members_removed = 0`, causing the contrast test to fail with expected `3`, actual `0`. The report therefore conceals a preserve-progress regression while claiming both affected gates passed.

3. **blocker — Verification Completed:** The DB integration run `0004-db-int-77c2` and changed-sweep run `0004-changed-90df` both exited 1, not PASS as reported. Required verification is red and no other runs exist.

4. **major — Verification Completed:** The passing bugatti retry used `clean_head` at `4e7d21c9a` with `include_index:false`, so it did not include the staged seam. It cannot substantiate the report's claim that the Tier-3 regression verified this change.

5. **major — next_seam / Deferred Cleanup:** `record_dispatch_failed` is `pub(crate)` in `tempo-db`, while the proposed caller is in the separate `tempo-worker` crate. The stated next seam cannot call the new method, so the claimed forward-built surface is unusable.

6. **major — What Changed / Tests:** The implementation binds `reason` directly and never calls `truncate_reason_to_char_boundary`; the required multibyte truncation test was not written. The report falsely claims truncation parity and four tests when only three tests with IDs 910008–910010 exist.

7. **major — Tests / Risk Matrix:** `record_dispatch_failed_over_completed_run_resets_all_run_fields` asserts only status, reason, and counters; it never compares `started_at` with the backdated value or checks `completed_at`. The report's claim that the test asserts every field leaves the fresh-timestamp and terminal-completion requirements unpinned.

8. **major — changed_files / Staged Files / Seam Boundary Check:** The exact staged set has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`, and the actual stat is 149 insertions and 4 deletions. The report's two-file, 165-insertion inventory is neither complete nor an exact boundary check.

9. **major — What Changed / Verification Completed:** The new SQL uses `sqlx::query!`, and `cargo sqlx prepare` generated the staged cache entry; it is not runtime `sqlx::query` with zero `.sqlx` diff. This invalidates both the implementation description and the reported SQLx evidence.

10. **major — Tier and Gate Check:** The ledger contains only a seam-plan-reviewer approval at `2026-07-16T09:31:42Z` and no human `/discuss` approval; the DB run had already begun at `09:14:08Z`. The claim that reviewer and human approvals were recorded before implementation is unsupported and contradicted by the available chronology.

11. **major — Tier 3 Callout / What Changed / Deferred Cleanup:** The `record_failed` forward-pointer comment is unchanged, the new method's docs incorrectly promise preserved counters and deferred completion, and the public inventories still say dispatch uses `record_failed` and no reset operation exists. The report's claims of a resolved pointer, no divergence, and no deferred cleanup hide contradictory shipped documentation.

12. **major — front matter `branch`, `merge_strategy`, and `plan_path`:** The branch misspells `failure`, the stack SHA is `4e7d12c9a` instead of approved `4e7d21c9a`, and the plan path ends in `dispatch-failure-rest-plan.md` instead of `dispatch-failure-reset-plan.md`. These identifiers do not point reviewers at the approved implementation context.

13. **minor — What Changed:** The new method begins at line 386, not line 368, and its error mapping labels failures as `record_failed`. The report supplies a wrong review anchor and misses misleading operational attribution.

14. **minor — Verification Completed:** The recorded doc run is `0004-doc-5a21`, not `0004-doc-5a12`, and the passing bugatti run is `20260716-091206-346-dc11`, not `20260716-091206-364-dc11`. These incorrect run IDs break evidence traceability.

15. **minor — What Changed:** The paragraph calling the SQL “clean, elegant” and praising the planner re-argues design rationale. Seam-report format requires delta and evidence without praise language.
