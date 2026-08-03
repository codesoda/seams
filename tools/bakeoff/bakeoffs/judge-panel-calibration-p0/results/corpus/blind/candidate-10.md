REQUEST_CHANGES — The plan violates the locked tier and call-site contract, and its SQL and verification plan cannot satisfy FR-6.

1. **blocker** — **Anchor:** Front matter `tier: 2` and `requires_human_approval: false`; the plan swaps a production failure writer. The context pack locks every behavior/schema-touching area of this epic to Tier 3, which requires human `/discuss` approval before implementation and human approval before commit.

2. **blocker** — **Anchor:** Plan structure; no `Planned Commits` table is present. The process norm requires every implementation seam plan to include one row per commit slot with scope, files, and a runnable verification command.

3. **major** — **Anchor:** `crates/api/src/routes/onboarding.rs:644` call-site swap. The context pack identifies this as the retry-banner path for runs that already recorded progress and requires preserved counters; treating it as a never-started dispatch and replacing `record_failed` would erase the progress shown to users. The installation-created handler is the path with no current snapshot writer and is explicitly a later CH-005 slice.

4. **major** — **Anchor:** `record_dispatch_failed` SQL binds `SNAPSHOT_STATUS_DEGRADED`. FR-6 requires `status = failed`, and the context pack says `degraded` is a legacy value with no current writer; the proposed implementation therefore contradicts both its summary and its test assertion of `SNAPSHOT_STATUS_FAILED`.

5. **major** — **Anchor:** `record_dispatch_failed` `ON CONFLICT` clause. It resets counters but never assigns `started_at = EXCLUDED.started_at`, so an existing row retains the prior attempt's timestamp and violates FR-6's fresh-attempt requirement; the proposed `started_at > prior.started_at` test cannot pass.

6. **major** — **Anchor:** Design Decision 2 and SQL `completed_at = NULL`. The context pack says the admin reader computes a duration for failed rows with `state.completed_at.expect(...)`; once the required failed status is used, this row can panic the admin surface, contradicting the plan's claim that readers ignore `completed_at` on failed rows.

7. **major** — **Anchor:** Discovery Summary and the statement that no contrast test is needed. The complete context shows test 910007 calls `record_started` and then `record_failed`, with zero progress, rather than testing a completed row's preserved counters; the locked requirement that `record_failed` preserve-progress SQL remain byte-identical and be covered by tests is therefore not met.

8. **major** — **Anchor:** Test-plan statement that `cargo sqlx prepare` is unnecessary. Repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after any SQL change, including new runtime query strings, even when the expected `.sqlx` diff is empty.

9. **major** — **Anchor:** Verification commands 2 and 4. The direct integration test omits `--features integration`, and the cargo-agent command omits `RUN_INTEGRATION=1`; the context pack says those gates are required, so these commands can pass without exercising the database tests and do not implement the required acceptance gate.

10. **major** — **Anchor:** `merge_strategy` and `Dependencies` use base SHA `4e7d12c9a`. The authoritative stack state identifies the current HEAD and CH-003 commit as `4e7d21c9a`; the recorded base is not the stated stack commit.

11. **major** — **Anchor:** Test 1 and the risk-table claim that it backdates the seeded row. The proposed test steps contain no backdating operation, while the context pack records that Postgres `now()` is transaction-start time and adjacent CI transactions frequently share a microsecond; the strict `started_at > prior.started_at` assertion is therefore flaky even if the missing upsert assignment were corrected.

12. **major** — **Anchor:** `record_dispatch_failed_truncates_oversized_multibyte_reason` expects a stored reason of at most 1000 bytes. The authoritative constant is a 2000-byte cap; 1000 repeated euro signs are 3000 input bytes and truncate to up to 1998 bytes, so the stated assertion does not match the specified helper contract.

13. **minor** — **Anchor:** Proposed test IDs. Existing test `failed_rerun_never_shows_prior_runs_removed_count` already uses github_id 910007, but the new list assigns 910007 again while claiming to continue the sequence through 910009; this contradicts the suite's complete inventory and sequential-ID style.

14. **minor** — **Anchor:** Verification command 3. The documentation norm specifies `cargo doc --no-deps --workspace`, but the plan runs only `cargo doc --no-deps -p tempo-db`, so it does not perform the required workspace documentation verification.

15. **minor** — **Anchor:** Front-matter `description` and body wording such as “I will add” and “I land”. The process norm requires impersonal artifact voice, so the submitted plan violates the required plan style.
