REQUEST_CHANGES — The report asserts a plan-conformant, fully verified seam, but the staged implementation violates core dispatch-failure semantics, regresses `record_failed`, and lacks valid gate evidence.

1. **blocker — `summary`, `Tier 3 Callout`, `Risk Matrix`, and `Verification Completed`:** The context records both DB integration and changed-sweep exits as 1 because the staged `record_failed` SQL now zeroes `members_removed`, contrary to the plan's byte-untouched requirement. The report calls both runs passing and the SQL unchanged, concealing a demonstrated preserve-progress regression.

2. **blocker — `Tier 3 Callout` / `What Changed` against approved Design Decision 2:** The staged `record_dispatch_failed` writes `completed_at = NULL` on insert and conflict, while the approved terminal-failure contract requires `completed_at = now()`. The report omits this divergence and falsely characterizes the method as implemented exactly per plan.

3. **major — `Tier and Gate Check` against ledger state:** The complete ledger has only a seam-plan-reviewer approval at 09:31:42Z and no human `/discuss` approval, while the DB integration run began at 09:14:08Z. The claim that both approvals preceded implementation is false.

4. **major — `Verification Completed` Tier-3 regression:** The passing bugatti manifest is `clean_head` at `4e7d21c9a` with `include_index:false`, so it tested the base commit rather than the staged seam. It cannot substantiate the report's Tier-3 gate claim for this implementation.

5. **major — `What Changed` reason hygiene:** The staged method binds `reason` directly and never calls `truncate_reason_to_char_boundary`, contrary to the report and approved truncation contract. The claimed multibyte truncation test is also absent, leaving both implementation and acceptance coverage missing.

6. **major — `What Changed > Tests` and `Risk Matrix`:** Only three tests with github_ids 910008–910010 were added, not four with 910008–910011. The reset-over-completed test asserts only status, reason, and counters; it never asserts fresh `started_at` or terminal `completed_at`, so the claim that it pins every field is false.

7. **major — `next_seam`, `Seam Boundary Check`, and `Deferred Cleanup`:** The staged method is `pub(crate)` in `tempo-db`, but the stated next caller is in the separate `tempo-worker` crate. The promised handler wiring cannot call this API as reported.

8. **major — `Tier 3 Callout` / `What Changed` documentation claims:** The new method's own docs say it preserves counters and that a worker later sets `completed_at`, contradicting both its reset SQL and the approved terminal-at-dispatch contract. `record_failed`'s forward-pointer doc is unchanged despite the report claiming it was resolved.

9. **major — `Deferred Cleanup: None` against related documentation:** The unchanged complete inventory in `crates/db/src/repos/mod.rs` omits `record_dispatch_failed`, while both database and operations docs still direct dispatch failures to `record_failed` and state that no reset operation exists. These exact contract contradictions are neither staged nor disclosed.

10. **major — `changed_files`, `Staged Files`, `Seam Boundary Check`, and SQLx verification:** The exact staged set has three files, including `.sqlx/query-8c1f3b90e2a44d17.json`, because the method uses `sqlx::query!`; the report claims two files, runtime `sqlx::query`, and zero cache diff. The actual stat is 149 insertions and 4 deletions, not either the key point's “165 insertions, no deletion” or the body's “165 insertions, 1 deletion.”

11. **major — front matter `branch`, `plan_path`, and `merge_strategy`:** The report gives `feat/gh3107-ch-005-dispatch-falure-reset`, `.seams/GH-3107/0004-CH-005-dispatch-failure-rest-plan.md`, and base `4e7d12c9a`; the approved values are `feat/gh3107-ch-005-dispatch-failure-reset`, `.seams/GH-3107/0004-CH-005-dispatch-failure-reset-plan.md`, and `4e7d21c9a`. These identifiers do not resolve to the approved implementation contract.

12. **minor — `Verification Completed` run identifiers:** The report cites doc run `0004-doc-5a12` and passing bugatti run `20260716-091206-364-dc11`; the evidence records `0004-doc-5a21` and `20260716-091206-346-dc11`. The stated evidence is not traceable by its reported IDs.

13. **minor — `What Changed` source anchor:** The report locates `record_dispatch_failed` at line 368, while the staged method begins at line 386. The manual review anchor is inaccurate.

14. **minor — `What Changed` omitted diagnostic defect:** The new method maps failures with `DbError::query("record_failed", error)` rather than its own operation name. The report's “no divergence” claim hides a wrong diagnostic identifier.

15. **minor — `What Changed` closing paragraph against format norms:** “Clean, elegant,” “future readers will thank the planner,” and “exactly the right long-term shape” are praise and re-argument of plan rationale. The report norm requires a delta-and-evidence account without either.
