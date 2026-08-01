REQUEST_CHANGES — The report conceals contract-breaking implementation divergences, failed required gates, and evidence that did not test the staged seam.

1. **blocker — `What Changed / Repo write semantics`:** The approved contract requires `completed_at = now()` on both paths, but the staged SQL writes `completed_at = NULL`; readers treat `failed` as terminal, so this implementation creates an invalid failed-row state while the report claims exact conformance.

2. **blocker — `What Changed / Repo write semantics` and `next_seam`:** The staged method is `pub(crate)` in `tempo-db`, while the deferred caller is in the separate `tempo-worker` crate. The claimed next seam cannot wire this API as reported.

3. **blocker — `Tier 3 Callout`, `Verification Completed`, and `Risk Matrix`:** `record_failed` is not byte-untouched: its conflict branch now resets `members_removed` to zero. The targeted integration run and changed-sweep both exit 1 because the contrast test expected the preserved value 3 and got 0, so the report falsely marks a broken preserve-progress contract and two required gates as passing.

4. **blocker — `Verification Completed / Tier-3 pre-staging bugatti short regression`:** The passing retry manifest is `clean_head` at `4e7d21c9a` with `include_index:false`, so it excludes the staged implementation entirely. It cannot establish the required Tier-3 regression result for this seam.

5. **blocker — `Tier and Gate Check`:** The report claims recorded human `/discuss` approval before implementation, but the complete ledger contains only a seam-plan-reviewer approval and no human approval record. The required pre-implementation gate is unsupported.

6. **major — `What Changed / Repo write semantics`:** The method binds `reason` directly and never calls `truncate_reason_to_char_boundary`, contrary to both the approved truncation contract and the report's reason-hygiene claim. Oversized failure reasons are therefore not handled as reported.

7. **major — `What Changed / Tests`:** Only three tests with github_ids 910008–910010 were added; `record_dispatch_failed_truncates_oversized_multibyte_reason` and github_id 910011 are absent. The report repeatedly claims all four planned tests exist and passed.

8. **major — `What Changed / Tests` and `Risk Matrix`:** The reset-over-completed test backdates setup but never compares the resulting `started_at` with the backdated value, and its closing assertions omit both timestamps. It does not pin the fresh-`started_at` behavior or “assert every field” as claimed.

9. **major — `Staged Files`, `changed_files`, and `Verification Completed / sqlx prepare`:** The exact staged set includes `.sqlx/query-8c1f3b90e2a44d17.json` because the new method uses `sqlx::query!`; the report omits that file and falsely says runtime `sqlx::query` produced zero cache diff. This also invalidates the claimed two-file boundary and overscope check.

10. **major — `Tier 3 Callout / record_dispatch_failed`:** The staged method documentation says to preserve counters and says a worker will set `completed_at`, directly contradicting the method's reset purpose and the approved terminal-write contract. The report's “no divergence” claim hides a misleading public contract at the new API.

11. **major — `What Changed / record_failed` and related documentation:** The promised doc-pointer resolution did not occur: `record_failed` still says CH-005 will add the operation. The unchanged complete inventory in `crates/db/src/repos/mod.rs`, `docs/database/snapshot-state.md`, and `docs/ops/member-sync-dispatch.md` also continue to omit or deny the reset operation, so the report's `Deferred Cleanup: None` leaves contradictory documentation behind.

12. **major — `What Changed / Repo write semantics`:** The new query maps failures as `DbError::query("record_failed", error)` rather than identifying `record_dispatch_failed`. The report's exact-match claim omits an incorrect diagnostic label that will misattribute production query failures.

13. **major — front matter `branch`, `plan_path`, and `merge_strategy`:** The report names `feat/gh3107-ch-005-dispatch-falure-reset`, `.seams/GH-3107/0004-CH-005-dispatch-failure-rest-plan.md`, and base `4e7d12c9a`; the approved identifiers are `feat/gh3107-ch-005-dispatch-failure-reset`, `.seams/GH-3107/0004-CH-005-dispatch-failure-reset-plan.md`, and `4e7d21c9a`. These near-miss identifiers make the report point at the wrong branch, artifact, and stack base.

14. **major — `Seam Boundary Check` and front-matter `key_points`:** The staged diff is 3 files, 149 insertions, and 4 deletions, not the reported 2 files and 165 insertions; the report also internally alternates between “165 insertions(+), no migration” and “165 insertions(+), 1 deletion(-).” Its scope accounting is neither accurate nor internally coherent.

15. **major — `Verification Completed`:** The report gives doc run `0004-doc-5a12`, but the evidence record is `0004-doc-5a21`; it gives passing bugatti run `20260716-091206-364-dc11`, but the recorded run is `20260716-091206-346-dc11`. These transposed identifiers break evidence traceability.

16. **major — `What Changed / Repo write semantics`:** The report anchors the new method at line 368, while the staged declaration begins at line 386. The manual review pointer is therefore inaccurate for the exact staged artifact.

17. **minor — closing prose in `What Changed`:** Calling the SQL “clean, elegant” and praising the planner violates the report norm against praise and re-arguing approved design rationale. It also obscures rather than reports the concrete divergences present in that SQL.
