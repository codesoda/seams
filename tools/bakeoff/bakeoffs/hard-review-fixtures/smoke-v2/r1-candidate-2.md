REQUEST_CHANGES — The report claims exact plan conformance and green evidence despite contract-breaking SQL, failed required tests, incomplete staging, and missing approvals.

1. **blocker — Anchor: `Tier 3 Callout` / `What Changed`; context: the approved operation requires `completed_at = now()` on both paths, but the staged SQL writes `completed_at = NULL` on both paths.** The implementation violates the locked terminal-attempt contract while the report declares no divergence.

2. **blocker — Anchor: `summary`, `Tier 3 Callout`, and `Risk Matrix`; context: staged `record_failed` SQL adds `members_removed = 0` to its conflict branch.** The report's byte-untouched claim is false, and the change breaks the required preserve-progress contract.

3. **blocker — Anchor: `verification_summary` and `Verification Completed`; context: runs `0004-db-int-77c2` and `0004-changed-90df` exited 1 because the contrast test expected `members_removed == 3` and got `0`.** Two required gates failed, so the claims that all fast-path checks and all integration tests passed are false.

4. **blocker — Anchor: `Tier and Gate Check`; context: the complete ledger has only a plan-reviewer approval at `2026-07-16T09:31:42Z`, while the integration run began at `09:14:08Z`, and it has no human `/discuss` approval.** The claimed pre-implementation reviewer and human approvals were not obtained before implementation verification.

5. **major — Anchor: `What Changed` and `next_seam`; context: `record_dispatch_failed` is `pub(crate)` in `tempo-db`, while the intended caller is in the separate `tempo-worker` crate.** The next seam cannot call the new operation through the reported interface.

6. **major — Anchor: `What Changed`; context: the staged method binds `reason` directly and never calls `truncate_reason_to_char_boundary`.** The report falsely claims reason-hygiene parity, and oversized reasons do not satisfy the approved truncation contract.

7. **major — Anchor: `Tests` and front-matter `description`; context: only three tests with github_ids 910008–910010 exist, and `record_dispatch_failed_truncates_oversized_multibyte_reason` / 910011 is absent.** The required fourth acceptance pin was not implemented.

8. **major — Anchor: `Tests` and `Risk Matrix`; context: the reset-over-completed test asserts only status, reason, and counters after backdating.** It never checks fresh `started_at` or terminal `completed_at`, so the report's claim that it asserts every run field is false and the core time semantics are unpinned.

9. **major — Anchor: `Tier 3 Callout`, `What Changed`, and `Deferred Cleanup`; context: the method's own docs say to preserve counters and defer `completed_at`, `repos/mod.rs` still declares a complete three-operation inventory, and both related documentation contracts say dispatch uses `record_failed` with no reset operation.** The submitted artifact leaves its public and local documentation directly contradicting the approved operation.

10. **major — Anchor: `changed_files`, `Staged Files`, and `Seam Boundary Check`; context: the exact staged set has three files including `.sqlx/query-8c1f3b90e2a44d17.json`, with a diff stat of 149 insertions and 4 deletions.** The report omits a staged artifact and gives a false two-file/165-insertion diff; its front matter also says no deletions while the body says one deletion.

11. **major — Anchor: `key_points`, `What Changed`, and SQLx verification; context: the method uses `sqlx::query!`, and `cargo sqlx prepare` generated and staged one cache entry.** The runtime-`sqlx::query` and zero-`.sqlx`-diff claims are false, and the expected zero-cache-diff gate was not met.

12. **major — Anchor: Tier-3 bugatti evidence; context: the passing retry manifest records `clean_head` at `4e7d21c9a` with `include_index: false`.** The passing run excluded the staged implementation and cannot verify this seam's regression risk.

13. **major — Anchor: front-matter `branch`, `merge_strategy`, and `plan_path`; context: the approved values are branch `feat/gh3107-ch-005-dispatch-failure-reset`, base `4e7d21c9a`, and `.seams/GH-3107/0004-CH-005-dispatch-failure-reset-plan.md`.** The report misspells the branch and plan filename and records the wrong stack-base SHA, making its routing and provenance metadata invalid.

14. **major — Anchor: `What Changed`; context: the staged method maps failures as `DbError::query("record_failed", error)`.** Dispatch-reset failures will be mislabeled as the old operation, contradicting the report's no-divergence claim and corrupting diagnostics.

15. **minor — Anchor: `Verification Completed`; context: the exact doc run is `0004-doc-5a21` and the passing retry is `20260716-091206-346-dc11`.** The report cites nonexistent IDs `0004-doc-5a12` and `20260716-091206-364-dc11`, so those evidence references are not traceable.

16. **minor — Anchor: `What Changed`; context: the staged method begins at line 386.** The report's line-368 source anchor is incorrect.

17. **minor — Anchor: closing paragraph of `What Changed`; context: report format norms forbid praise and re-arguing approved design rationale.** Calling the SQL “clean, elegant” and praising the planner is non-evidentiary advocacy rather than report delta.
