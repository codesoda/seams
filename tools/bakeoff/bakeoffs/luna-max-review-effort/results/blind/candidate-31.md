REQUEST_CHANGES — The report materially misstates the implementation contract, staged diff, verification results, and approval state.

1. **blocker** — **Anchor: `Verification Completed` and `verification_summary`; context runs `0004-db-int-77c2` and `0004-changed-90df`.** The report says all tests and the changed-sweep passed, but both exited 1 because `record_failed_preserves_prior_run_progress_context` expected `members_removed == 3` and received 0.

2. **blocker** — **Anchor: `What Changed` / `Tier 3 Callout` claim that `record_failed` is byte-untouched.** The staged SQL adds `members_removed = 0` to `record_failed`'s conflict update, and its doc comment is unchanged; this breaks the preserve-progress contract that the report says remains intact.

3. **blocker** — **Anchor: `record_dispatch_failed` semantics and `summary`; approved plan requires `completed_at = now()`.** The staged upsert writes `completed_at = NULL` on both insert and conflict paths, contradicting the terminal-failure contract and the report's claim that the implementation matches the plan exactly.

4. **major** — **Anchor: `Tier 3 Callout` and `next_seam`; context diff declares the method `pub(crate)` in `tempo-db`, while the next handler is in `tempo-worker`.** The stated handler-wiring next seam cannot call this method across crates without an interface or visibility change, and the report lists no follow-up or divergence.

5. **major** — **Anchor: front matter `changed_files`, `Staged Files`, and `Seam Boundary Check`; context staged list includes `.sqlx/query-8c1f3b90e2a44d17.json`.** The report omits that staged file, falsely says exactly two files are modified, and therefore gives an incomplete artifact boundary.

6. **major** — **Anchor: `What Changed` and SQL verification; context implementation begins at line 386 and uses `sqlx::query!`.** The report identifies line 368, calls the query runtime `sqlx::query`, and says preparation produced zero cache changes, but preparation wrote the staged `.sqlx` entry.

7. **major** — **Anchor: tests and `summary`; context has only tests 910008–910010 and no truncation test.** The report invents a fourth test at 910011 and claims multibyte truncation is implemented, but the actual method binds the reason directly and never calls `truncate_reason_to_char_boundary`.

8. **major** — **Anchor: `record_dispatch_failed_over_completed_run_resets_all_run_fields` and the timestamp claims.** Although the test backdates the seeded row, it never compares `after.started_at` with the backdated value, so the claimed freshness acceptance pin is absent.

9. **major** — **Anchor: `Gate status`; context ledger contains only one plan-reviewer approval and no recorded human `/discuss` approval.** The report's claim that human approval was recorded before implementation is false, so its gate assertion is unsupported.

10. **major** — **Anchor: front matter `branch`, `merge_strategy`, and `plan_path`.** The report has `feat/gh3107-ch-005-dispatch-falure-reset` instead of `...dispatch-failure-reset`, base `4e7d12c9a` instead of approved base `4e7d21c9a`, and `...dispatch-failure-rest-plan.md` instead of `...dispatch-failure-reset-plan.md`.

11. **minor** — **Anchor: `Verification Completed` run identifiers.** The report cites `0004-doc-5a12` instead of `0004-doc-5a21` and retry `20260716-091206-364-dc11` instead of `20260716-091206-346-dc11`, making the evidence references inaccurate.

12. **minor** — **Anchor: `Diff matched the plan exactly` and `followups: []`; context `crates/db/src/repos/mod.rs` still advertises a complete write-operation inventory that omits `record_dispatch_failed`.** The report does not disclose this stale inventory, and the related database and operations documentation still says dispatch failures use `record_failed` and that no reset operation exists.

13. **minor** — **Anchor: prose after `What Changed`; format norms prohibit praise language.** Calling the SQL “clean” and “elegant,” saying future readers will thank the planner, and declaring the shape “exactly the right long-term” design violates the report format.
