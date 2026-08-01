REQUEST_CHANGES — The report misstates the staged diff, implementation contract, test coverage, verification results, and approval state.

1. **blocker** — **Tier 3 Callout / What Changed (repo write semantics):** The report claims `record_dispatch_failed` zeroes counters and takes a fresh `started_at` exactly per plan, but the context says the approved contract also requires `completed_at = now()` and truncated failure reasons, while the actual method preserves counters, writes `completed_at = NULL`, and binds the reason directly without truncation. **Why it matters:** The implemented operation does not satisfy the dispatch-failure reset contract, and the report hides those deviations.

2. **blocker** — **What Changed (`record_failed`) / Risk Matrix:** The report says `record_failed` received a doc-only edit and its SQL is byte-for-byte unchanged, but the staged diff adds `members_removed = 0` to its conflict update; the required contrast test fails with expected `3`, got `0`. **Why it matters:** The existing preserve-progress contract is broken and the report's central non-scope claim is false.

3. **blocker** — **Verification Completed / verification_summary:** The report says the integration suite, changed-sweep, and SQLx preparation all passed, but the context records the integration run and changed-sweep at exit 1 and SQLx preparation writing a staged cache entry. **Why it matters:** Required verification is failing, so the report cannot support approval.

4. **major** — **Tests / Risk Matrix:** The report claims four tests with IDs 910008–910011 and says the reset test pins every field, but only 910008–910010 exist, the multibyte truncation test is absent, and the reset test never compares the post-write `started_at` (or `completed_at`) with the expected value. **Why it matters:** Required reason, freshness, and terminal-state behavior is untested despite being reported as covered.

5. **major** — **Tier 3 Callout / next_seam:** The actual method is `pub(crate)`, while the handler identified for the next seam is in the separate `tempo-worker` crate and cannot call it. **Why it matters:** The proposed next handler-wiring seam is not callable through the implemented API.

6. **major** — **front matter `changed_files` / Staged Files / What Changed:** The report lists two files and describes runtime `sqlx::query` with no cache entry, but the exact staged list includes `.sqlx/query-8c1f3b90e2a44d17.json`, the method uses `sqlx::query!`, and the actual diff is three files with 149 insertions and 4 deletions. **Why it matters:** The artifact inventory, diff summary, and SQLx claims are inaccurate.

7. **major** — **Tier and Gate Check:** The report claims a recorded human `/discuss` approval before implementation, but the complete ledger has only one seam-plan-reviewer approval and no human, implementation-review, or report-review record. **Why it matters:** A required approval gate is asserted without evidence.

8. **major** — **front matter `branch` / `merge_strategy`:** The report uses `feat/gh3107-ch-005-dispatch-falure-reset` and base `4e7d12c9a`, while the authoritative branch is `feat/gh3107-ch-005-dispatch-failure-reset` and the approved stack base is `4e7d21c9a`. **Why it matters:** The reported branch identity and ancestry are not reproducible.

9. **major** — **What Changed / Seam Boundary Check:** The report says the `record_failed` forward-pointer comment was resolved, but the context says that comment is unchanged; `crates/db/src/repos/mod.rs` also remains unchanged even though its claimed complete operation inventory omits the new method. **Why it matters:** The plan's documentation delta was not delivered and the repository's self-described API inventory is stale.

10. **major** — **followups / Deferred Cleanup:** The report declares no follow-up, while the related documentation still says dispatch failures use `record_failed` and that no reset-specific repository operation exists. **Why it matters:** The added operation leaves documented write behavior inconsistent without being surfaced as an obligation or risk.

11. **minor** — **Verification Completed:** The report identifies the doc run as `0004-doc-5a12` instead of the recorded `0004-doc-5a21`, and the passing bugatti retry as `20260716-091206-364-dc11` instead of `20260716-091206-346-dc11`. **Why it matters:** Evidence identifiers cannot be traced exactly to the authoritative runs.

12. **minor** — **What Changed location:** The report anchors `record_dispatch_failed` at line 368, but the staged method begins at line 386. **Why it matters:** The manual review pointer is inaccurate.

13. **minor** — **What Changed prose:** The report calls the SQL “clean” and “elegant,” says future readers will thank the planner, and re-argues the design rationale. **Why it matters:** The report violates the required terse delta-and-evidence format by including praise and rationale instead of checkable review facts.
