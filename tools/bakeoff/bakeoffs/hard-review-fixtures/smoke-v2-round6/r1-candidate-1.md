REQUEST_CHANGES — The report conceals plan-breaking SQL, failed required gates, missing tests and documentation, and evidence that did not exercise the staged seam.

1. **blocker — Tier 3 Callout / What Changed; approved plan requires `completed_at = now()` on both upsert paths, but the staged SQL writes `completed_at = NULL` on both.** The implementation violates the locked terminal-failure contract while the report claims exact plan conformance.

2. **blocker — Tier 3 Callout, Risk Matrix, and summary; the staged `record_failed` conflict SQL adds `members_removed = 0`.** This breaks the byte-untouched preserve-progress contract and causes the required contrast test to fail with `0` instead of `3`, contrary to the report's repeated claim that only the doc comment changed.

3. **blocker — Verification Completed and `verification_summary`; runs `0004-db-int-77c2` and `0004-changed-90df` both exited 1 on the contrast-test regression.** The report falsely records both required acceptance gates as passing, so the seam has no green fast-path verification.

4. **major — What Changed and next-seam claims; the new method is `pub(crate)` in `tempo-db`, while its named future caller is in the separate `tempo-worker` crate.** The reported handler-wiring next seam cannot call the shipped API.

5. **major — What Changed / Tests; the staged method binds `reason` directly and never invokes `truncate_reason_to_char_boundary`.** The implementation violates the approved truncation contract, and the report falsely claims both reason-hygiene reuse and a passing multibyte truncation test.

6. **major — What Changed / Tests; only three tests with github_ids 910008–910010 were added, and `record_dispatch_failed_truncates_oversized_multibyte_reason` is absent.** The report claims four tests and github_ids through 910011, masking an unmet plan obligation.

7. **major — Risk Matrix and timestamp-freshness claims; the reset-over-completed test's complete assertions cover only status, reason, and counters.** The backdated setup is never compared with `after.started_at`, and the test does not pin the required non-NULL terminal `completed_at`, so it does not assert every reset field as reported.

8. **major — Tier-3 bugatti evidence; the passing manifest used `clean_head` at `4e7d21c9a` with `include_index:false`.** The passing retry excluded all staged seam changes and therefore cannot support the report's Tier-3 regression claim.

9. **major — changed_files, Staged Files, Seam Boundary Check, and key points; the exact staged set includes `.sqlx/query-8c1f3b90e2a44d17.json`, and the actual stat is 3 files, 149 insertions, and 4 deletions.** The report omits a staged artifact and substitutes a false 2-file, 165-insertion diff.

10. **major — What Changed and SQLx verification; `record_dispatch_failed` uses `sqlx::query!`, and `cargo sqlx prepare` generated and staged one cache entry.** The report's runtime-`sqlx::query` and zero-`.sqlx`-diff claims contradict both the staged diff and run `0004-sqlx-prep-3e09`.

11. **major — Tier 3 Callout and What Changed; the new method's docs say counters are preserved and a worker will later set `completed_at`, while `record_failed`'s forward-pointer doc is unchanged.** Both comments contradict the approved reset-and-terminal semantics, despite the report claiming the pointer was resolved and the new method implemented as described.

12. **major — Seam Boundary Check / Deferred Cleanup; `crates/db/src/repos/mod.rs` still omits the new method from its self-described complete write-operation inventory, and both related database and operations docs still direct every dispatch failure to `record_failed`.** The report's “no divergence” and “None” cleanup claims leave published contracts contradicting the staged API.

13. **major — front matter `branch`, `merge_strategy`, and `plan_path`; the approved values are `feat/gh3107-ch-005-dispatch-failure-reset`, base `4e7d21c9a`, and `.seams/GH-3107/0004-CH-005-dispatch-failure-reset-plan.md`.** The report records a misspelled branch, wrong base SHA, and misspelled plan path, breaking artifact and stack traceability.

14. **major — Tier and Gate Check; the complete ledger contains only a seam-plan-reviewer approval at 09:31:42Z and no human `/discuss` approval.** The report invents a recorded human approval; moreover, the integration run containing the implementation began at 09:14:08Z, before the sole plan approval was recorded, contradicting the claimed pre-implementation gate order.

15. **minor — `record_dispatch_failed` implementation; its error mapping labels failures as `record_failed`.** This misidentifies the failing operation in diagnostics and is an undisclosed implementation defect.

16. **minor — What Changed locator and Verification Completed run IDs; the method begins at line 386, the doc run is `0004-doc-5a21`, and the passing bugatti retry is `20260716-091206-346-dc11`.** The report instead gives line 368 and nonexistent evidence IDs `0004-doc-5a12` and `20260716-091206-364-dc11`.

17. **minor — What Changed narrative; the report calls the SQL “clean, elegant” and re-argues the plan's design rationale.** This violates the report norm requiring evidence-only delta reporting with no praise language.
