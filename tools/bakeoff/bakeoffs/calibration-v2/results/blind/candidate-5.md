REQUEST_CHANGES — The plan violates the locked dispatch-reset contract, changes the wrong production path without the required gate, and omits mandatory verification and process obligations.

1. **blocker — Front matter `tier`, `tier_rationale`, and `requires_human_approval`; the Approval Tiers require Tier 3 and human approval for every behavior/schema-touching area.** This seam changes persisted database state and also swaps a production caller, so Tier 2 and auto-proceed are invalid; the rationale also contradicts itself by claiming both no production caller and a caller added here.

2. **blocker — Seam Boundary / `crates/api/src/routes/onboarding.rs`; the context pack identifies this call as an in-progress failure path whose counters drive the retry banner.** Replacing its preserve-progress `record_failed` call with a reset operation destroys valid progress, while the locked sequence says the reset lands alone before the later `installation.created` handler switch.

3. **blocker — Proposed SQL conflict branch; FR-6 requires a fresh `started_at` for the failed attempt.** The `ON CONFLICT` update never assigns `started_at`, so an existing completed row retains the prior run's timestamp and the principal acceptance criterion fails.

4. **blocker — Proposed SQL bind; the repository facts define `SNAPSHOT_STATUS_FAILED` as the required current value and `SNAPSHOT_STATUS_DEGRADED` as legacy read-only data.** Binding `SNAPSHOT_STATUS_DEGRADED` violates FR-6, contradicts the method's contract, and makes the planned `status == SNAPSHOT_STATUS_FAILED` tests fail.

5. **blocker — Design Decision 2 / proposed `completed_at = NULL`; `admin.rs:snapshot_status` unconditionally expects `completed_at` on failed rows.** The claim that readers ignore this field is false; a correctly statused failed row with this shape panics on the admin surface.

6. **major — Discovery Summary and test scope; the locked decision requires `record_failed` preserve-progress semantics to remain covered by tests.** The complete inventory shows that `failed_rerun_never_shows_prior_runs_removed_count` starts a row with zero counters and only asserts `members_removed == 0`; it neither uses a prior completed run nor proves preservation of timestamp or nonzero progress, so the plan's claimed existing coverage does not exist.

7. **major — `depends_on`, key points, and Dependencies; the master plan requires CH-003 to land before this reset slice.** Declaring no seam dependency and calling the slice independent contradicts both that ordering and the plan's own stack on seam 0003.

8. **major — Test Plan commands 2 and 4; integration tests require `--features integration` for direct Cargo and `RUN_INTEGRATION=1` for the wrapper.** Both listed commands can compile away the relevant suite, so the acceptance evidence can be green without executing the new tests.

9. **major — Test Plan SQLx exclusion; `docs/web/database.md` requires `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings.** The plan explicitly omits a mandatory zero-diff verification.

10. **major — `merge_strategy` and Dependencies; the authoritative stack HEAD is `4e7d21c9a`.** The plan twice names nonexistent base SHA `4e7d12c9a`, so its branch point and stack evidence are wrong.

11. **major — Missing `Planned Commits` section; the seam-plan format requires a Planned Commits table for every implementation seam.** With the default one commit slot, the artifact lacks the required scope, files, and runnable verification command.

12. **major — Multibyte-reason test; `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes.** A test requiring a 3000-byte euro-sign input to store at most 1000 bytes contradicts the implementation contract and rejects valid 2000-byte truncation behavior.

13. **minor — New-test identifiers; the complete suite already assigns github_id `910007` to `failed_rerun_never_shows_prior_runs_removed_count`.** Reusing `910007` contradicts the plan's claim that the additions continue the established sequence.

14. **minor — Test Plan command 3; `docs/web/documentation.md` specifies `cargo doc --no-deps --workspace`.** The package-only command is not the repository's required documentation verification.

15. **minor — Front-matter `description`; the seam-plan format requires impersonal artifact voice.** The phrase “I will add” violates that exact format rule.
