REQUEST_CHANGES — The report claims plan conformance and green gates, but the staged implementation violates core persistence contracts, fails required tests, and is misdescribed throughout.

1. **blocker — `Tier 3 Callout` / approved-plan terminal-state contract:** The report omits that `record_dispatch_failed` writes `completed_at = NULL` on both paths, while the plan requires `completed_at = now()` and explicitly rejects NULL for terminal `failed` rows. The method’s own documentation also says a worker will set completion later, contradicting the locked contract.

2. **blocker — `What Changed: record_failed` / staged diff and integration evidence:** The report says `record_failed` is byte-untouched except for documentation, but its conflict SQL now zeroes `members_removed` and its existing forward-pointer documentation is unchanged. This breaks preserve-progress behavior and causes `record_failed_preserves_prior_run_progress_context` to fail with expected `3`, actual `0`.

3. **blocker — `Verification Completed` / evidence table:** The DB integration run `0004-db-int-77c2` and changed-sweep run `0004-changed-90df` both exited 1, contrary to the report’s “all tests passed” and “PASS” claims. Required acceptance evidence is red.

4. **major — `Verification Completed: Tier-3 regression` / retry manifest:** The only passing Bugatti retry used `clean_head` at `4e7d21c9a` with `include_index:false`, so it did not contain the staged seam changes. It cannot substantiate the report’s claim that Tier-3 verification covered this implementation.

5. **major — `What Changed: reason hygiene and tests` / staged implementation:** The report claims reuse of `truncate_reason_to_char_boundary` and a multibyte truncation test, but the method binds `reason` directly and that test is absent. Only three tests with IDs 910008–910010 exist, not four with IDs 910008–910011.

6. **major — `Risk Matrix: reset semantics` / complete reset-test assertions:** The report says the reset test asserts every field and pins timestamp freshness, but its closing assertions cover only status, reason, and counters. It never compares `started_at` to the backdated value or checks `completed_at`, leaving both locked timestamp semantics untested.

7. **major — `next_seam` and `If Approved` / method visibility:** The report presents handler wiring in `tempo-worker` as the next seam, but the new method is `pub(crate)` inside `tempo-db`. A separate crate cannot call the reported API.

8. **major — `Staged Files`, `Seam Boundary Check`, and front-matter `changed_files` / exact staged-file list:** The report claims exactly two staged files and `165 insertions(+), 1 deletion(-)`, but the staged diff has three files and `149 insertions(+), 4 deletions(-)`. It omits `.sqlx/query-8c1f3b90e2a44d17.json`.

9. **major — `What Changed` and SQLx verification / staged SQLx entry:** The report says the method uses runtime `sqlx::query` and produced zero `.sqlx` diff; the implementation uses `sqlx::query!`, and SQLx generated the staged cache file. Both the implementation description and verification conclusion are false.

10. **major — `Gate status` / ledger and evidence timestamps:** The report claims recorded human `/discuss` approval and plan approval before implementation, but the complete ledger has only a seam-plan-reviewer approval at `2026-07-16T09:31:42Z` and no human record. The integration run began at `09:14:08Z`, before that recorded approval.

11. **major — `Diff matched the plan exactly`, `Deferred Cleanup`, and `Risk Matrix` / repository documentation:** The staged method’s docs say it preserves counters, while its SQL zeroes them; `repos/mod.rs` still declares a complete three-operation inventory; and both related documentation files direct dispatch failures to `record_failed`. The report’s no-divergence and no-cleanup claims conceal contradictory public contracts.

12. **major — front matter `branch`, `plan_path`, and `merge_strategy` / approved identifiers:** The report names `feat/gh3107-ch-005-dispatch-falure-reset`, `.seams/GH-3107/0004-CH-005-dispatch-failure-rest-plan.md`, and base `4e7d12c9a`; the approved values are `feat/gh3107-ch-005-dispatch-failure-reset`, `.seams/GH-3107/0004-CH-005-dispatch-failure-reset-plan.md`, and `4e7d21c9a`. These fields do not identify the approved branch, artifact, or stack base.

13. **major — `What Changed: record_dispatch_failed` / error mapping:** The new method maps query failures as `DbError::query("record_failed", error)`, not `record_dispatch_failed`. The report’s “implemented per plan — no divergence” claim misses an incorrect operation identifier in failure diagnostics.

14. **minor — `Verification Completed` / exact evidence IDs:** The report cites doc run `0004-doc-5a12` and retry `20260716-091206-364-dc11`; the only corresponding records are `0004-doc-5a21` and `20260716-091206-346-dc11`. The cited runs do not exist in the complete evidence record.

15. **minor — `What Changed` / staged line location:** The report locates `record_dispatch_failed` at line 368, while the staged method begins at line 386. The manual review anchor is inaccurate.

16. **minor — `What Changed` closing paragraph / report format norms:** The paragraph calls the SQL “clean, elegant” and praises the planner instead of reporting delta and evidence. The context’s report norms prohibit praise and re-arguing plan rationale.
