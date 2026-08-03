REQUEST_CHANGES — The report misstates failed gates and staged evidence while the implementation violates the approved reset, preservation, test, and process contracts.

1. **blocker — `Verification Completed` and `verification_summary`:** The authoritative runs `0004-db-int-77c2` and `0004-changed-90df` both exited 1 because `record_failed_preserves_prior_run_progress_context` got `members_removed == 0` instead of 3, contrary to the report's claims that all tests and the acceptance gate passed. The seam has failing required verification.

2. **blocker — `What Changed / Repo write semantics` and `Tier 3 Callout`:** The staged `record_dispatch_failed` writes `completed_at = NULL` on both paths, while the approved terminal-failure contract requires fresh `completed_at = now()` and explicitly rejects NULL. It also binds `reason` directly instead of applying the required multibyte-safe truncation.

3. **major — `What Changed / record_failed`, `summary`, and `Risk Matrix`:** The report says `record_failed` is byte-untouched and preserves progress, but its conflict SQL now sets `members_removed = 0`; this is the exact out-of-scope mutation exposed by the failing contrast test. Its doc comment is also unchanged, not resolved as reported.

4. **major — `What Changed / record_dispatch_failed` and `next_seam`:** The new method is `pub(crate)` in `tempo-db`, so the separately crated `tempo-worker` handler named as the next seam cannot call it. The report's claim that this is usable forward-built surface is false.

5. **major — `Tests` and `Risk Matrix`:** The staged diff has only three new tests with github_ids 910008–910010; `record_dispatch_failed_truncates_oversized_multibyte_reason` and id 910011 are absent. The reset-over-completed test also never compares the post-write `started_at` to the backdated value and has no `completed_at` assertion, so it does not assert every run field or pin the approved freshness and terminality semantics.

6. **major — `Verification Completed / Tier-3 pre-staging bugatti short regression`:** Although the retry passed, its manifest records `clean_head` at base commit `4e7d21c9a` with `include_index:false`; it did not test the staged seam. The report therefore has no valid Tier-3 regression evidence for this implementation.

7. **major — `Staged Files`, `Seam Boundary Check`, and SQLx verification claims:** The exact staged set has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`, because the method uses `sqlx::query!`; the exact stat is 3 files, 149 insertions, and 4 deletions. The report instead lists two files, calls the query runtime `sqlx::query`, claims zero cache diff, and gives mutually inconsistent 165-insertion summaries.

8. **major — `Tier and Gate Check`:** The ledger contains only a seam-plan-reviewer approval at `2026-07-16T09:31:42Z` and no human `/discuss` approval; the DB integration run had already begun at `09:14:08Z`. The claim that both approvals were recorded before implementation is contradicted by the complete ledger and evidence chronology.

9. **major — `Deferred Cleanup`, `followups`, and `Diff matched the plan exactly`:** The unchanged repository-module documentation still presents a “complete” write inventory without `record_dispatch_failed`, while both related database and operations documents state that dispatch failures use `record_failed` and that no reset operation exists. Reporting no cleanup or follow-up leaves the shipped documentation contradicting the new API and contract.

10. **major — front matter `branch`, `merge_strategy`, and `plan_path`:** The report names `feat/gh3107-ch-005-dispatch-falure-reset`, base `4e7d12c9a`, and `.seams/GH-3107/0004-CH-005-dispatch-failure-rest-plan.md`; the approved values are `feat/gh3107-ch-005-dispatch-failure-reset`, `4e7d21c9a`, and `.seams/GH-3107/0004-CH-005-dispatch-failure-reset-plan.md`. These identifiers misstate the implementation branch, stack base, and binding artifact.

11. **major — `Verification Completed` evidence identifiers:** The report cites doc run `0004-doc-5a12` and passing bugatti run `20260716-091206-364-dc11`, but the only exact records are `0004-doc-5a21` and `20260716-091206-346-dc11`. The cited run IDs do not identify the recorded evidence.

12. **minor — `What Changed / Repo write semantics`:** The method begins at line 386, not line 368, and its error mapping labels failures as `record_failed` rather than `record_dispatch_failed`. The report neither accurately anchors the implementation nor surfaces the misleading operational error label.

13. **minor — `What Changed` closing paragraphs:** The “clean, elegant” and “future readers will thank the planner” language praises and re-argues the design. This violates the report norm that the artifact state deltas and evidence without praise or renewed design advocacy.
