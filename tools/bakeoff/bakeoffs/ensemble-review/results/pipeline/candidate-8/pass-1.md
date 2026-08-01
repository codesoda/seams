REQUEST_CHANGES — The plan violates the locked dispatch-failure contract, changes the wrong production path, misclassifies the seam, and omits required verification and process artifacts.

1. **blocker — Proposed Code Changes / `record_dispatch_failed` SQL; FR-6 requires a fresh `started_at` for every failed dispatch.** The conflict branch never assigns `started_at`, so an existing row retains the prior run's timestamp and directly violates FR-6.

2. **blocker — Proposed Code Changes / `record_dispatch_failed` bind; the repository constants define `SNAPSHOT_STATUS_FAILED = "failed"` and `SNAPSHOT_STATUS_DEGRADED` as legacy read-only.** Binding `SNAPSHOT_STATUS_DEGRADED` creates the wrong record shape and contradicts the planned assertion of `SNAPSHOT_STATUS_FAILED`.

3. **blocker — Seam Boundary and `crates/api/src/routes/onboarding.rs`; the context pack says this path fails mid-flight after progress and deliberately uses `record_failed` to preserve counters.** Replacing that call resets operator-visible progress and violates the locked requirement that worker-failure preserve-progress behavior stay untouched; the actual `installation.created` dispatch path has no snapshot writer yet and is deferred to a later slice.

4. **blocker — Design Decision 2 / `completed_at = NULL`; `admin.rs:snapshot_status` unconditionally expects `completed_at` for every `failed` row.** The proposed failed rows can panic the admin status surface, so the claim that readers ignore this field is contradicted by the repository context.

5. **major — `tier`, `tier_rationale`, `requires_human_approval`, and Tier Rationale and Gates; the locked tiers classify every behavior/schema-touching epic area and every post-user-action database change as Tier 3.** This seam adds SQL and changes a production failure write, so Tier 2, auto-proceed, and `requires_human_approval: false` bypass both required human gates.

6. **major — Discovery Summary and test scope; the complete test inventory shows `failed_rerun_never_shows_prior_runs_removed_count` calls `record_started` then `record_failed` with zero counters, not `record_completed` with prior progress.** It does not pin preserve-progress conflict semantics, yet the locked decision requires those semantics to remain covered and the plan explicitly declines a contrast test.

7. **major — Test Plan verification commands; repository instructions require SQL preparation after every SQL change and integration gates on database suites.** The plan wrongly omits `cargo sqlx prepare --workspace -- --tests --features integration`, runs the direct integration test without `--features integration`, and runs `./scripts/cargo-agent.sh test --changed` without `RUN_INTEGRATION=1`, so its stated checks can compile away the relevant tests and cannot verify the required zero `.sqlx` diff.

8. **major — `depends_on`, key point 2, and Dependencies; the master plan says CH-003 must land before this reset slice, and the ledger names this seam as stacked on committed seam 0003.** Declaring no seam dependency contradicts both the locked ordering and the plan's own stack-base dependency.

9. **major — `merge_strategy` and Dependencies; the authoritative stack HEAD is `4e7d21c9a`.** Both occurrences of `4e7d12c9a` identify the wrong base SHA.

10. **major — Identified Risks versus Proposed Code Changes test 1; Postgres `now()` can produce equal timestamps in adjacent transactions.** The risk table claims the completed row will be backdated, but the specified test only captures the completed state and then asserts `started_at > prior.started_at`; no backdating step appears in the test design, leaving the asserted mitigation absent.

11. **major — Artifact structure; process norms require every implementation seam plan to carry a Planned Commits table.** This implementation plan has no Planned Commits section or runnable per-slot verification command.

12. **minor — Test 3; `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes.** The proposed `≤ 1000 bytes` assertion does not test parity with the repository constant and contradicts the stated reuse of `MAX_FAILURE_REASON_LEN`.

13. **minor — Test identifiers; github_id `910007` already belongs to `failed_rerun_never_shows_prior_runs_removed_count` in the complete suite inventory.** Reusing it violates the plan's claimed continuation of sequential IDs and can collide with existing fixture data conventions.

14. **minor — Test Plan documentation command; repository instructions require `cargo doc --no-deps --workspace`.** The proposed `cargo doc --no-deps -p tempo-db` does not execute the mandated workspace verification.

15. **minor — Front matter and body consistency; `summary` says this seam adds only a method and tests, while `expected_files` and Seam Boundary add a production onboarding change.** The tier rationale also says the method has no production caller while the same plan adds one.

16. **minor — Design Decision 1 call-site claim; the context pack's complete call-site list contains `onboarding.rs:644` and `sync_org_members.rs:132`.** The asserted existing `onboarding.rs:634` call site is not present.

17. **minor — `description`; process norms require impersonal artifact voice.** The first-person “I will” and “I land” wording violates the seam-plan format.
