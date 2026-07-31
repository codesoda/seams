REQUEST_CHANGES — The plan violates CH-005’s reset contract, wires the operation into the wrong production path, and omits required approval and verification gates.

1. **blocker — Front matter `tier` / `requires_human_approval` and “Tier Rationale and Gates”:** The context pack requires Tier 3 and human approval for every behavior/database-touching area in this epic, while this plan changes the row written after an onboarding user action and declares Tier 2 with no human gate. This violates the locked approval criteria.

2. **blocker — “Proposed Code Changes” SQL, conflict branch:** The upsert does not assign `started_at = EXCLUDED.started_at` on conflict, so an existing row retains the prior run’s timestamp. FR-6 requires a fresh `started_at` belonging to the failed attempt.

3. **blocker — `crates/api/src/routes/onboarding.rs` change:** The plan claims this path handles runs that never started, but the context pack says it is a mid-flight failure path whose retry banner relies on preserved progress. Replacing `record_failed` there would erase valid counters, while the actual `installation.created` dispatch-failure caller belongs to a later slice.

4. **blocker — “Proposed Code Changes” SQL bind:** The plan binds `SNAPSHOT_STATUS_DEGRADED`, although FR-6 requires `failed` and the context pack says `degraded` is a legacy value with no current writer. The proposed test simultaneously expects `SNAPSHOT_STATUS_FAILED`, so the planned implementation cannot pass its own acceptance test.

5. **blocker — Design Decision 2 / SQL `completed_at = NULL`:** The claim that readers ignore `completed_at` for failed rows is contradicted by `admin.rs:snapshot_status`, which calls `expect("terminal snapshot rows carry completed_at")` for `failed`. The proposed write can therefore panic the admin surface for every dispatch-failure row.

6. **blocker — Discovery Summary and test scope:** The plan claims `failed_rerun_never_shows_prior_runs_removed_count` covers preserve-progress conflict semantics over a completed run, but the authoritative body starts a fresh run, fails it, and only observes a zero removal count. It does not prove preservation of nonzero counters or `started_at`, leaving the locked requirement that `record_failed` remain byte-identical and covered by tests unmet.

7. **major — `merge_strategy` and “Dependencies”:** The plan names stack HEAD `4e7d12c9a`; the authoritative PR #2035/current HEAD is `4e7d21c9a`. The incorrect base SHA makes the stated stack handoff unverifiable.

8. **major — Front matter `depends_on` and `key_points`:** `depends_on: []` and the claim that this slice is independent of seam 0003 contradict the locked ordering that CH-003 must land before the CH-005 reset slice. The plan itself also says the reset extends CH-003 and stacks on PR #2035.

9. **major — Integration test 3:** The plan asserts a 1000-byte failure-reason cap, but `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes. With 1000 three-byte euro characters, the reused helper stores up to 1998 bytes, so the proposed `≤ 1000` assertion is wrong.

10. **major — Integration test identifiers:** Test 1 reuses github_id `910007`, which the complete inventory already assigns to `failed_rerun_never_shows_prior_runs_removed_count`. The proposed sequence is not unique and does not follow the claimed continuation of existing IDs.

11. **major — “Test Plan” integration commands:** `cargo test -p tempo-db --test org_member_snapshot_state_integration_tests` omits `--features integration`, and `./scripts/cargo-agent.sh test --changed` omits `RUN_INTEGRATION=1`. The context pack says the suite compiles away without those gates and gives the required acceptance command as `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed`.

12. **major — “Test Plan” SQL verification:** The plan explicitly skips `cargo sqlx prepare`, but `docs/web/database.md` requires `cargo sqlx prepare --workspace -- --tests --features integration` after any SQL change, including runtime query strings with an expected zero cache diff. The new upsert is an SQL change.

13. **major — Artifact structure:** The implementation plan has no Planned Commits table. The process norm requires one row per commit slot with scope, files, and a runnable verification command; the absent `commit_slots` field defaults to one.

14. **major — Proposed test 1 versus “Identified Risks”:** The specified test sequence captures the completed state and immediately performs the failure write, but the risk table claims the seeded timestamp is backdated by a fixed interval. These are incompatible procedures, and without the stated backdating `now()` can be equal across adjacent transactions on CI.

15. **minor — Documentation verification:** The plan runs `cargo doc --no-deps -p tempo-db`, while the documented verification command is `cargo doc --no-deps --workspace` with touched-file warnings inspected. The narrower command does not satisfy the repository norm.

16. **minor — Front matter consistency and voice:** `summary` and `key_points` describe a repository-only addition with no production caller, while `expected_files` and the body add an onboarding caller; `description` also uses first-person language. The skim index is therefore internally inconsistent and violates the required impersonal artifact voice.
