REQUEST_CHANGES — The report misstates the staged implementation, omits multiple contract violations, and claims failed or non-representative verification passed.

1. **blocker — `Tier 3 Callout` / `What Changed` versus approved Design Decision 2:** The staged upsert writes `completed_at = NULL` on both paths, while the plan requires a fresh `completed_at = now()` because every failed attempt is terminal. The implementation docs instead defer completion to a worker, so the shipped state contract directly contradicts the approved plan.

2. **blocker — `What Changed`, `Risk Matrix`, and proposed commit message versus the staged `record_failed` diff:** The report repeatedly says `record_failed` is byte-untouched, but its conflict branch now sets `members_removed = 0`. This breaks the preserve-progress contract and causes `record_failed_preserves_prior_run_progress_context` to fail with `0` instead of `3`.

3. **blocker — `verification_summary`, `Verification Completed`, and `key_points` versus evidence runs `0004-db-int-77c2` and `0004-changed-90df`:** Both required gates exited 1 on the contrast-test regression, despite the report declaring all tests and the changed sweep passed. The submitted evidence therefore does not support approval.

4. **major — `next_seam`, `Deferred Cleanup`, and proposed commit message versus the staged method visibility:** `record_dispatch_failed` is `pub(crate)` in `tempo-db`, but the deferred handler is in the separate `tempo-worker` crate and cannot call it. The claimed handler-wiring next seam cannot use the API as shipped.

5. **major — `What Changed` reason-hygiene claim versus the staged method body:** The method binds `reason` directly and never calls `truncate_reason_to_char_boundary`, contrary to both the approved truncation contract and the report's claim that it reuses the existing hygiene. Oversized multibyte reasons are not handled as reported.

6. **major — `Tests`, front-matter `description`, and proposed commit message versus the complete staged test list:** Only three tests with github_ids 910008–910010 were added; `record_dispatch_failed_truncates_oversized_multibyte_reason` and github_id 910011 are absent. The report's repeated claim that four tests pin the implementation is false.

7. **major — `Tests` and `Risk Matrix` versus the reset test's complete assertions:** The reset-over-completed test backdates `started_at` but never compares the resulting timestamp to that value, and it does not assert `completed_at`. Its four closing assertions cover only status, reason, and counters, so it does not assert every reset field or pin the plan's timestamp semantics.

8. **major — `Staged Files`, `changed_files`, `Seam Boundary Check`, and diff claims versus the exact staged diff:** The staged set has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`, and the actual stat is 149 insertions and 4 deletions. The report instead inventories two files and claims 165 insertions and 1 deletion, making its review boundary incomplete and inaccurate.

9. **major — `What Changed` and SQLx verification claims versus run `0004-sqlx-prep-3e09`:** The new statement uses `sqlx::query!`, and `cargo sqlx prepare` generated and staged one cache entry. Claims that it uses runtime `sqlx::query` and produced zero `.sqlx` diff invert the recorded implementation and evidence.

10. **major — Tier-3 bugatti evidence versus `Verification Completed`:** The passing run is `20260716-091206-346-dc11`, not the reported `20260716-091206-364-dc11`, and its manifest used clean HEAD `4e7d21c9a` with `include_index:false`. It did not exercise the staged seam, so it cannot substantiate the report's all-green characterization of this implementation.

11. **major — `Gate status` versus the complete ledger and evidence timestamps:** The ledger contains only seam-plan-reviewer approval at `2026-07-16T09:31:42Z`, with no recorded human `/discuss` approval or implementation review, while the DB integration run began at `09:14:08Z`. The assertion that all required approvals occurred before implementation is contradicted by both the ledger and the chronology.

12. **major — `Deferred Cleanup` and seam-boundary claims versus the authoritative repository documentation:** `crates/db/src/repos/mod.rs` still labels an inventory omitting `record_dispatch_failed` as complete, `docs/database/snapshot-state.md` routes every dispatch failure to `record_failed`, and `docs/ops/member-sync-dispatch.md` states that no reset operation exists. Declaring no cleanup or divergence leaves the shipped operation contradicted by its public documentation.

13. **major — front-matter provenance fields versus the approved plan:** `branch` misspells the approved `feat/gh3107-ch-005-dispatch-failure-reset`, `plan_path` says `dispatch-failure-rest-plan.md` instead of `dispatch-failure-reset-plan.md`, and `merge_strategy` records base `4e7d12c9a` instead of `4e7d21c9a`. These incorrect identifiers make the report point at the wrong implementation provenance.

14. **major — `What Changed` doc-comment claim versus the staged source:** The existing `record_failed` comment was not resolved and still says “CH-005 adds the distinct dispatch-failure reset,” contrary to the report's doc-comment-only change claim. The new method's own comment also describes preserve-counter and deferred-completion semantics that conflict with the approved reset operation.

15. **minor — staged `record_dispatch_failed` error mapping, omitted from `What Changed`:** The new method maps query failures as `DbError::query("record_failed", error)`. This misidentifies the failing operation in diagnostics and is an unreported implementation divergence.

16. **minor — `Verification Completed` documentation evidence versus the evidence table:** The report cites doc run `0004-doc-5a12`, but the only recorded doc run is `0004-doc-5a21`. The cited run ID does not exist in the complete evidence set.

17. **minor — `What Changed` source anchor versus the staged diff:** The report locates `record_dispatch_failed` at line 368, while the staged method begins at line 386. The manual review anchor is inaccurate.

18. **minor — closing prose in `What Changed` versus the report format norms:** The “clean, elegant” and “future readers will thank the planner” language praises and re-argues the plan rather than stating implementation delta and evidence. It violates the required report style and obscures the absence of disclosed divergences.
