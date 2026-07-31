REQUEST_CHANGES — The plan violates locked approval gates and sequencing, proposes an upsert that fails FR-6, and would break a terminal-row reader.

1. **blocker** — **Anchor: front matter `tier`, `tier_rationale`, and `requires_human_approval`; context Approval Tiers.** CH-005 is explicitly a Tier 3 behavior-touching area requiring human approval, but the plan declares Tier 2 and disables that gate. The rationale also claims there is no production caller while the body adds one.

2. **blocker** — **Anchor: Proposed Code Changes upsert; context FR-6 and `record_failed` conflict semantics.** The conflict branch never assigns `started_at`, so an existing row retains the prior attempt's timestamp instead of receiving the failed attempt's fresh timestamp. This directly reproduces the stale-attempt state FR-6 forbids.

3. **blocker** — **Anchor: Proposed Code Changes binds; context status constants and FR-6.** The method binds `SNAPSHOT_STATUS_DEGRADED`, although FR-6 requires `failed` and the context states no current writer produces the legacy degraded value. The proposed tests expect `SNAPSHOT_STATUS_FAILED`, so the implementation and tests contradict each other.

4. **blocker** — **Anchor: Design Decision 2 and upsert `completed_at = NULL`; context `admin.rs:snapshot_status`.** The admin reader calls `expect` on `completed_at` for every failed row, so the proposed terminal failed shape can panic when rendered. The claim that readers ignore `completed_at` on failed rows is contradicted by the complete reader inventory.

5. **blocker** — **Anchor: Seam Boundary and `crates/api/src/routes/onboarding.rs`; context call-site inventory and locked CH-005 sequencing.** The onboarding call records an in-progress run whose counters drive the retry banner, not a dispatch that never started; replacing `record_failed` there destroys the preserved progress contract. The locked reset slice must precede the later handler switch, while this plan adds unrelated production behavior to the reset slice.

6. **major** — **Anchor: `depends_on`, key point 2, Dependencies, and `merge_strategy`; context Sub-issue ordering and stack state.** CH-003 must land before this reset slice, yet the plan declares no dependency and calls the slice independent of seam 0003. It also names base SHA `4e7d12c9a`, whereas the authoritative PR #2035 head is `4e7d21c9a`.

7. **major** — **Anchor: Discovery Summary and test-scope decision; context integration-test inventory and locked preserve-semantics requirement.** `failed_rerun_never_shows_prior_runs_removed_count` does not run over a completed row with nonzero progress; it starts a row, fails it, and checks that an already-zero removed count remains zero. The claim that existing coverage pins preserve-progress conflict semantics is false, leaving the required byte-identical preservation behavior without a meaningful regression test.

8. **major** — **Anchor: Test Plan SQLx omission; context `docs/web/database.md`.** The plan says runtime SQL needs no SQLx re-verification, but repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings. Omitting the required zero-diff check leaves the SQL acceptance obligation unmet.

9. **major** — **Anchor: Test Plan commands 2 and 4; context testing and root validation instructions.** The direct integration-test command omits `--features integration`, and the cargo-agent command omits `RUN_INTEGRATION=1`; the context states those suites compile away without the respective gates. The proposed acceptance run therefore does not execute the new integration coverage.

10. **major** — **Anchor: proposed multibyte truncation test; context `MAX_FAILURE_REASON_LEN`.** The test requires a stored reason of at most 1000 bytes while the reused repository limit is exactly 2000 bytes. A 3000-byte euro-sign input is truncated near 2000 bytes, so the specified test is inconsistent with the implementation contract.

11. **major** — **Anchor: test 1 specification and Identified Risks timestamp row; context Postgres clock note.** The test sequence specifies capture followed by another write and a strict `started_at > prior.started_at`, but the risk table alone claims the row is backdated without including that operation in the test design. Adjacent transactions can share a microsecond, so the specified test remains nondeterministic as written.

12. **major** — **Anchor: front-matter `summary` and key point 2; Proposed Code Changes.** The skim index says this seam adds only a method and tests and carries no seam dependency, while the body changes a production call site and relies on the CH-003 stack base. The required skim index therefore conceals the plan's behavior change and prerequisite.

13. **minor** — **Anchor: proposed integration-test github_ids; context complete test inventory.** The first new test reuses github_id 910007, which already belongs to `failed_rerun_never_shows_prior_runs_removed_count`, despite claiming to continue the established sequence.

14. **minor** — **Anchor: Test Plan command 3; context documentation instructions.** The plan runs documentation only for `tempo-db`, while the prescribed verification command is `cargo doc --no-deps --workspace`. This does not satisfy the touched-doc-comment verification norm.

15. **minor** — **Anchor: front-matter `description`; context seam-plan format.** The description begins with “I will,” violating the required impersonal artifact voice.
