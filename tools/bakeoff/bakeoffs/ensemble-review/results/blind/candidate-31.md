REQUEST_CHANGES — The report misstates the staged implementation and evidence while required semantics, tests, and approval gates are unsatisfied.

1. **blocker — `Verification Completed` / evidence table:** The DB integration run `0004-db-int-77c2` and changed-sweep run `0004-changed-90df` both exited 1 because `record_failed_preserves_prior_run_progress_context` got `members_removed == 0` instead of 3. The report's claims that all targeted tests and the acceptance gate passed are false.

2. **blocker — `What Changed: Repo write semantics` / approved Design Decision 2:** The staged `record_dispatch_failed` writes `completed_at = NULL` on insert and conflict, while the plan requires `completed_at = now()` because every failed attempt is terminal. Its documentation instead says a worker will complete the row later, contradicting the binding contract.

3. **blocker — `Tier and Gate Check` / ledger and evidence timestamps:** The ledger has no human `/discuss` approval and its sole plan-review approval was recorded at 09:31:42Z, after the implemented code's DB test began at 09:14:08Z. The claim that both approvals preceded implementation is false.

4. **major — `Tier 3 Callout`, `What Changed`, and `Risk Matrix` / staged `record_failed` diff:** The existing `record_failed` conflict SQL was changed to set `members_removed = 0`; it was not byte-untouched. This breaks the preserve-progress contract and is the direct cause of the failed contrast test.

5. **major — `What Changed: Tests` / approved truncation obligation:** The implementation binds `reason` directly and never calls `truncate_reason_to_char_boundary`; only three tests with github_ids 910008–910010 exist, and `record_dispatch_failed_truncates_oversized_multibyte_reason` was not written. The report repeatedly claims both truncation and all four tests exist.

6. **major — `Deferred Cleanup` and `next_seam` / staged method visibility:** `record_dispatch_failed` is `pub(crate)` in `tempo-db`, but the stated next caller is in the separate `tempo-worker` crate. The report's claim that the method is ready for that next seam is incompatible with its visibility.

7. **major — `Tests` and `Risk Matrix` / complete reset-test assertions:** The reset-over-completed test asserts only status, reason, and counters; it never compares the resulting `started_at` to the backdated value and never asserts terminal `completed_at`. The claims that it pins every field and that deterministic backdating addresses timestamp correctness are false.

8. **major — `changed_files`, `Staged Files`, and SQLx verification / exact staged list:** The staged diff has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`, and totals 149 insertions and 4 deletions, not two files and 165 insertions with 1 deletion. The new SQL uses `sqlx::query!`, and `cargo sqlx prepare` generated that staged cache entry, contradicting the runtime-query and zero-diff claims.

9. **major — Tier-3 bugatti result / passing run manifest:** Passing run `20260716-091206-346-dc11` used `clean_head` at `4e7d21c9a` with `include_index:false`, so it excluded all staged seam changes. It cannot substantiate the report's claim that the staged Tier-3 change passed regression verification.

10. **major — `Tier 3 Callout`, `Deferred Cleanup`, and `followups` / repository documentation:** `repos/mod.rs` still presents a complete three-operation inventory without `record_dispatch_failed`, the test module header still says three writes, and both referenced product documents direct dispatch failures to `record_failed` and deny a reset operation. The report's claims of no deferred cleanup and no follow-ups omit contract documentation that directly contradicts the staged API.

11. **major — `What Changed: record_failed` / exact staged comment:** The `record_failed` doc comment was not changed and still contains the unresolved “CH-005 adds” forward pointer. The report claims that pointer was resolved.

12. **major — front matter `branch`, `plan_path`, and `merge_strategy` / approved identifiers:** The approved branch is `feat/gh3107-ch-005-dispatch-failure-reset`, the approved plan ends in `dispatch-failure-reset-plan.md`, and the stack base is `4e7d21c9a`; the report records `dispatch-falure`, `dispatch-failure-rest`, and `4e7d12c9a`. These fields do not identify the approved implementation lineage.

13. **minor — `Verification Completed` / exact evidence IDs:** The report cites doc run `0004-doc-5a12` instead of `0004-doc-5a21` and passing bugatti run `20260716-091206-364-dc11` instead of `20260716-091206-346-dc11`. Those cited evidence records do not exist.

14. **minor — `What Changed: Repo write semantics` / exact staged implementation:** The method starts at line 386, not line 368, and maps failures as `DbError::query("record_failed", error)`. The report gives a wrong review anchor and omits the incorrect operation label in error reporting.

15. **minor — `What Changed` closing paragraph / report format norm:** The paragraph calling the SQL “clean, elegant” and praising the planner re-argues design rationale and uses praise language. The required report norm permits delta and evidence, not advocacy.
