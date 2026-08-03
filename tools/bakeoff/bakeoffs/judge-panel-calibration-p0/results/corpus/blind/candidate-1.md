REQUEST_CHANGES — The plan violates FR-6, corrupts an existing mid-run failure path, and omits mandatory Tier 3 and verification gates.

1. **blocker — Proposed Code Changes / SQL `ON CONFLICT`; FR-6 requires a fresh `started_at` for every dispatch failure.** The update branch never assigns `started_at`, so an existing row retains the prior run's timestamp and directly violates the locked record shape.

2. **blocker — Proposed Code Changes / bind list; the repository defines `SNAPSHOT_STATUS_FAILED` as the required current value and `SNAPSHOT_STATUS_DEGRADED` as legacy read-only.** Binding `SNAPSHOT_STATUS_DEGRADED` violates FR-6 and contradicts all three proposed tests' expected failed status.

3. **blocker — Seam Boundary and `onboarding.rs:644`; the context identifies this as an in-progress-run failure path whose preserved counters drive the retry banner.** Replacing `record_failed` there resets valid progress and changes user-visible behavior; the locked ordering instead puts the dispatch reset in its own slice before the later `installation.created` handler switch.

4. **blocker — Design Decision 2; `admin.rs:snapshot_status` calls `completed_at.expect(...)` for failed rows.** Writing `completed_at = NULL` is not inert or ignored by readers as claimed; a correctly failed row can panic the admin surface.

5. **blocker — `tier`, Tier Rationale, and `requires_human_approval`; the locked tiers make every behavior/database-touching area in this epic Tier 3.** This plan also changes database state after an onboarding action, so Tier 2 and `requires_human_approval: false` bypass both required human gates.

6. **major — Discovery Summary and test scope; the existing `failed_rerun_never_shows_prior_runs_removed_count` starts a row and immediately fails it with zero progress.** It neither uses a prior completed run nor pins preservation of nonzero counters, so the plan's decision to omit the locked regression coverage for byte-identical `record_failed` preserve semantics is unsupported.

7. **major — Test Plan; repository instructions require SQLx prepare after every SQL change, integration gates, and workspace documentation verification.** The plan omits `cargo sqlx prepare --workspace -- --tests --features integration`, runs direct tests without `--features integration`, runs the wrapper without `RUN_INTEGRATION=1`, and substitutes package-scoped `cargo doc` for `cargo doc --no-deps --workspace`.

8. **major — Test 1 and Identified Risks; PostgreSQL `now()` can match across adjacent transactions.** The specified test sequence contains no backdating step despite the risk table claiming one, so `started_at > prior.started_at` remains flaky even after the update SQL is corrected.

9. **major — `merge_strategy`, `depends_on`, key point 2, and Dependencies; the authoritative CH-003 HEAD is `4e7d21c9a`, not `4e7d12c9a`, and CH-003 must land before this reset slice.** The wrong SHA plus `depends_on: []`, the independence claim, and “no deploy-ordering constraint” contradict the locked stack state and ordering.

10. **major — Missing Planned Commits section; process norms require every implementation seam plan to carry a Planned Commits table.** With the default one commit slot, the plan still lacks the required scope, files, and runnable verification command.

11. **major — Test 3; `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes.** Reusing that helper on `"\u{20AC}".repeat(1000)` stores 1998 bytes, so the proposed `<= 1000` assertion is not parity with the implementation and must fail.

12. **major — Front-matter summary/key points and Tier Rationale versus `expected_files` and Seam Boundary.** The skim index says this seam adds only a method and tests with no production caller, while the body and expected files add an onboarding caller; this internal contradiction conceals the runtime behavior on which its tier argument depends.

13. **minor — Proposed integration-test IDs; 910007 is already assigned to `failed_rerun_never_shows_prior_runs_removed_count`.** Starting the new sequence at the same ID contradicts the suite inventory and the plan's stated sequential-ID convention.

14. **minor — Front-matter `description`; process norms require impersonal artifact voice.** “I will” and “I land” violate the explicit plan-format rule.
