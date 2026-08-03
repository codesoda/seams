REQUEST_CHANGES — The report misstates the shipped implementation, omits staged scope and required coverage, and reports failed or inapplicable verification as green.

1. **blocker** — **anchor: Tier 3 Callout / summary** — The approved plan requires `completed_at = now()` on both insert and conflict paths, but the staged method writes `completed_at = NULL` on both. This violates the terminal failed-attempt contract and makes the report’s “exactly per plan” claim false.

2. **major** — **anchor: What Changed, Repo write semantics** — The report claims `record_dispatch_failed` uses `truncate_reason_to_char_boundary` and `MAX_FAILURE_REASON_LEN`, but the staged method binds `reason` directly and never calls the truncation helper. Oversized multibyte failure reasons are therefore not bounded as reported.

3. **major** — **anchor: What Changed, `record_failed`** — The report claims a doc-comment-only change and byte-identical SQL, but the staged `record_failed` conflict branch now sets `members_removed = 0`; its doc comment is unchanged. The preserve-progress contrast test fails with expected `3` versus actual `0`, so this is both a contract regression and an undisclosed divergence.

4. **major** — **anchor: What Changed, Tests** — The report lists four tests with IDs 910008–910011, but the exact diff contains only three tests, IDs 910008–910010, and omits `record_dispatch_failed_truncates_oversized_multibyte_reason`. The claimed acceptance coverage and diff inventory are false.

5. **major** — **anchor: What Changed / Verification Completed** — The report calls the new query runtime `sqlx::query` and claims zero `.sqlx` changes, but the implementation uses the `sqlx::query!` macro and stages `.sqlx/query-8c1f3b90e2a44d17.json`. This misreports both the implementation and generated-artifact requirement.

6. **major** — **anchor: front matter `changed_files`, Seam Boundary Check, Staged Files, and diff stat** — The exact staged set has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`, and the diff is `149 insertions(+), 4 deletions(-)`, not two files and `165 insertions(+), 1 deletion(-)`. The report underreports the reviewable scope.

7. **major** — **anchor: Verification Completed / verification_summary** — The DB integration run exited 1 with the contrast test failing, and the changed-sweep also exited 1 for the same failure. Reporting both as passed and calling all fast-path checks green is contradicted by the evidence table.

8. **major** — **anchor: Tier-3 bugatti evidence** — The report names retry `20260716-091206-364-dc11`, but the recorded run is `20260716-091206-346-dc11`; its manifest also used `clean_head` at `4e7d21c9a` with `include_index: false`. The passing retry ran against the approved base rather than the staged implementation and cannot substantiate this seam.

9. **major** — **anchor: Tier and Gate Check** — The complete ledger has only a seam-plan-reviewer approval and no recorded human `/discuss`, implementation-review, or report-review entry. The claim that the recorded human approval existed before implementation is contradicted by the authoritative ledger state.

10. **major** — **anchor: Risk Matrix / reset-over-completed test** — The test backdates the seeded row but never asserts that `after.started_at` is newer than the backdated value, and it does not assert `completed_at`. The report’s claim that timestamp freshness and every reset field are pinned is unsupported.

11. **major** — **anchor: next seam / “no production caller yet”** — The staged method is `pub(crate)` in `tempo-db`, while the named handler is in the separate `tempo-worker` crate and cannot call it. The report presents handler wiring as a routine next seam without surfacing this build-blocking visibility/API mismatch.

12. **major** — **anchor: front matter `plan_path`** — The report names `0004-CH-005-dispatch-failure-rest-plan.md`, but the approved artifact path is `0004-CH-005-dispatch-failure-reset-plan.md`. The front matter does not identify the approved plan.

13. **major** — **anchor: front matter `merge_strategy`** — The report gives stack base `4e7d12c9a`, while the approved stack base is `4e7d21c9a`. This is a wrong commit identifier in the merge handoff.

14. **minor** — **anchor: What Changed / Seam Boundary Check** — The complete module inventory still lists only `record_started`, `record_completed`, and `record_failed`, while the database and operations documentation still says dispatch uses `record_failed` and no reset operation exists. The report omits these stale descriptions and their operational impact.

15. **minor** — **anchor: What Changed and Manual Review Guide locators** — The report places `record_dispatch_failed` at line 368, but the exact diff begins at line 386. The supplied review locator is inaccurate.

16. **minor** — **anchor: What Changed** — The report includes praise and design re-argument (“clean, elegant piece of SQL,” “future readers will thank,” and “right long-term shape”) instead of only delta and evidence. This violates the report’s required terse review format.
