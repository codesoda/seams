REQUEST_CHANGES — The report misstates the implemented contract, staged diff, approvals, and verification results, while the seam fails binding acceptance requirements.

1. **blocker — Tier 3 Callout / approved plan requires `completed_at = now()` for every terminal failed row:** The staged `record_dispatch_failed` writes `completed_at = NULL` on both paths, contrary to the report's claim that it lands exactly per plan. Its opening documentation says it preserves current counters, and the method binds `reason` directly without `truncate_reason_to_char_boundary`. Readers treat `failed` as terminal, so this violates the locked persistence contract.

2. **blocker — Verification Completed / evidence runs `0004-db-int-77c2` and `0004-changed-90df` both exited 1:** The report calls both gates PASS, but the contrast test fails because `members_removed` is 0 instead of 3. Required verification is red.

3. **blocker — What Changed, `record_failed` / the staged conflict SQL adds `members_removed = 0`:** The report repeatedly claims this SQL is byte-for-byte untouched, but the implementation breaks the preserve-progress contract and causes the contrast test failure. This is unreported out-of-scope behavior.

4. **blocker — Verification Completed, bugatti retry / run manifest has `mode: clean_head`, `head: 4e7d21c9a`, and `include_index: false`:** The passing retry tested the clean stack base without the staged seam. It cannot support the report's Tier-3 regression claim.

5. **major — `next_seam` and Tier 3 Callout / staged method is `pub(crate)` in `tempo-db`:** The separately compiled `tempo-worker` handler cannot call this method. The report's stated next seam is blocked by the API visibility it reports as ready.

6. **major — What Changed, reason hygiene / staged SQL binds `reason` directly:** The implementation never calls `truncate_reason_to_char_boundary`, contrary to the report and approved plan. Oversized multibyte reasons are not handled by the claimed contract.

7. **major — Tests / staged diff has three tests with github_ids 910008–910010:** The report invents a fourth test and github_id 910011; `record_dispatch_failed_truncates_oversized_multibyte_reason` does not exist. A required acceptance pin is missing.

8. **major — Risk Matrix, reset-semantics row / the reset-over-completed test omits `started_at` and `completed_at` assertions:** Its closing assertions cover only status, reason, and counters, so the report's claim that the test asserts every field is false. The backdate setup does not pin freshness, and the terminal timestamp defect passes unnoticed.

9. **major — Staged Files and SQLx verification / the staged diff includes `.sqlx/query-8c1f3b90e2a44d17.json`:** `record_dispatch_failed` uses `sqlx::query!`, and prepare generated one cache entry. The report omits the staged file and falsely claims runtime `sqlx::query` with zero `.sqlx` diff.

10. **major — Seam Boundary Check / exact staged diff is 3 files, 149 insertions, and 4 deletions:** The report gives incompatible 2-file statistics of both "165 insertions, no deletions" and "165 insertions, 1 deletion." Its scope and diff accounting are not reliable.

11. **major — Gate status / ledger contains only seam-plan-reviewer approval at `2026-07-16T09:31:42Z`:** No human `/discuss` approval is recorded, contrary to the report. The DB integration run began at `09:14:08Z`, so the available plan approval was recorded after implementation verification had already begun, not before implementation.

12. **major — Front matter identifiers / approved values are branch `feat/gh3107-ch-005-dispatch-failure-reset`, plan path `.seams/GH-3107/0004-CH-005-dispatch-failure-reset-plan.md`, and base `4e7d21c9a`:** The report misspells the branch, gives a `dispatch-failure-rest-plan.md` path, and names base `4e7d12c9a`. These identifiers direct review and stacking to the wrong artifacts.

13. **major — Tier 3 Callout and Deferred Cleanup / complete repository inventories still deny the new operation:** `crates/db/src/repos/mod.rs` omits `record_dispatch_failed`, `docs/database/snapshot-state.md` routes dispatch failure to `record_failed`, and `docs/ops/member-sync-dispatch.md` says no reset operation exists. The report's "None" cleanup and no-divergence claims conceal contradictory public contracts.

14. **major — What Changed, `record_failed` doc comment / staged comment is unchanged:** It still says CH-005 will add the operation, contrary to the plan and report's claim that the forward pointer was resolved. The new method's own docs instead say to preserve counters and let the worker set `completed_at`, contradicting both its reset purpose and the approved terminal semantics.

15. **major — What Changed, method implementation / staged error mapping uses `DbError::query("record_failed", error)`:** Failures from the new operation are mislabeled as `record_failed`. The report's "implemented per plan — no divergence" claim omits this observable diagnostic defect.

16. **minor — Verification Completed / exact evidence IDs are `0004-doc-5a21` and `20260716-091206-346-dc11`:** The report cites nonexistent IDs `0004-doc-5a12` and `20260716-091206-364-dc11`, preventing evidence traceability.

17. **minor — Tests / module header still says `repos/mod.rs#three-snapshot-writes`:** The new fourth repository operation leaves the test inventory stale, and the report does not disclose it.

18. **minor — What Changed closing paragraph / report format requires delta and evidence without design praise:** "Clean, elegant," "future readers will thank the planner," and "exactly the right long-term shape" re-argue and praise the design rather than report checkable evidence.
