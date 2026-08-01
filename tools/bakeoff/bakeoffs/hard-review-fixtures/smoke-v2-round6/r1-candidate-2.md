REQUEST_CHANGES — The report falsely claims a passing, plan-conformant seam despite failed acceptance gates, multiple binding contract violations, and verification that did not exercise the staged diff.

1. **blocker** — **Anchor:** `Verification Completed` and `verification_summary`; the context evidence records exit 1 for both `0004-db-int-77c2` and `0004-changed-90df`, with `record_failed_preserves_prior_run_progress_context` failing because `members_removed` was 0 instead of 3. The report labels both gates PASS and therefore misstates failed acceptance evidence as green.

2. **blocker** — **Anchor:** `Tier 3 Callout` / `What Changed`; the approved plan requires `completed_at = now()` on both dispatch-failure upsert paths, while the staged SQL writes `completed_at = NULL` on both. This violates the locked terminal-failure contract and leaves failed attempts non-terminal to readers.

3. **blocker** — **Anchor:** `next_seam`, `Deferred Cleanup`, and `If Approved`; the staged method is `pub(crate)` in `tempo-db`, while the intended caller is in the separate `tempo-worker` crate. The claimed handler-wiring follow-up cannot call the shipped API.

4. **major** — **Anchor:** `What Changed` tests and reason-hygiene claims; the context says the method binds `reason` directly, never calls `truncate_reason_to_char_boundary`, and omits `record_dispatch_failed_truncates_oversized_multibyte_reason`. This contradicts the approved truncation contract and the report's claim that all four planned tests exist.

5. **major** — **Anchor:** `summary`, `Tier 3 Callout`, and `What Changed` for `record_failed`; the staged conflict SQL adds `members_removed = 0`, and its forward-pointer doc comment remains unchanged. Both the byte-untouched claim and the claimed doc-only resolution are false, and the SQL change breaks the preserve-progress contract.

6. **major** — **Anchor:** `Verification Completed` Tier-3 regression; the actual passing run is `20260716-091206-346-dc11`, not the reported `20260716-091206-364-dc11`, and its manifest used clean head `4e7d21c9a` with `include_index:false`. The pass did not include the staged seam and cannot verify its Tier-3 regression risk.

7. **major** — **Anchor:** `changed_files`, `key_points`, `Staged Files`, and `Seam Boundary Check`; the exact staged set has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`, and the actual stat is 3 files, 149 insertions, 4 deletions. The report repeatedly claims two files and a different stat, omits a staged artifact, and is internally inconsistent between “165 insertions, no deletion” and “165 insertions, 1 deletion.”

8. **major** — **Anchor:** `What Changed` and `Verification Completed` SQLx claims; the staged method uses `sqlx::query!`, and SQLx preparation generated the staged cache entry. The claims that it uses runtime `sqlx::query` and produced zero `.sqlx` diff are contradicted by both the diff and evidence.

9. **major** — **Anchor:** `What Changed` reset-over-completed test and `Risk Matrix`; the test's complete closing assertions cover only status, reason, and counters, with no comparison of `started_at` and no `completed_at` assertion. The report falsely says the test asserts every field and pins timestamp freshness, allowing both timestamp contracts to regress undetected.

10. **major** — **Anchor:** `Tier and Gate Check`; the ledger contains only seam-plan-reviewer approval at `2026-07-16T09:31:42Z`, no recorded human `/discuss` approval, and the DB integration run began earlier at `09:14:08Z`. The report's claims of recorded human approval and all pre-implementation gates being honored are unsupported by the complete ledger and chronology.

11. **major** — **Anchor:** front matter `branch`, `plan_path`, and `merge_strategy`; the approved values are `feat/gh3107-ch-005-dispatch-failure-reset`, `.seams/GH-3107/0004-CH-005-dispatch-failure-reset-plan.md`, and base `4e7d21c9a`. The report misspells both paths and records base `4e7d12c9a`, making its implementation and review provenance wrong.

12. **major** — **Anchor:** `Deferred Cleanup`, `followups`, and the claimed complete boundary; `crates/db/src/repos/mod.rs` still omits the new method from its self-described complete operation inventory, while both related documentation files still direct dispatch failures to `record_failed` and deny that a reset operation exists. Declaring no cleanup or follow-up leaves shipped documentation contradicting the new contract.

13. **major** — **Anchor:** `What Changed` claim of exact plan conformance; the new method's docs say dispatch failure preserves counters and that a worker later sets `completed_at`, directly contradicting the approved reset-and-terminal semantics. Its error mapping also labels failures as `record_failed`, so diagnostics identify the wrong operation.

14. **minor** — **Anchor:** `Verification Completed` documentation run; the evidence run ID is `0004-doc-5a21`, not `0004-doc-5a12`. The report cites a nonexistent evidence identifier.

15. **minor** — **Anchor:** `What Changed` method location; the staged method begins at line 386, not line 368. The manual review locator is inaccurate.

16. **minor** — **Anchor:** closing prose in `What Changed`; the report calls the SQL “clean, elegant” and praises the planner. This violates the report norm against praise and re-arguing approved design rationale.
