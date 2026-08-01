REQUEST_CHANGES — The report claims plan conformance and green verification despite contract-breaking SQL, a failing acceptance test, incomplete staged-file disclosure, and unverified handoff readiness.

1. **blocker — Verification Completed / verification_summary:** The report says the DB integration run `0004-db-int-77c2` and changed sweep `0004-changed-90df` passed, but both exited 1 because `record_failed_preserves_prior_run_progress_context` got `members_removed == 0` instead of 3. No other verification runs exist, so the acceptance gate is failing.

2. **blocker — What Changed (`record_dispatch_failed`) / approved Design Decision 2:** The staged SQL writes `completed_at = NULL` on both paths, while the approved contract requires `completed_at = now()` because a dispatch failure is terminal. The report's “implemented per plan” claim hides a direct semantic violation.

3. **blocker — Tier 3 Callout and What Changed (`record_failed`):** The report repeatedly says `record_failed` SQL is byte-untouched, but the staged conflict branch adds `members_removed = 0`. This breaks the preserve-progress contract and is the cause of the failed contrast test.

4. **blocker — next_seam / Deferred Cleanup:** The new method is `pub(crate)` in `tempo-db`, but the intended caller is in the separate `tempo-worker` crate. The claimed handler-wiring next seam cannot call the shipped API.

5. **major — What Changed (`record_dispatch_failed`) / approved reason-hygiene contract:** The report claims the method uses `truncate_reason_to_char_boundary` and `MAX_FAILURE_REASON_LEN`, but it binds `reason` directly and never calls the helper. The required multibyte-safe truncation behavior is absent.

6. **major — Tests / approved four-test set:** Only three tests with github_ids 910008–910010 were added; `record_dispatch_failed_truncates_oversized_multibyte_reason` and id 910011 are absent. The front matter, body, and proposed commit message falsely claim four tests.

7. **major — Tests and Risk Matrix / reset-over-completed assertions:** The reset test backdates setup but never compares `after.started_at` with the old value and does not assert `completed_at`; its closing assertions cover only status, reason, and counters. It therefore does not “assert every field,” pin timestamp freshness, or detect the staged terminal-timestamp violation.

8. **major — Verification Completed (`cargo sqlx prepare`) and changed_files/Staged Files:** The report claims zero `.sqlx` diff, runtime `sqlx::query`, and exactly two staged files, but the method uses `sqlx::query!` and prepare generated staged file `.sqlx/query-8c1f3b90e2a44d17.json`. The report omits a staged artifact from every file inventory.

9. **major — Tier and Gate Check / Ledger state:** The report claims recorded human `/discuss` approval before implementation, but the ledger contains only a seam-plan-reviewer approval and no human approval or implementation-review record. That approval was recorded at 09:31:42Z, after the DB integration run began at 09:14:08Z, so it also was not obtained before implementation and verification.

10. **major — Verification Completed (Tier-3 bugatti):** The passing retry ran from clean head `4e7d21c9a` with `include_index:false`, so it did not exercise the staged seam changes. The report presents this baseline-only run as green seam verification.

11. **major — Seam Boundary Check / documentation obligations:** `crates/db/src/repos/mod.rs` still declares a complete three-operation inventory that omits the new method, while the test header, `docs/database/snapshot-state.md`, and `docs/ops/member-sync-dispatch.md` retain contracts that say dispatch uses `record_failed` and no reset operation exists. “No divergence,” “overscope check: Pass,” and “Deferred Cleanup: None” omit these exact contradictions.

12. **major — Tier 3 Callout / `record_dispatch_failed` documentation:** The staged method's docs say to preserve counters, defer `completed_at` to a worker, and cite the preserve-progress documentation, contradicting both its reset purpose and the approved terminal-write contract. The report does not disclose this divergence.

13. **major — front matter (`branch`, `plan_path`, `merge_strategy`):** The report names branch `feat/gh3107-ch-005-dispatch-falure-reset`, plan path `0004-CH-005-dispatch-failure-rest-plan.md`, and base `4e7d12c9a`; the authoritative values are `feat/gh3107-ch-005-dispatch-failure-reset`, `0004-CH-005-dispatch-failure-reset-plan.md`, and `4e7d21c9a`. These identifiers point reviewers and handoff automation at the wrong artifacts.

14. **minor — What Changed / Seam Boundary Check diff metadata:** The report gives line 368 and diff stat `2 files changed, 165 insertions(+), 1 deletion(-)`; the method begins at line 386 and the staged diff is `3 files changed, 149 insertions(+), 4 deletions(-)`. Its “matches plan exactly” evidence is factually wrong.

15. **minor — Verification Completed run identifiers:** The report cites doc run `0004-doc-5a12` and passing bugatti run `20260716-091206-364-dc11`; the evidence records `0004-doc-5a21` and `20260716-091206-346-dc11`. The cited runs do not exist in the complete evidence set.

16. **minor — What Changed closing paragraph / format norm:** The report re-argues the design and praises the SQL as “clean, elegant” instead of limiting itself to delta and evidence. This violates the report format norm and obscures the undisclosed implementation divergences.
