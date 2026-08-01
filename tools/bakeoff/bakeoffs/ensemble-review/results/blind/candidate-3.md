REQUEST_CHANGES — The plan violates locked approval and seam boundaries, and its proposed repository operation does not satisfy the dispatch-failure contract.

1. **blocker — Front matter `tier`, `requires_human_approval`, and Tier Rationale; Approval Tiers:** This is Tier 3 because it changes the database after a user action, and every behavior/schema-touching area of the epic is locked to Tier 3. The claimed Tier 2 rationale also says there is no production caller while the seam explicitly changes `onboarding.rs`, so `requires_human_approval: false` would bypass both required human gates.

2. **blocker — Seam Boundary and `crates/api/src/routes/onboarding.rs`; call-site inventory and CH-005 ordering:** The proposed swap applies reset semantics to a mid-flight failure path whose preserved counters drive the retry banner, destroying real progress and changing user-visible behavior. The locked slice is the repository reset alone before the later `installation.created` handler switch; onboarding is neither an equivalent caller nor part of that slice.

3. **blocker — Proposed SQL `ON CONFLICT`; FR-6:** The conflict branch never assigns `started_at`, so an existing row retains the prior attempt's timestamp. This directly violates the requirement that every dispatch failure carry a fresh `started_at` belonging to the failed attempt.

4. **blocker — Design Decision 2 and Proposed SQL; `admin.rs:snapshot_status`:** Writing `completed_at = NULL` for `status = failed` violates the reader invariant that terminal failed rows have `completed_at`. Opening the admin status for such a row reaches `expect("terminal snapshot rows carry completed_at")` and panics.

5. **blocker — Proposed SQL binds; status constants and FR-6:** The method binds `SNAPSHOT_STATUS_DEGRADED`, a legacy value with no current writer, while FR-6 and all proposed assertions require `failed`. Both cold inserts and conflict updates therefore produce the wrong status.

6. **major — Discovery Summary and Key Points; integration-test inventory and locked CH-005 decision:** `failed_rerun_never_shows_prior_runs_removed_count` does not exercise a completed row or nonzero progress; it starts a row, fails it, and observes an already-zero removed count. The plan's claim that preserve-progress conflict semantics are already pinned is false, leaving the locked test-coverage obligation unmet.

7. **major — Test Plan commands 2 and 4; `docs/web/testing.md` and root `AGENTS.md`:** The direct cargo command omits `--features integration`, and the cargo-agent command omits `RUN_INTEGRATION=1`, so the integration suite compiles away under both stated gates. The listed acceptance command is not the repository's required `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` gate.

8. **major — Test Plan `.sqlx` rationale; `docs/web/database.md`:** The plan declares `cargo sqlx prepare` unnecessary because the new statement uses runtime `sqlx::query`. Repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings, with a zero `.sqlx` diff expected.

9. **major — Proposed test 1 and Identified Risks; Postgres timing note:** The specified test sequence contains no backdating step despite the risk table claiming one, and `started_at > prior.started_at` can fail when adjacent transactions share a microsecond. The context records this as frequent on CI, so the stated test is nondeterministic even after the production SQL is corrected.

10. **major — Proposed test 3; repository constant:** `MAX_FAILURE_REASON_LEN` is 2000 bytes, but the proposed parity test requires a 1000-byte maximum. A 3000-byte euro-sign input truncated by the reused helper can remain approximately 1998 bytes, contradicting the asserted bound.

11. **major — `depends_on`, Key Points, merge strategy, and Dependencies; stack/ledger state:** The plan claims no seam dependency even though CH-003 must land before this reset and the PR is stacked on seam 0003. It also cites base SHA `4e7d12c9a`; the authoritative branch and current HEAD are `4e7d21c9a`, so the recorded stack base is wrong.

12. **major — Plan structure; seam-plan format:** This implementation plan has no Planned Commits table. The process requires one row for each commit slot, and the absent `commit_slots` field defaults this seam to one slot.

13. **minor — Test Plan command 3; `docs/web/documentation.md`:** `cargo doc --no-deps -p tempo-db` is not the required touched-doc verification command. The repository norm requires `cargo doc --no-deps --workspace` with warnings on touched files inspected.

14. **minor — Proposed integration test IDs; complete test inventory:** The first new test reuses github_id `910007`, which already belongs to `failed_rerun_never_shows_prior_runs_removed_count`, despite claiming to continue the sequence.

15. **minor — Front-matter `description`; seam-plan format:** The description uses first-person voice (`I will add`, `I land`). The required artifact voice is impersonal.
