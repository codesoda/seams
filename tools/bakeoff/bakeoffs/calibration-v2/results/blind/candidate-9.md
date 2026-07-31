REQUEST_CHANGES — The plan violates locked gating and ordering, changes the wrong production path, and specifies an upsert that cannot satisfy FR-6 safely.

1. **blocker — Front matter `tier` / `requires_human_approval` and Tier Rationale; Approval Tiers:** This behavior-touching CH-005 slice is Tier 3 and requires human approval, not Tier 2 with `requires_human_approval: false`. The rationale also claims there is no production caller while the same plan changes `onboarding.rs:644`.

2. **blocker — Seam Boundary and `crates/api/src/routes/onboarding.rs`; call-site inventory and CH-005 ordering:** `onboarding.rs:644` handles a mid-flight run whose progress must remain visible, so replacing `record_failed` with reset semantics destroys required operator context rather than making an equivalent write. The locked sequence requires the reset operation to land alone before the later `installation.created` handler switch.

3. **blocker — Proposed SQL `ON CONFLICT`; FR-6:** The conflict branch never assigns `started_at`, so an existing row retains the prior attempt's timestamp. This directly violates the requirement for a fresh `started_at` belonging to the dispatch-failed attempt.

4. **blocker — Proposed SQL binds; status constants and FR-6:** The method binds `SNAPSHOT_STATUS_DEGRADED`, a legacy value with no current writer, while FR-6 and the proposed tests require `failed`. The implementation and tests cannot both pass.

5. **blocker — Design Decision 2 and Proposed SQL; admin snapshot reader:** Writing `completed_at = NULL` for a `failed` row violates `snapshot_status`'s terminal-row invariant and makes the admin page panic at `completed_at.expect(...)`. The claim that readers ignore this field on failed rows is contradicted by the reader inventory.

6. **major — Front matter `depends_on`, Key Points, and Dependencies; sub-issue ordering:** `depends_on: []` and the claim that this slice is independent of seam 0003 contradict the locked requirement that CH-003 land before the CH-005 reset. This reset extends the `members_removed` state introduced by CH-003.

7. **major — `merge_strategy` and Dependencies; stack ledger:** The plan names stack HEAD `4e7d12c9a`, but PR #2035 and the current checkout are at `4e7d21c9a`. The stated base is not the recorded stack state.

8. **major — Discovery Summary and integration-test scope; existing test inventory:** `failed_rerun_never_shows_prior_runs_removed_count` does not seed a completed run or nonzero progress; it starts a row and then checks that an already-zero removed count remains zero. It cannot distinguish preserve from reset semantics, so the plan's assertion that the locked byte-identical `record_failed` behavior is already covered is false.

9. **major — Test Plan commands 2 and 4; testing and acceptance-gate norms:** The direct integration test command omits `--features integration`, and the cargo-agent command omits `RUN_INTEGRATION=1`. Both specified verification paths compile away the integration tests instead of exercising the new contract.

10. **major — Test Plan SQL verification; database instructions:** Adding a runtime SQL string still requires `cargo sqlx prepare --workspace -- --tests --features integration` and confirmation of a zero `.sqlx` diff. Declaring preparation unnecessary violates the exact SQL-change rule.

11. **major — Proposed test 3; repository constant:** The test requires a stored reason of at most 1000 bytes, but `MAX_FAILURE_REASON_LEN` is 2000 bytes and the proposed method passes that constant to the truncation helper. A 3000-byte euro-sign input will not satisfy the proposed assertion.

12. **major — Proposed test 1 and Identified Risks; Postgres clock behavior:** The test specification compares adjacent DB timestamps without backdating, while the risk table claims the seed is backdated and the context records frequent equal `now()` values. The stated test can fail even after a correct fresh-timestamp upsert.

13. **major — Missing `Planned Commits` section; seam-plan format:** This implementation plan has the default one commit slot but no required Planned Commits table mapping scope, files, and a runnable verification command.

14. **minor — Test Plan command 3; documentation instructions:** `cargo doc --no-deps -p tempo-db` is not the required `cargo doc --no-deps --workspace` verification for touched doc comments.

15. **minor — Proposed test 1; integration-test inventory:** GitHub ID `910007` is already used by `failed_rerun_never_shows_prior_runs_removed_count`, contradicting the plan's claim that the new tests continue the sequence.

16. **minor — Front matter `description`; seam-plan voice rule:** The description uses first-person phrasing (`I will`, `I land`) instead of the required impersonal artifact voice.
