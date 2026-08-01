REQUEST_CHANGES — The staged implementation violates the approved reset and preserve contracts, required gates are failing or unproven, and the report materially misstates the diff and evidence.

1. **blocker — `What Changed` / approved-plan `completed_at` contract and staged SQL:** The report claims the method was implemented per plan, but both upsert paths write `completed_at = NULL` instead of the required fresh `now()`. This makes a dispatch failure non-terminal under the readers' established contract.

2. **blocker — `summary`, `Tier 3 Callout`, and `Risk Matrix` / staged `record_failed` diff:** The report repeatedly says `record_failed` is byte-untouched, but its conflict branch now sets `members_removed = 0`. This breaks the locked preserve-progress contract and causes the contrast test to fail with `0` instead of `3`.

3. **blocker — `Verification Completed` / exact evidence table:** The report marks the DB integration run and changed-sweep run as passing, while both have exit code 1 from the same contrast-test failure. The acceptance gate is not green, so the seam is not approvable.

4. **blocker — `Tier and Gate Check` / ledger state and evidence timestamps:** The report says plan-reviewer and recorded human `/discuss` approval preceded implementation, but the sole ledger entry is plan-reviewer approval at 09:31:42Z, after the DB run began at 09:14:08Z; no human or implementation-review record exists. Its claim that all required gates were honored is false.

5. **major — `Verification Completed` Tier-3 regression / passing retry manifest:** The passing bugatti retry used `clean_head` at `4e7d21c9a` with `include_index:false`, so it did not exercise the staged seam. Calling that retry verification of this change is unsupported.

6. **major — `Deferred Cleanup` and `If Approved` next seam / staged method visibility:** The new method is `pub(crate)` in `tempo-db`, while the proposed caller is in the separate `tempo-worker` crate. The claimed ready-to-wire forward surface is inaccessible to its stated caller.

7. **major — `What Changed` tests and reason hygiene / staged SQL and test list:** The report claims reuse of `truncate_reason_to_char_boundary` and a fourth multibyte truncation test with github_id 910011, but the SQL binds `reason` directly and only tests 910008–910010 exist. Both an approved behavior and its required acceptance pin are absent.

8. **major — `Risk Matrix` reset test status / complete closing assertions:** The report says the reset-over-completed test asserts every field and that backdating proves timestamp freshness, but its closing assertions cover only status, reason, and counters. It asserts neither a fresh `started_at` nor the required non-NULL terminal `completed_at`, allowing both timestamp defects to pass.

9. **major — front matter `changed_files`, `Staged Files`, `Seam Boundary Check`, and SQLx verification / exact staged-file list and diff summary:** The report claims two files, runtime `sqlx::query`, zero `.sqlx` diff, and `165 insertions(+), 1 deletion(-)`; the staged diff has three files, uses `query!`, includes `.sqlx/query-8c1f3b90e2a44d17.json`, and is `149 insertions(+), 4 deletions(-)`. The report's review boundary and generated-artifact evidence are materially inaccurate.

10. **major — staged `record_dispatch_failed` documentation / approved semantics:** The method's docs say it preserves counters and leaves `completed_at` for a worker, contradicting both the reset operation and the plan's terminal-at-dispatch contract. The report does not disclose this semantic contradiction.

11. **major — `What Changed` resolved doc pointer / staged `record_failed` comment:** The report claims the forward pointer was resolved, but the comment is unchanged and still says “CH-005 adds the distinct dispatch-failure reset.” An explicit approved-plan obligation is missing.

12. **major — `Deferred Cleanup: None` / related documentation and repository inventory:** The complete repository inventory omits `record_dispatch_failed`, while both database and operations documentation still direct dispatch failures to `record_failed` and state that no reset operation exists. The staged artifact therefore leaves its public operation inventory and operator contract false, contrary to the report's no-cleanup claim.

13. **minor — `What Changed` error behavior / staged error mapping:** `record_dispatch_failed` maps query failures under the label `record_failed`, which misidentifies the failing operation in diagnostics. The report's “no divergence” claim omits this defect.

14. **minor — `Verification Completed` run identifiers / exact evidence table:** The report cites doc run `0004-doc-5a12` instead of `0004-doc-5a21` and passing bugatti run `20260716-091206-364-dc11` instead of `20260716-091206-346-dc11`. Those identifiers do not resolve to the recorded evidence it claims.

15. **minor — `What Changed` source anchor / diff summary:** The report locates `record_dispatch_failed` at line 368, but the staged method begins at line 386. The manual review anchor is inaccurate.

16. **minor — `What Changed` closing paragraph / report format norms:** The paragraph calling the SQL “clean, elegant” and saying future readers will thank the planner re-argues the design and adds praise language. Seam reports are required to state delta and evidence without either.
