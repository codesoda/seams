REQUEST_CHANGES — The report materially misstates the staged implementation and verification, while the implementation violates the approved dispatch-failure contract.

1. **blocker** — **Anchor:** Tier 3 Callout / `record_dispatch_failed`; the approved plan requires `completed_at = now()` on insert and conflict, but the staged SQL writes `completed_at = NULL` on both paths. **Why it matters:** A dispatch failure is a terminal attempt, so this violates the locked status and completion contract.

2. **blocker** — **Anchor:** Next seam candidate / `record_dispatch_failed` declaration; the staged method is `pub(crate)` in `tempo-db`, while the named handler is in the separate `tempo-worker` crate and cannot call it. **Why it matters:** The proposed next handler-wiring seam cannot use the operation as implemented.

3. **major** — **Anchor:** What Changed, repo write semantics; the report claims reason hygiene and no divergence, but the staged method binds `reason` directly and never calls `truncate_reason_to_char_boundary`. Its error mapping also labels failures as `record_failed`. **Why it matters:** Oversized or multibyte reasons can violate the established cap, and diagnostics identify the wrong operation.

4. **major** — **Anchor:** Tier 3 Callout / record-failed SQL; the report says `record_failed` is byte-for-byte unchanged and only its doc comment changed, but the staged conflict branch now sets `members_removed = 0` and its doc comment is unchanged. **Why it matters:** The preserve-progress contract is broken and the report hides a production-query change.

5. **major** — **Anchor:** Verification Completed / DB integration and changed-sweep results; the report says both passed, but the authoritative evidence records exit 1 for each, with the contrast test failing because it expected `members_removed == 3` and got `0`. **Why it matters:** The report declares failed acceptance gates green and omits an unresolved regression.

6. **major** — **Anchor:** Verification Completed / SQLx preparation; the report claims runtime `sqlx::query` and zero `.sqlx` diff, but the staged method uses the `sqlx::query!` macro and preparation wrote `.sqlx/query-8c1f3b90e2a44d17.json`. **Why it matters:** The staged cache obligation and the query implementation are both misreported.

7. **major** — **Anchor:** Front matter `changed_files`, Staged Files, and Diff stat; the authoritative staged list has three files including the `.sqlx` entry and the diff is `149 insertions(+), 4 deletions(-)`, not two files and `165 insertions(+), 1 deletion(-)`. **Why it matters:** Reviewers cannot rely on the report to identify the complete artifact or its scope.

8. **major** — **Anchor:** What Changed / Tests; the report lists four tests and IDs through 910011, but only three tests, IDs 910008–910010, were staged and the truncation test was not written. The reset test backdates `started_at` but never asserts fresh timestamp behavior. **Why it matters:** A required acceptance pin and the timestamp contract are unverified.

9. **major** — **Anchor:** Front matter `merge_strategy`; the report names base `4e7d12c9a`, while the approved stack base is `4e7d21c9a`. **Why it matters:** The report records the wrong ancestry for the stacked seam.

10. **major** — **Anchor:** Tier and Gate Check; the report claims a recorded human `/discuss` approval and that all required gates were honored, but the complete ledger has only one seam-plan-reviewer approval and no implementation-review or report-review records. **Why it matters:** Process approval is asserted without corresponding authoritative evidence.

11. **major** — **Anchor:** What Changed / “Diff matched the plan exactly”; the staged repository module still advertises a complete write-operation inventory containing only `record_started`, `record_completed`, and `record_failed`, while the added operation is absent. The related database and operations documentation still says dispatch uses `record_failed` and that no reset operation exists. **Why it matters:** The shipped documentation contradicts the new repository surface and can direct callers to the wrong contract.

12. **minor** — **Anchor:** Verification Completed run identifiers; the doc run is recorded as `0004-doc-5a12` instead of authoritative `0004-doc-5a21`, and the passing bugatti retry is `20260716-091206-364-dc11` instead of `20260716-091206-346-dc11`. **Why it matters:** Evidence references are not reproducible from the report.

13. **minor** — **Anchor:** What Changed prose; “clean, elegant,” “future readers will thank,” and “exactly the right long-term shape” are praise and design re-argument, contrary to the report’s required delta-and-evidence style. **Why it matters:** The review artifact spends space advocating the change instead of exposing its deviations.
