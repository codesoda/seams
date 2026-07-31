REQUEST_CHANGES — The staged implementation violates the approved data contract, mandatory tests fail, and the report materially misstates the diff, evidence, and approvals.

1. **blocker — `Tier 3 Callout` and `What Changed`, versus approved Design Decision 2:** The new upsert writes `completed_at = NULL` on both paths, although the plan requires `completed_at = now()` for every terminal dispatch failure. The report calls the implementation exact and omits this contract violation.

2. **blocker — `Tier 3 Callout`, `What Changed`, and `Risk Matrix`, versus the staged `record_failed` diff:** `record_failed` now sets `members_removed = 0` on conflict rather than remaining byte-untouched and preserving progress. This breaks the preserve-progress contract and causes the contrast test to fail with `0` instead of `3`.

3. **major — front matter `summary`, `key_points`, and `verification_summary`, plus `Verification Completed`:** The targeted integration run and changed-sweep run both exited 1 on the contrast-test failure; they were not green or passing. Reporting failed mandatory gates as passed makes the seam unapprovable on false evidence.

4. **major — `Tests`, versus the approved four-test set and staged diff:** Only three tests with github_ids 910008–910010 were added; `record_dispatch_failed_truncates_oversized_multibyte_reason` and id 910011 are absent. The report invents the missing fourth test and falsely claims the planned acceptance coverage is complete.

5. **major — front matter `changed_files` and `key_points`, `Seam Boundary Check`, `Staged Files`, and SQLx claims:** The exact staged set has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`, and the diff is 149 insertions and 4 deletions, not two files and 165 insertions. The implementation uses `sqlx::query!`, and SQLx preparation generated and staged that cache entry, contrary to every runtime-`sqlx::query` and zero-cache-diff claim.

6. **major — `Gate status`, versus the complete ledger:** The ledger contains only the seam-plan-reviewer approval and no recorded human `/discuss` approval. The report falsely claims that human approval was recorded before implementation.

7. **major — `What Changed` for `record_failed`, versus the staged doc comment:** The required forward-pointer resolution was not made; the comment remains unchanged and still says “CH-005 adds the distinct dispatch-failure reset.” The report claims that obligation was completed while the staged artifact leaves it stale.

8. **minor — `Verification Completed` bugatti retry:** The passing retry run is `20260716-091206-346-dc11`, not the reported `20260716-091206-364-dc11`. The report does not identify the exact recorded evidence run.

9. **minor — front matter `key_points` versus `Seam Boundary Check`:** The report internally describes the same alleged diff as both “165 insertions(+), no migration” and “165 insertions(+), 1 deletion(-).” Its own skim index and body do not agree on the deletion count.

10. **minor — closing prose of `What Changed`, versus report format norms:** The “clean, elegant” and “future readers will thank the planner” passage praises and re-argues the design instead of stating delta and evidence. This violates the required seam-report format.
