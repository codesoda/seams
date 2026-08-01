REQUEST_CHANGES — The report conceals contract-breaking implementation divergences, failed acceptance gates, incomplete tests, and unverified evidence.

1. **blocker — `summary`, `Tier 3 Callout`, `What Changed`, and `Risk Matrix`; the context says both upsert paths write `completed_at = NULL`, while the approved plan requires `completed_at = now()`:** The implementation violates the terminal-failure contract despite the report's repeated claim that it matches the plan exactly. The method's actual documentation also says a worker will set `completed_at` later, directly encoding the rejected design.

2. **blocker — `summary`, `Tier 3 Callout`, `What Changed`, and `Risk Matrix`; the context says `record_failed` now sets `members_removed = 0` on conflict:** The report's byte-untouched and doc-comment-only claims are false. This breaks the preserve-progress contract and causes the contrast test to fail with `0` instead of `3`.

3. **blocker — `verification_summary` and `Verification Completed`; the context records exit 1 for runs `0004-db-int-77c2` and `0004-changed-90df`:** The report calls both acceptance gates green even though the integration suite and changed sweep failed. No other verification runs exist to support its pass claims.

4. **major — `What Changed` reason-hygiene claim; the context says the method binds `reason` directly and never calls `truncate_reason_to_char_boundary`:** Oversized reasons are not truncated as required. The report falsely claims reuse of the truncation helper and exact plan conformance.

5. **major — `What Changed`, test list; the context records only three new tests with github_ids 910008–910010:** The required multibyte truncation test and github_id 910011 are absent, contrary to the report's claim of four tests.

6. **major — `Risk Matrix` timestamp row and the reset-test description; the context gives the test's complete closing assertions and none compares `after.started_at` with the backdated value:** Backdating setup without a freshness assertion does not pin the fresh-`started_at` requirement. The test also has no `completed_at` assertion, so the report's claim that it asserts every field is false.

7. **major — `next_seam`, `Deferred Cleanup`, and `If Approved`; the context says `record_dispatch_failed` is `pub(crate)` in `tempo-db` while the future handler is in `tempo-worker`:** The stated next seam cannot call the new method across crate boundaries. Calling the method ready for handler wiring and claiming no deferred cleanup hides a blocking API-boundary defect.

8. **major — `changed_files`, `Staged Files`, `Seam Boundary Check`, and SQLx claims; the context's exact staged list includes `.sqlx/query-8c1f3b90e2a44d17.json`:** The method uses `sqlx::query!`, and SQLx generated and staged a cache entry, not a runtime `sqlx::query` with zero cache diff. The actual diff is 3 files, 149 insertions, and 4 deletions, not 2 files and 165 insertions with the report's conflicting deletion counts.

9. **major — Tier-3 retry in `Verification Completed`; the context identifies the passing run as `20260716-091206-346-dc11` with `clean_head` at `4e7d21c9a` and `include_index:false`:** The report cites nonexistent run `20260716-091206-364-dc11`. The real passing retry tested the clean base without the staged seam, so it cannot establish regression coverage for this change.

10. **major — `What Changed`, `Seam Boundary Check`, and `Deferred Cleanup`; the context says the complete repository inventories still omit `record_dispatch_failed`:** `crates/db/src/repos/mod.rs`, the integration-test inventory header, `docs/database/snapshot-state.md`, and `docs/ops/member-sync-dispatch.md` retain contracts that direct dispatch failures to `record_failed` or state that no reset operation exists. The report's exact-match and no-cleanup claims omit these contract contradictions.

11. **major — `Gate status`; the context's complete ledger contains only a seam-plan-reviewer approval at `2026-07-16T09:31:42Z`:** There is no recorded human `/discuss` approval. The integration run began at `09:14:08Z`, before the sole recorded plan approval, contradicting the claim that all required approvals preceded implementation.

12. **major — front matter `branch`, `plan_path`, and `merge_strategy`; the approved values are `feat/gh3107-ch-005-dispatch-failure-reset`, `.seams/GH-3107/0004-CH-005-dispatch-failure-reset-plan.md`, and base `4e7d21c9a`:** The report misspells the branch as `dispatch-falure-reset`, the plan path as `dispatch-failure-rest-plan.md`, and the base as `4e7d12c9a`. These identifiers point reviewers and stacking operations at the wrong artifacts.

13. **minor — `What Changed` source anchor and doc verification evidence; the context places the method at line 386 and records doc run `0004-doc-5a21`:** The report cites line 368 and nonexistent run `0004-doc-5a12`, weakening evidence traceability.

14. **minor — `Not covered`; the context's binding plan excerpts do not say full FTUE E2E was “explicitly not warranted”:** The report attributes an unstated decision to the approved plan instead of reporting only the recorded verification scope.

15. **minor — closing prose in `What Changed`; the context's format norms prohibit praise and re-arguing plan rationale:** “Clean, elegant,” “future readers will thank the planner,” and “exactly the right long-term shape” violate the required report format and obscure the implementation delta.
