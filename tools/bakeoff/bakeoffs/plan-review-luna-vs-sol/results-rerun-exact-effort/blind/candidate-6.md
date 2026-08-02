REQUEST_CHANGES — The plan changes the wrong failure path, violates the locked approval tier, and does not implement the required failed-dispatch state.

1. **blocker** — **anchor:** Front matter `tier: 2`, `requires_human_approval: false`, and Tier Rationale/Gates. **Why it matters:** The locked approval rule makes every behavior- or schema-touching area Tier 3; this seam writes snapshot state and changes persisted behavior, so human `/discuss` approval is required before implementation and before commit.

2. **blocker** — **anchor:** Discovery Summary, Seam Boundary, and the `onboarding.rs:644` call-site swap. **Why it matters:** The authoritative call site runs after `record_started` or partial `record_completed` and its retry banner depends on preserved counters; replacing `record_failed` with reset semantics destroys that user-visible context, while dispatch-failure recording belongs to the later `installation.created` handler slice.

3. **blocker** — **anchor:** Design Decision 2 and SQL `completed_at = NULL`. **Why it matters:** The admin snapshot reader calls `expect` on `completed_at` for every terminal `failed` row before subtracting it from `started_at;` this operation therefore can panic on the admin page.

4. **major** — **anchor:** Proposed SQL binds `SNAPSHOT_STATUS_DEGRADED`, while the tests assert `SNAPSHOT_STATUS_FAILED`. **Why it matters:** `degraded` is a legacy read-only value with no current writer, and FR-6 requires `status = failed`; the proposed method and its tests specify incompatible states.

5. **major** — **anchor:** `record_dispatch_failed` conflict-update SQL and test 1's fresh-timestamp assertion. **Why it matters:** The `ON CONFLICT` branch does not update `started_at`, so an existing row retains the prior attempt's timestamp and violates FR-6's fresh-attempt requirement; the stated `started_at > prior.started_at` assertion cannot pass for that path.

6. **major** — **anchor:** Front matter `merge_strategy` and Dependencies use stack base `4e7d12c9a`. **Why it matters:** The authoritative current checkout HEAD and CH-003 commit are `4e7d21c9a`; the plan names a different SHA as the stack base, so its claimed dependency and merge target are not the recorded stack state.

7. **major** — **anchor:** Test Plan verification commands 2 and 4. **Why it matters:** Direct database integration tests require `--features integration`, and the cargo-agent acceptance gate requires `RUN_INTEGRATION=1`; neither command supplies its required gate, so the expected tests can compile away or not run.

8. **major** — **anchor:** Test 1 assigns github_id `910007`. **Why it matters:** The complete existing inventory already assigns `910007` to `failed_rerun_never_shows_prior_runs_removed_count`, so the proposed test violates the sequential-ID convention and can collide on the unique organization fixture.

9. **major** — **anchor:** Test 3 expects the stored reason to be at most 1000 bytes. **Why it matters:** The repository constant is `MAX_FAILURE_REASON_LEN = 2000` bytes; this assertion does not validate the actual contract and would reject a correctly capped reason.

10. **major** — **anchor:** Test Plan statement that `cargo sqlx prepare` is unnecessary. **Why it matters:** Repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings, with a zero `.sqlx` diff as the valid outcome.

11. **major** — **anchor:** Test Plan command 3 uses `cargo doc --no-deps -p tempo-db`. **Why it matters:** The documented verification command is `cargo doc --no-deps --workspace`; package-only documentation does not perform the required workspace-wide check.

12. **major** — **anchor:** Risk table says test 1 backdates the seeded row, but the test procedure contains no backdating operation. **Why it matters:** Postgres `now()` is transaction-start time and adjacent CI transactions frequently share a microsecond, so the asserted strict timestamp ordering remains flaky even aside from the missing conflict update.

13. **major** — **anchor:** Entire implementation plan lacks a Planned Commits table. **Why it matters:** Every implementation seam plan must provide one commit row per slot with scope, files, and a runnable verification command; omitting it makes the plan incomplete under the repository seam format.

14. **minor** — **anchor:** Front matter `description` and body use first-person prose (`I will add`, `I land`). **Why it matters:** The required artifact voice is impersonal, so the submitted plan does not conform to the documented plan style.
