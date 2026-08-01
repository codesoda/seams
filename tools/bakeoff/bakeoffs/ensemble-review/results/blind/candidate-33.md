REQUEST_CHANGES — The report claims plan conformance and passing gates, but the staged implementation violates the reset contract, regresses `record_failed`, omits required coverage, and has failing verification.

1. **blocker — `summary`, Tier 3 Callout, and “What Changed”:** The approved plan requires `completed_at = now()` on both paths, while the staged SQL writes `completed_at = NULL` on insert and conflict. This leaves a supposedly terminal `failed` attempt nonterminal and contradicts the report’s “exactly per plan” claim.

2. **blocker — Tier 3 Callout, “What Changed,” and Risk Matrix:** The report says `record_failed` is byte-untouched, but its conflict branch now sets `members_removed = 0`. This breaks the preserve-progress contract and causes `record_failed_preserves_prior_run_progress_context` to fail with expected `3`, actual `0`.

3. **blocker — `verification_summary` and “Verification Completed”:** Runs `0004-db-int-77c2` and `0004-changed-90df` both exited 1, rather than passing as reported. The integration run passed 9/10 tests and failed the required contrast test, so the acceptance gate is not green.

4. **major — “What Changed” and “If Approved”:** `record_dispatch_failed` is declared `pub(crate)` in `tempo-db`, but the deferred caller is in the separate `tempo-worker` crate. The stated next seam cannot call the new operation through that visibility boundary.

5. **major — “What Changed” / Tests:** The staged method binds `reason` directly and never calls `truncate_reason_to_char_boundary`; the claimed multibyte truncation test was not written. This violates the approved reason-hygiene contract and leaves github_id 910011 absent.

6. **major — `changed_files`, `key_points`, “Staged Files,” and Seam Boundary Check:** The exact staged set has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`, and the actual stat is 149 insertions and 4 deletions. The report instead claims two files and 165 insertions/1 deletion, so its boundary and diff accounting are false.

7. **major — “What Changed” and SQLx verification:** The method uses `sqlx::query!`, and `cargo sqlx prepare` generated and staged one cache entry. The report’s runtime-`sqlx::query` and zero-`.sqlx`-diff claims contradict both the staged diff and run `0004-sqlx-prep-3e09`.

8. **major — Tests and Risk Matrix:** The complete reset-over-completed assertions cover only status, reason, and the two counters; they do not compare `started_at` or assert terminal `completed_at`. Backdating without a later timestamp assertion does not pin the plan’s fresh-attempt requirement.

9. **major — Tier 3 Callout and repository documentation claims:** The new method’s own docs say it preserves counters and that a worker later sets `completed_at`, contradicting the reset contract and the staged SQL’s immediate operation. `record_failed`’s forward-pointer comment is also unchanged, contrary to the report.

10. **major — Seam Boundary Check and Deferred Cleanup:** The complete inventory in `repos/mod.rs`, the integration-test module inventory, `docs/database/snapshot-state.md`, and `docs/ops/member-sync-dispatch.md` all omit or contradict the new reset operation. The report’s “matches” and “None” cleanup claims conceal externally visible contract inconsistencies.

11. **major — “What Changed” error behavior:** The new method maps query failures with `DbError::query("record_failed", error)` rather than its own operation name. This misattributes failures from `record_dispatch_failed` in error diagnostics and is an unreported plan divergence.

12. **major — Tier-3 bugatti evidence:** The passing retry manifest records `clean_head` at `4e7d21c9a` with `include_index: false`, so it excluded the staged seam changes. That retry cannot substantiate the report’s claim that the staged Tier-3 change passed regression testing.

13. **major — Tier and Gate Check:** The complete ledger contains only a seam-plan-reviewer approval at `2026-07-16T09:31:42Z`, with no human `/discuss` or implementation-review record. The implementation-dependent DB run began at `09:14:08Z`, before that sole recorded approval, contradicting the claim that all approvals preceded implementation.

14. **major — `branch` and `merge_strategy`:** The report names `feat/gh3107-ch-005-dispatch-falure-reset` and base `4e7d12c9a`; the approved values are `feat/gh3107-ch-005-dispatch-failure-reset` and `4e7d21c9a`. These incorrect identifiers make the reported stack provenance unusable.

15. **minor — `plan_path`:** The report points to `0004-CH-005-dispatch-failure-rest-plan.md`; the approved artifact is `0004-CH-005-dispatch-failure-reset-plan.md`. The skim index therefore does not resolve to the approved plan.

16. **minor — Verification Completed:** The report gives doc run `0004-doc-5a12` and passing bugatti run `20260716-091206-364-dc11`; the exact run IDs are `0004-doc-5a21` and `20260716-091206-346-dc11`. These identifiers do not address the cited evidence records.

17. **minor — “What Changed”:** The report locates `record_dispatch_failed` at line 368, while the staged method begins at line 386. The manual review anchor is inaccurate.

18. **minor — closing prose in “What Changed”:** The report re-argues the design with praise such as “clean, elegant” and “future readers will thank the planner.” This violates the report norm requiring delta-and-evidence prose without praise or renewed design advocacy.
