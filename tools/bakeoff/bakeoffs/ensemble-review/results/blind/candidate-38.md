REQUEST_CHANGES — The report misstates the staged diff, implementation contract, test inventory, verification outcomes, approval evidence, and undisclosed documentation contradictions that render this seam unapproved and unable to compile.

1. **blocker — `Tier 3 Callout` / `What Changed: record_dispatch_failed`:** The staged method uses `sqlx::query!`, writes `completed_at = NULL` on both paths, binds `reason` directly, and preserves current counters, while the approved contract requires `completed_at = now()`, zeroed counters, and truncated reasons. This is a central terminal-failure contract violation that the report incorrectly calls an exact implementation. The method's own documentation also says a worker will set completion later, contradicting the locked contract.

2. **blocker — `What Changed: record_failed`:** The staged SQL now sets `members_removed = 0`, while its doc comment remains unchanged. This breaks the preserve-progress behavior and causes `record_failed_preserves_prior_run_progress_context` to fail with expected `3`, actual `0`, contradicting the report's byte-untouched description and "all green" conclusion.

3. **blocker — `Verification Completed` / evidence tables:** The DB integration run and `cargo-agent.sh test --changed` both exited 1. The integration run failed because `record_failed_preserves_prior_run_progress_context` did not pass; the changed-sweep run also exited 1. The report's "all tests passed" and "PASS" claims are directly contradicted by the authoritative evidence.

4. **major — `Verification Completed: Tier-3 regression` / retry manifest:** The actual passing Bugatti retry is `20260716-091206-346-dc11`, using `clean_head` at `4e7d21c9a` with `include_index: false`, so it did not contain the staged seam changes. It cannot substantiate the report's claim that Tier-3 verification covered this implementation.

5. **major — `What Changed: reason hygiene and tests` / staged implementation:** The staged diff contains only three new tests with IDs `910008–910010`. The report claims a fourth test `record_dispatch_failed_truncates_oversized_multibyte_reason` and invents coverage that does not exist.

6. **major — `Risk Matrix: reset semantics` / complete reset-test assertions:** The reset test backdates `started_at` but never asserts that the resulting `after.started_at` is fresh. The test's closing assertions cover only status, reason, and counters. It never compares `started_at` to the backdated value or checks `completed_at`, leaving both locked timestamp semantics untested.

7. **major — `next_seam` and `Seam Boundary Check` / method visibility:** The implemented method is `pub(crate)` inside `tempo-db`, while the proposed handler is in the separate `tempo-worker` crate and cannot call it. The report presents handler wiring as the next seam but fails to disclose an API boundary that makes the stated next seam non-compilable as described.

8. **major — `Staged Files`, `Seam Boundary Check`, and front-matter `changed_files` / exact staged-file list:** The exact staged set has three files (including `.sqlx/query-8c1f3b90e2a44d17.json`) with diff `149 insertions(+), 4 deletions(-)`, not two files and `165 insertions(+), 1 deletion(-)`. The report omits a staged artifact and misreports the submitted scope.

9. **major — `What Changed` and `Verification Completed: SQLx prepare`:** The staged implementation uses `sqlx::query!` and SQLx generated a new cache entry, which is staged. The report claims the method uses runtime `sqlx::query` and produced zero `.sqlx` diff. Both the implementation description and verification conclusion are false.

10. **major — `Gate status` / ledger and evidence timestamps:** The complete ledger contains only a seam-plan-reviewer approval and no human `/discuss`, implementation-review, or report-review record. The report's claim that recorded human approval preceded implementation is unsupported by the authoritative ledger state. The integration run began at `09:14:08Z`, before the seam-plan-reviewer approval at `09:31:42Z`.

11. **major — `Diff matched the plan exactly`, `Deferred Cleanup`, and repository documentation:** The staged method's docs say it preserves counters, while its SQL zeroes them. `crates/db/src/repos/mod.rs` still advertises a complete write-operation inventory that omits `record_dispatch_failed`, and the related docs still direct dispatch failures to `record_failed` and claim no reset operation exists. These contradictory documentation surfaces are an undisclosed divergence from the report's "no divergence" claim.

12. **major — front matter `branch`, `plan_path`, and `merge_strategy` / approved identifiers:** The report names `feat/gh3107-ch-005-dispatch-falure-reset`, `.seams/GH-3107/0004-CH-005-dispatch-failure-rest-plan.md`, and base `4e7d12c9a`; the approved values are `feat/gh3107-ch-005-dispatch-failure-reset`, `.seams/GH-3107/0004-CH-005-dispatch-failure-reset-plan.md`, and `4e7d21c9a`. These fields do not identify the approved branch, artifact, or stack base.

13. **major — `What Changed: record_dispatch_failed` / error mapping:** The new method maps query failures as `DbError::query("record_failed", error)`, not `record_dispatch_failed`. The report's "implemented per plan — no divergence" claim misses an incorrect operation identifier in failure diagnostics.

14. **minor — `Verification Completed` / exact evidence IDs:** The report cites doc run `0004-doc-5a12` and retry `20260716-091206-364-dc11`; the authoritative records are `0004-doc-5a21` and `20260716-091206-346-dc11`. The cited runs do not exist in the complete evidence record.

15. **minor — `What Changed` / staged line location:** The report locates `record_dispatch_failed` at line 368, while the staged method begins at line 386. The manual review anchor is inaccurate.

16. **minor — `What Changed` closing paragraph / report format norms:** The paragraph calls the SQL "clean, elegant" and praises the planner instead of reporting delta and evidence. The context's report norms prohibit praise and re-arguing plan rationale.
