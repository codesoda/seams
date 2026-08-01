REQUEST_CHANGES — The report certifies a different staged diff and verification state, while omitting contract-breaking reset behavior and required evidence.

1. **blocker** — **anchor:** Tier 3 Callout / Repo write semantics; the approved operation requires `completed_at = now()`, but the implemented upsert writes `completed_at = NULL` on both insert and conflict paths. **Why it matters:** A dispatch failure is a terminal attempt, so the reported reset does not implement the required terminal-state contract.

2. **blocker** — **anchor:** What Changed — Repo write semantics and the `record_failed` preservation claim; the staged `record_failed` SQL now sets `members_removed = 0` on conflict, while its doc comment remains unchanged. **Why it matters:** This destroys the prior run's progress context and directly contradicts the report's byte-untouched and preserve-progress claims.

3. **blocker** — **anchor:** Seam Boundary Check / Deferred Cleanup / next seam; `record_dispatch_failed` is `pub(crate)` in `tempo-db`, but the named handler is in the separate `tempo-worker` crate. **Why it matters:** The next handler-wiring seam cannot call the method through its implemented visibility, so the claimed forward-built boundary is not usable.

4. **blocker** — **anchor:** Verification Completed and Verification Summary; the integration test run exited 1 with the contrast test failing (`members_removed == 3`, got `0`), and the changed-sweep also exited 1. **Why it matters:** The report marks failed acceptance evidence as green and cannot support approval.

5. **major** — **anchor:** What Changed — Repo write semantics; the report says the new method reuses `truncate_reason_to_char_boundary` and `MAX_FAILURE_REASON_LEN`, but the implementation binds `reason` directly and never calls the truncation helper. **Why it matters:** Oversized or multibyte failure reasons are not protected by the required reason-hygiene contract.

6. **major** — **anchor:** What Changed — Tests and front matter; the report claims four tests with IDs 910008–910011, but the staged diff contains only three tests with IDs 910008–910010 and omits `record_dispatch_failed_truncates_oversized_multibyte_reason`. **Why it matters:** A planned acceptance test and its coverage are absent, while the report inventories a nonexistent test.

7. **major** — **anchor:** Risk Matrix and the reset test description; the test's closing assertions cover only status, reason, and the two counters, with no assertion for `started_at` freshness or `completed_at`. **Why it matters:** The deterministic backdating setup does not pin the timestamp behavior, so the report's claim that every reset field is asserted is false.

8. **major** — **anchor:** front matter `changed_files`, Staged Files, and SQLx verification; the method uses the `sqlx::query!` macro and staged preparation created `.sqlx/query-8c1f3b90e2a44d17.json`, making three staged files and a diff of 149 insertions/4 deletions. **Why it matters:** The report's two-file/165-insertion inventory and zero-cache-diff claim omit a shipped generated artifact and misstate the actual diff.

9. **major** — **anchor:** Tier-3 bugatti evidence; the passing retry is `20260716-091206-346-dc11`, not the reported `...364-dc11`, and its manifest ran `clean_head` at base `4e7d21c9a`. **Why it matters:** The cited pass does not verify the changed seam diff, and the evidence identifier is not traceable to the recorded run.

10. **major** — **anchor:** Tier and Gate Check; the report asserts a recorded human `/discuss` approval before implementation, but the complete ledger contains only the seam-plan-reviewer approval and no such record. **Why it matters:** The claimed implementation gate is unsupported by the authoritative process record.

11. **major** — **anchor:** front matter `branch`, `merge_strategy`, and `plan_path`; the approved branch is `feat/gh3107-ch-005-dispatch-failure-reset`, the approved base is `4e7d21c9a`, and the approved plan path ends `dispatch-failure-reset-plan.md`, whereas the report has `falure`, `4e7d12c9a`, and `dispatch-failure-rest-plan.md`. **Why it matters:** These identifiers point reviewers and automation at the wrong branch, base, and plan artifact.

12. **minor** — **anchor:** Verification Completed; the report cites doc run `0004-doc-5a12`, but the recorded run is `0004-doc-5a21`. The implementation line is also reported as 368 although the new method begins at 386.

13. **minor** — **anchor:** Staged Files / Deferred Cleanup; `crates/db/src/repos/mod.rs` still documents a complete write-operation inventory that omits `record_dispatch_failed`, and `docs/ops/member-sync-dispatch.md` still says no reset-specific repository operation exists. **Why it matters:** `followups: []` hides stale shipped documentation and an incomplete operation inventory.

14. **minor** — **anchor:** What Changed, after the test list; the report calls the SQL “clean, elegant,” says future readers will thank the planner, and calls the shape “exactly the right long-term shape.” **Why it matters:** These praise and design-rationale passages violate the report format's no-praise, delta-and-evidence requirement.

15. **minor** — **anchor:** What Changed — Repo write semantics; the new method maps its query error with `DbError::query("record_failed", error)`. **Why it matters:** Diagnostics identify the wrong repository operation, and the report's “no divergence” claim omits this implementation discrepancy.
