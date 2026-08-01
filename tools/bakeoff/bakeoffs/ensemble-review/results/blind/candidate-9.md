REQUEST_CHANGES — The plan violates the locked dispatch-failure contract, targets the wrong production path, assigns the wrong approval tier, and omits required verification and process obligations.

1. **blocker — Proposed Code Changes (`record_dispatch_failed` SQL); FR-6 requires a fresh `started_at` for the failed attempt.** The conflict branch never assigns `started_at`, so an existing row retains the prior run’s timestamp and the primary reset test cannot pass.

2. **blocker — Proposed Code Changes binds `SNAPSHOT_STATUS_DEGRADED`; the repository defines `SNAPSHOT_STATUS_FAILED` as the current failure value and says no current writer produces legacy `degraded`.** The method would persist the wrong status and directly contradicts both FR-6 and the proposed assertions.

3. **blocker — Design Decision 2 and SQL set `completed_at = NULL`; `admin.rs:snapshot_status` unconditionally expects `completed_at` for every `failed` row.** A correctly labeled row from this operation would panic when rendered, and the claim that readers ignore this field is contradicted by the context pack.

4. **blocker — Seam Boundary and `onboarding.rs:644`; the context pack identifies this as a mid-flight failure path whose progress is intentionally preserved.** Replacing `record_failed` there would erase the retry banner’s synced counters and violates the locked sequencing that the reset operation lands alone before the later `installation.created` handler switch.

5. **blocker — Front matter `tier: 2` and `requires_human_approval: false`; the locked tiers make every behavior/schema-touching area of the epic Tier 3.** This plan also changes database state after an existing user action, so it requires both reviewer and human approval before implementation and before commit.

6. **major — Discovery Summary and Key Points claim the existing `failed_rerun_never_shows_prior_runs_removed_count` test pins preserve-progress behavior over a completed run.** The authoritative body only calls `record_started`, then `record_failed`, and checks a counter that was already zero; it does not prove preservation of nonzero progress, leaving the locked “SQL byte-identical and covered by tests” obligation unmet.

7. **major — Design Decision 3 and test 3 use a 1000-byte failure-reason limit; the repository constant is exactly 2000 bytes.** The proposed parity test encodes the wrong contract and would fail when the shared helper retains roughly 2000 bytes of the multibyte input.

8. **major — Test Plan command 2 omits `--features integration`; `docs/web/testing.md` says these database tests compile away without that gate.** The named command therefore does not execute the new tests.

9. **major — Test Plan command 4 omits `RUN_INTEGRATION=1`; root `AGENTS.md` defines the acceptance gate as `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed`.** The listed command is not the repository acceptance gate and skips integration coverage.

10. **major — Test Plan says `cargo sqlx prepare` is unnecessary; `docs/web/database.md` requires `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings.** The required zero-diff verification is absent.

11. **major — Front matter `depends_on: []`, Key Points, and Dependencies claim independence from seam 0003; the master plan requires CH-003 to land before this reset slice.** The operation extends CH-003’s `members_removed` reset semantics and is stacked on its branch, so the declared dependency graph is false.

12. **major — `merge_strategy` and Dependencies name stack SHA `4e7d12c9a`; the exact current head of PR #2035 is `4e7d21c9a`.** The plan identifies the wrong base commit for the stacked branch.

13. **major — Required plan structure; the implementation plan has no Planned Commits table.** Repository norms require one row per commit slot with scope, files, and a runnable verification command; the absent `commit_slots` field defaults to one rather than removing this obligation.

14. **minor — Test Plan command 3 uses `cargo doc --no-deps -p tempo-db`; `docs/web/documentation.md` specifies `cargo doc --no-deps --workspace`.** The proposed documentation check does not satisfy the touched-doc-comment verification rule.

15. **minor — Proposed test 1 and Identified Risks give inconsistent procedures for timestamp determinism.** The test specification says to capture the completed state and immediately dispatch, while the risk table claims the seeded timestamp is backdated by a fixed interval without specifying that operation; adjacent transactions can share a microsecond according to the context pack.

16. **minor — Proposed tests assign github_id `910007` to a new test; the complete inventory already assigns `910007` to `failed_rerun_never_shows_prior_runs_removed_count`.** This breaks the suite’s sequential unique fixture convention.

17. **minor — Front-matter `tier_rationale`, Key Points, summary, and body disagree about production scope.** The skim index says the method has no production caller and that only a method and tests are added, while `expected_files` and the body add an onboarding caller.

18. **minor — Front-matter `description` uses “I will” and “I land”; repository plan format requires impersonal artifact voice.** The submitted artifact violates the explicit writing norm.
