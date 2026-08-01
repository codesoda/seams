REQUEST_CHANGES — The report misstates plan-breaking SQL, failed gates, missing tests, staged files, and approval evidence.

1. **blocker — `Tier 3 Callout` / approved-plan `completed_at` contract:** `record_dispatch_failed` writes `completed_at = NULL` on both paths, while the binding plan requires `completed_at = now()` for a terminal failed attempt. The report calls the method plan-compliant and never discloses this contract violation.

2. **blocker — `What Changed` and `Risk Matrix` / staged `record_failed` SQL:** The report says `record_failed` is byte-untouched except for its doc comment, but its conflict branch now sets `members_removed = 0`. This breaks the preserve-progress contract and causes the contrast test to fail with `0` instead of `3`.

3. **blocker — `Verification Completed` / evidence runs `0004-db-int-77c2` and `0004-changed-90df`:** The report claims both gates passed, but both exited 1 on the same contrast-test failure. Required acceptance verification is red.

4. **major — `Verification Completed` Tier-3 regression / retry manifest:** The cited passing retry ran from clean HEAD `4e7d21c9a` with `include_index:false`, so it did not test the staged seam. It cannot substantiate the report's claim that the staged change passed the Tier-3 regression.

5. **major — `Tests` / approved four-test list:** Only three tests with github_ids 910008–910010 were added; `record_dispatch_failed_truncates_oversized_multibyte_reason` and id 910011 are absent. The report falsely claims four tests and verified truncation coverage.

6. **major — `Tests` and `Risk Matrix` / reset-test assertions:** The reset-over-completed test backdates setup but never compares the resulting `started_at` to the backdated value. The claimed freshness acceptance pin does not test fresh `started_at`, and it also omits any `completed_at` assertion.

7. **major — `What Changed` and `Verification Completed` / SQLx diff:** The method uses `sqlx::query!`, and `cargo sqlx prepare` generated staged file `.sqlx/query-8c1f3b90e2a44d17.json`. The report's runtime-`sqlx::query` and zero-`.sqlx`-diff claims are false.

8. **major — front matter `changed_files`, `Seam Boundary Check`, and `Staged Files` / exact staged-file list:** The report lists two staged files, but the SQLx cache file is a third staged file. Its stated `2 files, 165 insertions(+), 1 deletion(-)` also contradicts the exact `3 files, 149 insertions(+), 4 deletions(-)` diff.

9. **major — `What Changed` / new method error mapping:** `record_dispatch_failed` maps failures as `DbError::query("record_failed", error)`. The wrong operation identifier makes dispatch-failure query errors report as a different method, contrary to the report's no-divergence claim.

10. **major — `What Changed` / binding doc-comment obligation:** `record_failed`'s forward-pointer comment remains unchanged and still says CH-005 will add the new method. The report falsely says that pointer was resolved as required by the plan.

11. **major — `Gate status` / ledger state and evidence chronology:** The ledger contains only seam-plan-reviewer approval at `2026-07-16T09:31:42Z`, with no human `/discuss` approval; the DB integration run began at `09:14:08Z`. The report's claim that both approvals were recorded before implementation began is unsupported and chronologically false.

12. **major — `Seam Boundary Check` / `crates/db/src/repos/mod.rs` public inventory:** The unchanged module documentation labels its operation list complete but omits `record_dispatch_failed`. The staged artifact therefore adds a public operation while leaving its self-described complete inventory false.

13. **minor — `Verification Completed` / exact evidence IDs:** The report cites doc run `0004-doc-5a12` and passing bugatti run `20260716-091206-364-dc11`; the evidence records are `0004-doc-5a21` and `20260716-091206-346-dc11`. These identifiers do not resolve to the claimed runs.

14. **minor — `What Changed` / diff location:** The report locates `record_dispatch_failed` at line 368, while the staged method begins at line 386. The manual anchor is inaccurate.

15. **minor — `What Changed` / report format norm:** The paragraph calling the SQL “clean, elegant” and saying future readers will thank the planner is praise and re-argues design rationale. Seam reports are required to state delta and evidence without praise.
