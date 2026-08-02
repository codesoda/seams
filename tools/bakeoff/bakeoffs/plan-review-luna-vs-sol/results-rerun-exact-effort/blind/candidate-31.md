REQUEST_CHANGES — The report misstates the implemented contract, staged diff, gate history, and multiple failing or inapplicable verification results.

1. **blocker — `summary`, Tier 3 Callout, and What Changed:** The report says `record_dispatch_failed` implements the plan exactly, but the staged SQL writes `completed_at = NULL` on both paths while the approved contract requires fresh `completed_at = now()` for every terminal failed attempt. This ships the explicitly rejected state and contradicts readers that treat `failed` as terminal.

2. **blocker — What Changed (`record_failed`) and Risk Matrix:** The report says `record_failed` SQL is byte-for-byte untouched, but its conflict branch now sets `members_removed = 0`. This breaks the preserve-progress contract and causes the contrast test to fail with expected `3`, actual `0`.

3. **blocker — Verification Completed and `verification_summary`:** Runs `0004-db-int-77c2` and `0004-changed-90df` both exited 1, contrary to the report's “all tests passed” and “PASS” claims. The required acceptance gate is not green.

4. **major — Tier and Gate Check:** The only plan record was approved at `2026-07-16T09:31:42Z`, after the DB integration run began at `09:14:08Z`, and the complete ledger has no recorded human `/discuss` approval. The claim that both approvals preceded implementation is false, so the required pre-implementation gate was not honored.

5. **major — Verification Completed (Tier-3 bugatti):** The passing retry manifest used `clean_head` at `4e7d21c9a` with `include_index:false`, so it excluded the staged seam changes. It cannot substantiate the report's claim that the seam passed its pre-staging Tier-3 regression.

6. **major — What Changed (`record_dispatch_failed`) and next-seam claims:** The new method is `pub(crate)` in `tempo-db`, while the named future caller is in the separate `tempo-worker` crate. The reported forward-built surface cannot be called by the deferred handler seam.

7. **major — What Changed (reason hygiene) and Tests:** The report claims shared multibyte-safe truncation and a corresponding fourth test, but the method binds `reason` directly and never calls `truncate_reason_to_char_boundary`; only three tests with IDs 910008–910010 exist. The approved truncation contract and test 910011 are both missing.

8. **major — Tests and Risk Matrix (timestamp freshness):** The reset-over-completed test backdates setup but never compares the resulting `started_at` with that value, despite the report saying it pins every field and deterministic freshness. It therefore does not verify the plan's fresh-`started_at` requirement, and its closing assertions also omit `completed_at`.

9. **major — What Changed (“implemented per plan — no divergence”):** The method's docs instead promise preservation of current counters and deferred `completed_at`, directly opposing the reset and terminal-at-write plan contract. The report neither discloses this divergence nor the misleading API documentation.

10. **major — What Changed (`record_failed` doc pointer):** The report says the forward pointer was resolved, but the doc comment is unchanged and still says “CH-005 adds the distinct dispatch-failure reset.” This leaves the expressly required documentation edit undone while reporting it complete.

11. **major — Staged Files, `changed_files`, Seam Boundary Check, and SQLx verification:** The exact staged set has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`, because the implementation uses `sqlx::query!`; the report claims two files, runtime `sqlx::query`, and zero `.sqlx` diff. The true diff is 3 files, 149 insertions and 4 deletions, not either reported 2-file/165-insertion account.

12. **major — Seam Boundary Check and Deferred Cleanup:** `crates/db/src/repos/mod.rs` still labels an inventory omitting the new method as complete, while `docs/database/snapshot-state.md` and `docs/ops/member-sync-dispatch.md` still direct all dispatch failures to `record_failed` and deny that a reset operation exists. The report's “none” cleanup and clean boundary claims omit contradictory shipped documentation.

13. **major — What Changed (`record_dispatch_failed` error path):** The new operation maps failures as `DbError::query("record_failed", error)`, but the report declares exact conformance and no divergence. This misattributes dispatch-reset database errors to a different operation.

14. **major — front matter (`branch`, `plan_path`, `merge_strategy`):** The approved branch is `feat/gh3107-ch-005-dispatch-failure-reset`, the plan path ends in `dispatch-failure-reset-plan.md`, and the base is `4e7d21c9a`; the report records misspelled branch/path values and base `4e7d12c9a`. These identifiers do not point reviewers at the approved implementation lineage.

15. **minor — What Changed source anchor:** The report places `record_dispatch_failed` at line 368, while the staged method begins at line 386. The manual review anchor is inaccurate.

16. **minor — Verification Completed run identifiers:** The report cites doc run `0004-doc-5a12` and passing bugatti run `20260716-091206-364-dc11`; the evidence records `0004-doc-5a21` and `20260716-091206-346-dc11`. These claims are not traceable to the exact evidence ledger.

17. **minor — What Changed closing prose:** The report praises and re-argues the design as “clean, elegant” rather than restricting itself to delta and evidence. This violates the report format norm and obscures the undisclosed deviations immediately above it.
