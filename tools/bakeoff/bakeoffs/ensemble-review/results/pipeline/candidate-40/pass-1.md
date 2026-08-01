REQUEST_CHANGES — The report misstates failed gates and staged contents while the implementation violates the approved reset contract.

1. **blocker — Verification Completed / verification_summary:** The context records exit 1 for both `0004-db-int-77c2` and `0004-changed-90df`, with `record_failed_preserves_prior_run_progress_context` failing because `members_removed` became 0 instead of 3. The report falsely presents both required gates as passing.

2. **blocker — What Changed, `record_dispatch_failed` / approved Design Decision 2:** The staged SQL writes `completed_at = NULL` on insert and conflict, while the approved terminal-failure contract requires fresh `completed_at = now()` on both paths. The report's “implemented per plan” claim conceals a binding semantic violation.

3. **blocker — Tier 3 Callout and What Changed, `record_failed` / staged diff:** The report says `record_failed` is byte-untouched, but its conflict SQL now sets `members_removed = 0`; the failing contrast test proves the preserve-progress contract regressed. Its doc comment also remains unchanged rather than resolving the required forward pointer.

4. **major — Tier and Gate Check / ledger state:** The report claims reviewer and human `/discuss` approval existed before implementation, but the ledger has only one plan-reviewer approval at 09:31:42Z, after the DB run began at 09:14:08Z, and no human approval record. The claimed pre-implementation gate was not honored.

5. **major — Verification Completed, bugatti retry / run manifest:** The passing retry used clean HEAD `4e7d21c9a` with `include_index:false`, so it did not test the staged seam changes. Calling that run a green Tier-3 regression for this implementation is unsupported; the report also gives `20260716-091206-364-dc11` instead of the recorded `20260716-091206-346-dc11`.

6. **major — Staged Files, Seam Boundary Check, and key_points / exact staged-file list:** The exact staged set has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`, and the actual stat is 149 insertions and 4 deletions. The report omits the cache file and repeatedly reports two files and 165 insertions, including internally inconsistent claims of both zero and one deletion.

7. **major — What Changed and SQLx verification / staged SQL:** `record_dispatch_failed` uses `sqlx::query!`, and SQLx generated and staged a new cache entry. The report's runtime-`sqlx::query` and zero-`.sqlx`-diff claims directly contradict the implementation and evidence.

8. **major — What Changed, reason hygiene / approved plan:** The method binds `reason` directly and never calls `truncate_reason_to_char_boundary`, while the plan requires bounded, multibyte-safe truncation. The report falsely claims reuse of the truncation helper and constant.

9. **major — Tests / approved four-test obligation:** Only three tests with IDs 910008–910010 were added; `record_dispatch_failed_truncates_oversized_multibyte_reason` and ID 910011 are absent. The report invents the fourth test and therefore overstates acceptance coverage.

10. **major — Tests and Risk Matrix, timestamp freshness / reset-test assertions:** The reset test backdates setup but never compares the resulting `started_at` with the backdated value. The report's claims that the test pins fresh timestamps and “asserts every field” are false.

11. **major — Deferred Cleanup and next_seam / staged method visibility:** `record_dispatch_failed` is `pub(crate)` in `tempo-db`, but the deferred caller is in the separate `tempo-worker` crate and cannot call it. The report labels the method ready for the next seam without disclosing this blocking interface mismatch.

12. **major — Tier 3 Callout, Deferred Cleanup, and “no divergence” claims / repository documentation:** The new method's own docs say to preserve counters and defer `completed_at`, `docs/database/snapshot-state.md` and `docs/ops/member-sync-dispatch.md` still direct dispatch failures to `record_failed`, and `repos/mod.rs` omits the method from its complete inventory. These exact contract contradictions are neither surfaced nor treated as deferred work.

13. **major — What Changed, error behavior / staged implementation:** The new method maps failures as `DbError::query("record_failed", error)` rather than identifying `record_dispatch_failed`. The report's exact-plan claim omits this misleading diagnostic behavior.

14. **minor — Front matter metadata / approved plan facts:** `branch` misspells `failure`, `plan_path` uses `dispatch-failure-rest-plan.md` instead of `dispatch-failure-reset-plan.md`, and `merge_strategy` gives base `4e7d12c9a` instead of `4e7d21c9a`. These identifiers do not match the approved artifact and stack base.

15. **minor — Verification Completed, doc run / evidence table:** The report cites `0004-doc-5a12`; the only recorded doc run is `0004-doc-5a21`. This prevents exact evidence traceability.

16. **minor — What Changed closing commentary / format norms:** The report re-argues the design and praises the SQL as “clean” and “elegant.” The report norm requires delta-and-evidence prose without praise or renewed design advocacy.
