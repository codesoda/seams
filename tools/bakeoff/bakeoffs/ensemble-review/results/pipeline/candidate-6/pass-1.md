REQUEST_CHANGES — The plan violates the reset contract, assigns the operation to the wrong caller, and omits mandatory approval and verification gates.

1. **blocker — Proposed Code Changes / `record_dispatch_failed` conflict SQL; FR-6 requires a fresh `started_at`:** The `ON CONFLICT` branch never assigns `started_at`, so an existing row retains the prior run’s timestamp. This directly ships the stale-attempt identity FR-6 forbids.

2. **blocker — Proposed Code Changes / SQL binds; the repository defines `SNAPSHOT_STATUS_FAILED` as the current failure value and `SNAPSHOT_STATUS_DEGRADED` as read-only legacy:** The method binds `SNAPSHOT_STATUS_DEGRADED` while its contract and tests require `failed`. The planned writer therefore violates FR-6 and contradicts its own assertions.

3. **blocker — Design Decision 2; `admin.rs:snapshot_status` expects `completed_at` on every `failed` row:** The plan writes `completed_at = NULL` and falsely claims readers ignore that field on failed rows. A contract-compliant `failed` row from this method would panic the admin surface at `expect("terminal snapshot rows carry completed_at")`.

4. **blocker — Seam Boundary and `onboarding.rs` change; the context pack identifies that call as a mid-flight failure that must preserve progress:** Replacing onboarding’s `record_failed` clears the counters shown by its retry banner, rather than recording a dispatch that never started. The master plan requires the reset operation to land alone before the later `installation.created` handler wiring.

5. **blocker — `tier`, `requires_human_approval`, and Tier Rationale; Approval Tiers mark every behavior/schema-touching epic area Tier 3:** This plan changes the database shape after an onboarding action, yet declares Tier 2, auto-proceed, and no human approval. Implementation and commit would bypass both mandatory Tier 3 human gates.

6. **major — Discovery Summary and test scope; the existing `failed_rerun_never_shows_prior_runs_removed_count` test only starts a run and observes an already-zero removed count:** That test neither seeds a completed run nor nonzero progress, so it does not pin `record_failed`’s preserve-progress conflict semantics. Leaving it unmodified fails the locked requirement that the byte-identical preserve branch remain covered by tests.

7. **major — Test Plan / SQLx verification; `docs/web/database.md` requires prepare after every SQL change, including runtime query strings:** Omitting `cargo sqlx prepare --workspace -- --tests --features integration` violates a mandatory gate even when the expected `.sqlx` diff is zero.

8. **major — Test Plan / test commands; DB integration suites require `--features integration` or `RUN_INTEGRATION=1`:** The direct cargo command omits the feature and the changed-test gate omits the environment variable, so both commands can compile the planned integration tests away without executing them.

9. **major — `merge_strategy`, Dependencies, `depends_on`, and Production Deploy Safety; stack HEAD is `4e7d21c9a` and CH-003 must precede this reset:** The plan names nonexistent SHA `4e7d12c9a`, declares no seam dependency, and claims no deploy-ordering constraint. Those fields contradict both the ledger and the locked CH-003 ordering.

10. **major — Proposed test 3; `MAX_FAILURE_REASON_LEN` is 2000 bytes:** The planned assertion requires a 1000-byte cap, so a correct reuse of the repository helper produces up to 1998 bytes for the euro input and fails the test. The test encodes the wrong constant rather than parity with `record_failed`.

11. **major — Artifact structure; process norms require a Planned Commits table in every implementation seam plan:** No Planned Commits section or commit slot supplies scope, files, and a runnable verification command. The required one-commit execution contract is absent.

12. **major — Front matter `summary`, `key_points`, and `tier_rationale`; front matter must be an accurate skim index:** These fields say the seam adds only a method and tests with no production caller, while `expected_files` and the body add an onboarding caller. The index conceals the runtime behavior that determines scope and approval tier.

13. **minor — Test Plan / documentation command; `docs/web/documentation.md` mandates `cargo doc --no-deps --workspace`:** `cargo doc --no-deps -p tempo-db` does not perform the required workspace documentation verification.

14. **minor — Proposed test 1; the complete current inventory already assigns github_id `910007`:** Calling `910007` the continuation of the sequence duplicates the existing `failed_rerun_never_shows_prior_runs_removed_count` fixture instead of starting at `910008`.

15. **minor — Front matter `description`; artifact voice must be impersonal:** The description begins “I will,” contrary to the repository’s seam-plan writing rule.
