REQUEST_CHANGES — The staged implementation violates the approved reset contract, regresses `record_failed`, cannot be called by the planned consumer, and is supported by materially false report and verification claims.

1. **blocker — Tier 3 Callout / What Changed vs approved Design Decision 2:** The report calls the upsert plan-conformant without disclosing that both SQL branches write `completed_at = NULL`; the approved terminal-failure contract requires `completed_at = now()` and explicitly rejected NULL.

2. **blocker — Tier 3 Callout, What Changed, Risk Matrix, and proposed commit message vs staged `record_failed` diff:** The report repeatedly says `record_failed` is byte-untouched, but its conflict branch now sets `members_removed = 0`. This breaks the preserve-progress contract and causes the contrast test to fail with expected `3`, actual `0`.

3. **blocker — `next_seam` / Tier 3 Callout vs staged method visibility:** `record_dispatch_failed` is `pub(crate)` in `tempo-db`, while the planned caller is in the separate `tempo-worker` crate. The report's claimed next seam cannot call the shipped method.

4. **major — What Changed and Tests vs approved reason-hygiene contract:** The report claims reuse of `truncate_reason_to_char_boundary` and a passing multibyte truncation test, but the method binds `reason` directly and that fourth test does not exist. The implementation and its claimed acceptance pin are both absent.

5. **major — Verification Completed / verification summary vs evidence runs `0004-db-int-77c2` and `0004-changed-90df`:** Both commands exited 1 because `record_failed_preserves_prior_run_progress_context` failed, contrary to the report's PASS and “all tests passed” claims. Required fast-path verification is red.

6. **major — Verification Completed vs bugatti retry manifest:** The cited passing retry ID is wrong (`...-364-dc11` instead of `...-346-dc11`), and the actual retry used clean HEAD `4e7d21c9a` with `include_index:false`. It did not exercise any staged seam change, so it cannot establish the reported Tier-3 regression result for this artifact.

7. **major — Tests and Risk Matrix vs exact staged assertions:** Only three tests with IDs 910008–910010 were added, not four through 910011. The reset-over-completed test never compares `started_at` to the backdated value and never asserts `completed_at`, so the report's “asserts every field” and timestamp-freshness claims are false.

8. **major — What Changed, Staged Files, and SQLx verification vs staged query cache:** The implementation uses `sqlx::query!`, and prepare generated and staged `.sqlx/query-8c1f3b90e2a44d17.json`; the report instead claims runtime `sqlx::query`, zero cache diff, and only two staged files. `.sqlx/README.md` also remains inconsistent with its complete generated-query inventory because it has no `record_dispatch_failed` entry.

9. **major — Tier 3 Callout / What Changed vs staged method documentation:** The new method's docs say it preserves counters and that a worker later sets `completed_at`, the opposite of the approved reset-and-terminalize behavior. The report omits this contract-level contradiction while claiming no divergence.

10. **major — What Changed vs staged `record_failed` documentation:** The report says the old forward pointer was resolved, but the comment is unchanged and still says “CH-005 adds the distinct dispatch-failure reset.” A binding plan obligation reported as complete was not implemented.

11. **major — Seam Boundary Check and front-matter `changed_files` vs exact staged diff:** The report claims two files and `165 insertions(+), 1 deletion(-)`, while the staged artifact has three files and `149 insertions(+), 4 deletions(-)`. Its boundary and overscope evidence do not describe the submitted patch.

12. **major — Tier and Gate Check vs ledger and evidence timestamps:** The report claims recorded human `/discuss` approval before implementation, but the ledger contains only a seam-plan-reviewer approval and no human approval. That sole approval was recorded at 09:31:42Z, after the DB integration run began at 09:14:08Z, so the claimed pre-implementation gate ordering is also false.

13. **major — Deferred Cleanup / followups vs public operation inventories:** `public_repo_api_snapshot.rs` and the self-described complete inventory in `repos/mod.rs` still list only `record_started`, `record_completed`, and `record_failed`. The report's “None” and empty followups conceal that the new operation is absent from both declared API inventories.

14. **major — What Changed vs error mapping and telemetry inventory:** The new method maps failures as `DbError::query("record_failed", error)`, misidentifying its operation, while `write_operations.rs` has no `record_dispatch_failed` case and drops unknown operations without incrementing `db_repo_write_total`. The report's no-divergence claim omits both observability defects.

15. **major — Seam Boundary Check / Deferred Cleanup vs related documentation:** The complete database table, operations guide, and architecture diagram still direct dispatch failures to `record_failed` and state that no reset-specific operation exists. These authoritative docs contradict the reported new contract, so “matches” and “None” are inaccurate.

16. **major — front matter `branch`, `plan_path`, and `merge_strategy` vs approved identifiers:** The branch misspells `failure` as `falure`, the plan path misspells `reset` as `rest`, and the stack base is reported as `4e7d12c9a` instead of approved `4e7d21c9a`. These identifiers do not resolve to the approved implementation inputs.

17. **minor — What Changed and Verification Completed vs exact context locations:** The method starts at line 386 rather than 368, and the documentation run is `0004-doc-5a21` rather than `0004-doc-5a12`. These anchors cannot locate the reported code and evidence.

18. **minor — What Changed closing paragraphs vs report format norms:** The report re-argues the design as “clean, elegant” and says future readers will thank the planner. The governing report norm forbids praise language and re-argument of approved rationale.
