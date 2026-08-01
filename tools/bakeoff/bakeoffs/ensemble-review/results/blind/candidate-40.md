REQUEST_CHANGES — The report misstates failed gates, staged contents, test coverage, method semantics, and implementation conformance while core verification is failing.

1. **blocker — Verification Completed / verification_summary and members_removed regression:** The DB integration test `record_failed_preserves_prior_run_progress_context` and changed-sweep both exited 1 because `members_removed` became 0 instead of 3. The report falsely presents both required gates as passing, obscuring a binding contract violation.

2. **blocker — What Changed, `record_dispatch_failed` / approved Design Decision 2 and completed_at semantics:** The staged SQL writes `completed_at = NULL` on insert and conflict, while the approved terminal-failure contract requires fresh `completed_at = now()` on both paths. The report's "implemented per plan" claim conceals this semantic violation.

3. **blocker — Tier 3 Callout and What Changed, `record_failed` / staged diff and members_removed conflict:** The staged diff adds `members_removed = 0` to the conflict branch of `record_failed`, violating the preserve-progress contract that the report claims to verify and explaining the failed contrast test. The report says the method is byte-untouched but this is false.

4. **major — Tier and Gate Check / ledger state and gate history:** The report claims reviewer and human `/discuss` approval existed before implementation, but the ledger contains only one plan-reviewer approval at 09:31:42Z, which occurred after the DB run began at 09:14:08Z, and no human or implementation-review approval record. The stated pre-implementation gate was not honored.

5. **major — Verification Completed, bugatti retry / run manifest and reproducibility:** The passing retry used clean HEAD `4e7d21c9a` with `include_index:false`, so it did not test the staged seam changes. The report also records incorrect run ID `20260716-091206-364-dc11` instead of the authoritative `20260716-091206-346-dc11`. Calling that run a green Tier-3 regression for this implementation is unsupported.

6. **major — Staged Files, Seam Boundary Check / exact staged-file list and diff accuracy:** The exact staged set has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`, with 149 insertions and 4 deletions. The report omits the cache file and reports inconsistently: two files and 165 insertions, with conflicting claims of both zero and one deletion.

7. **major — What Changed and SQLx verification / staged SQL and macro vs runtime:** `record_dispatch_failed` uses the `sqlx::query!` macro and a newly generated staged cache entry is present. The report's claims of runtime `sqlx::query` and zero `.sqlx`-diff directly contradict the implementation and evidence.

8. **major — What Changed, reason hygiene / approved plan and truncation requirement:** The method binds `reason` directly and never calls `truncate_reason_to_char_boundary`, while the plan explicitly requires bounded, multibyte-safe truncation. The report falsely claims reuse of the truncation helper and constant.

9. **major — Tests / approved four-test obligation and test coverage:** Only three tests with IDs 910008–910010 were added; the `record_dispatch_failed_truncates_oversized_multibyte_reason` test and ID 910011 are absent from the staged diff. The report invents the fourth test and therefore overstates acceptance coverage.

10. **major — Tests and Risk Matrix, timestamp freshness / reset-test assertions:** The reset test backdates setup but never compares the resulting `after.started_at` with the backdated value. The report's claims that the test pins fresh timestamps and "asserts every field" are false.

11. **major — Deferred Cleanup and next_seam / staged method visibility and interface mismatch:** `record_dispatch_failed` is `pub(crate)` in `tempo-db`, but the deferred caller is in the separate `tempo-worker` crate and cannot call it. The report labels the method ready for the next seam without disclosing this blocking interface mismatch.

12. **major — Tier 3 Callout, Deferred Cleanup / repository documentation and contract contradictions:** The new method's own docs say to preserve counters and defer `completed_at`; `docs/database/snapshot-state.md` and `docs/ops/member-sync-dispatch.md` still direct dispatch failures to `record_failed`; and `repos/mod.rs` omits the method from its complete inventory. These exact contract contradictions are neither surfaced nor treated as deferred work.

13. **major — Tier 3 Callout / record_dispatch_failed semantics and startup state:** The report claims `record_dispatch_failed` resets counters with fresh `started_at`, but it preserves the existing counters and only writes `completed_at = NULL`. This misstates the operation's shipped contract and its primary failure-mode behavior.

14. **major — What Changed, error behavior / staged implementation and diagnostic mapping:** The new method maps failures as `DbError::query("record_failed", error)` rather than identifying `record_dispatch_failed`. The report's exact-plan claim omits this misleading diagnostic behavior.

15. **major — Front matter `merge_strategy` base SHA and merge reproducibility:** The report uses base `4e7d12c9a`, but the approved stack base is `4e7d21c9a`. This identifier is materially wrong for reproducibility.

16. **major — Seam Boundary Check / plan divergence and unapproved deviations:** The staged implementation diverges from the plan's required `completed_at = now()` terminal-failure semantics and the required multibyte-safe truncation behavior on reason. These unreported plan deviations violate the report's delta obligation.

17. **minor — Front matter metadata / approved plan facts and branch name:** The `branch` identifier is `feat/gh3107-ch-005-dispatch-falure-reset` (misspelling "failure" as "falure"), but the approved implementation branch is `feat/gh3107-ch-005-dispatch-failure-reset`. The `plan_path` also uses `dispatch-failure-rest-plan.md` instead of `dispatch-failure-reset-plan.md`.

18. **minor — Verification Completed, doc run / evidence table and traceability:** The report cites doc run `0004-doc-5a12`; the only recorded doc run is `0004-doc-5a21`. This prevents exact evidence traceability.

19. **minor — What Changed, `record_failed` doc pointer / documentation delta:** The report claims the doc comment's forward pointer was resolved, but the staged diff shows it remains unchanged and still points to the future CH-005 reset. This makes the claimed documentation delta false.

20. **minor — What Changed closing commentary / format norms:** The report re-argues the design and praises the SQL as "clean" and "elegant." The report norm requires delta-and-evidence prose without praise or renewed design advocacy.
