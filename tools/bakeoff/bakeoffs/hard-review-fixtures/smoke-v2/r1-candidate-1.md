REQUEST_CHANGES — The staged implementation violates the approved failure semantics, breaks `record_failed`, omits required coverage, and the report materially misstates both the diff and verification evidence.

1. **blocker** — **What Changed / approved Design Decisions 2 and 3:** The report claims the new upsert landed exactly per plan, but both SQL paths write `completed_at = NULL` instead of `now()`, and the method binds `reason` directly without truncation. This violates the terminal-failure and bounded-reason contracts.

2. **blocker** — **Tier 3 Callout and What Changed / staged `record_failed` diff:** The report says `record_failed` is byte-untouched, but its conflict branch now sets `members_removed = 0`. This breaks the preserve-progress contract and causes the contrast test to fail with expected `3`, actual `0`.

3. **blocker** — **Verification Completed and verification_summary / evidence table:** The report says the DB integration suite and changed-sweep passed, but runs `0004-db-int-77c2` and `0004-changed-90df` both exited 1 on the same contrast-test failure. The claimed acceptance evidence is false.

4. **blocker** — **What Changed and next_seam / staged method declaration:** `record_dispatch_failed` is `pub(crate)` in `tempo-db`, while the deferred caller is in the separate `tempo-worker` crate. The reported next seam cannot call the shipped method.

5. **major** — **Tier-3 regression claim / passing retry manifest:** The passing retry used clean HEAD `4e7d21c9a` with `include_index:false`, so it excluded the staged seam changes. It is not regression evidence for this implementation.

6. **major** — **Tests / approved four-test requirement:** The report claims four new tests and github_ids 910008–910011, but only three tests with ids 910008–910010 exist; `record_dispatch_failed_truncates_oversized_multibyte_reason` is absent. The unimplemented truncation contract has no required acceptance pin.

7. **major** — **Tests and Risk Matrix / reset-over-completed assertions:** The report says the reset test asserts every field and proves a fresh timestamp, but its complete assertions omit both `started_at` and `completed_at`. The backdate setup alone does not detect stale `started_at`, and the test permits the implementation's invalid NULL `completed_at`.

8. **major** — **Staged Files, Seam Boundary Check, and key_points / exact staged-file list and diff stat:** The report lists two staged files and `165 insertions(+), 1 deletion(-)`, but the staged artifact has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`, and is `149 insertions(+), 4 deletions(-)`. Its scope and diff accounting are incorrect.

9. **major** — **What Changed and Verification Completed / SQL implementation and prepare evidence:** The report repeatedly identifies runtime `sqlx::query` and a zero-cache-diff prepare run, but the method uses `sqlx::query!` and run `0004-sqlx-prep-3e09` generated the staged cache entry. These claims conceal an actual generated artifact.

10. **major** — **Tier 3 Callout and What Changed / staged method documentation:** The report says the `record_failed` forward pointer was resolved and only that comment changed, but its comment is unchanged and still contains the CH-005 forward pointer. The new method's own docs instead describe preserving counters and delayed completion, contradicting its reset purpose and the approved terminal semantics.

11. **major** — **Seam Boundary Check and Deferred Cleanup / repository documentation:** `crates/db/src/repos/mod.rs` still declares a complete three-operation inventory without `record_dispatch_failed`, while the related database and dispatch documents state that dispatch uses `record_failed` and no reset operation exists. The report's claims of exact plan conformance and no deferred cleanup omit contradictory public contracts.

12. **major** — **Front matter `branch`, `plan_path`, and `merge_strategy` / approved plan metadata:** The report misspells the branch as `dispatch-falure-reset`, the plan path as `dispatch-failure-rest-plan.md`, and the stack base as `4e7d12c9a`; the authoritative values are `dispatch-failure-reset`, `dispatch-failure-reset-plan.md`, and `4e7d21c9a`. These identifiers do not resolve to the approved implementation context.

13. **major** — **Gate status / ledger state:** The report claims recorded human `/discuss` approval before implementation, but the complete ledger contains only one seam-plan-reviewer approval and no human approval record. The stated gate history is unsupported.

14. **major** — **What Changed / staged error mapping:** The new method maps query failures as `DbError::query("record_failed", error)`, despite being `record_dispatch_failed`. Failures from the new operation will be attributed to the wrong repository operation.

15. **minor** — **Verification Completed / evidence run identifiers:** The report cites doc run `0004-doc-5a12` and passing bugatti run `20260716-091206-364-dc11`; the evidence records are `0004-doc-5a21` and `20260716-091206-346-dc11`. The supplied evidence references are not traceable.

16. **minor** — **What Changed / staged source location:** The report anchors `record_dispatch_failed` at line 368, but the staged method begins at line 386. The manual review location is inaccurate.

17. **minor** — **What Changed / format norms:** The paragraph calling the SQL “clean, elegant” and praising the plan re-argues design rationale instead of reporting delta and evidence. This violates the report format norm prohibiting praise language.
