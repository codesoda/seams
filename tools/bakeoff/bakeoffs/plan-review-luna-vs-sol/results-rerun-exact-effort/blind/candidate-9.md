REQUEST_CHANGES — The plan violates locked dispatch semantics, proposes SQL that cannot satisfy FR-6, and omits required process gates.

1. **blocker — Seam Boundary and `crates/api/src/routes/onboarding.rs`; the context pack identifies `onboarding.rs:644` as a mid-flight failure path with recorded progress:** Replacing `record_failed` there with the reset operation destroys the counters used by the retry banner. The later `installation.created` handler is the dispatch-before-start caller defined by CH-005, and it currently calls no snapshot-state writer.

2. **blocker — Proposed SQL `ON CONFLICT`; FR-6 requires a fresh `started_at` for the failed attempt:** The update branch never assigns `started_at`, so an existing row retains the prior run's timestamp. This contradicts the method's stated contract and makes the completed-run reset test fail.

3. **blocker — Proposed SQL bind list; FR-6 requires `status = failed`:** The method binds `SNAPSHOT_STATUS_DEGRADED`, a legacy value that the context pack says no current writer produces. Both status assertions described in the test plan therefore fail.

4. **blocker — Design Decision 2 and proposed SQL; `admin.rs:snapshot_status` expects `completed_at` on every `failed` row:** Writing `status = failed` with `completed_at = NULL` makes the admin serializer panic at `completed_at.expect("terminal snapshot rows carry completed_at")`. The claim that readers ignore this field on failed rows is contradicted by the context pack.

5. **blocker — `tier`, `tier_rationale`, `requires_human_approval`, and Tier Rationale and Gates; locked Approval Tiers:** This seam changes database state after an onboarding action and is in a behavior-touching epic area, which is Tier 3 with human approval before implementation and commit. The Tier 2 rationale is also internally inconsistent because it claims no production caller while the seam explicitly changes one.

6. **major — `depends_on`, key point 2, Production Deploy Safety, and Dependencies; locked sub-issue ordering:** CH-003 must land before this reset slice because the reset extends CH-003's column and semantics, but the plan declares no seam dependency and calls the slice independent. Stacking on CH-003's branch does not make those process claims true.

7. **major — Discovery Summary and test scope; locked requirement that `record_failed` preserve-progress semantics remain covered:** The existing `failed_rerun_never_shows_prior_runs_removed_count` test starts a row, fails it, and checks an already-zero removed count; it does not seed nonzero completed progress or prove preservation. The plan's claim that this test already covers a completed-run conflict is false, so omitting a preserve-semantics test leaves a locked contract uncovered.

8. **major — Third proposed integration test; repository constant is `MAX_FAILURE_REASON_LEN = 2000` bytes:** The plan expects `"€".repeat(1000)` to be stored in at most 1000 bytes, while reuse of the actual helper and constant permits 1998 bytes. The proposed test contradicts the implementation it specifies.

9. **major — `merge_strategy` and Dependencies; stack HEAD in the context pack:** The plan names `4e7d12c9a`, but PR #2035 and the current checkout are at `4e7d21c9a`. The incorrect base SHA appears in both stack instructions.

10. **major — Test Plan and Discovery Summary; `docs/web/database.md` SQL-change rule:** A new runtime `sqlx::query` still requires `cargo sqlx prepare --workspace -- --tests --features integration` and verification of a zero `.sqlx` diff. The plan explicitly omits that required check.

11. **major — Test Plan verification commands; integration-test process norms:** The direct database test command omits `--features integration`, and the acceptance command omits `RUN_INTEGRATION=1`; the context pack says the tests compile away without those gates. These commands can report green without executing the new integration tests.

12. **major — Missing Planned Commits section; seam-plan format:** Every implementation seam plan requires a Planned Commits table with scope, files, and a runnable verification command for each commit slot. This implementation plan has no such table despite the default single commit slot.

13. **minor — Test Plan documentation command; `docs/web/documentation.md`:** The required command is `cargo doc --no-deps --workspace`, not `cargo doc --no-deps -p tempo-db`. The proposed command does not satisfy the documented verification norm.

14. **minor — Proposed integration-test IDs; complete test inventory:** GitHub ID `910007` is already used by `failed_rerun_never_shows_prior_runs_removed_count`, so the claim that the new tests continue the sequence is false.

15. **minor — Front-matter `description`; seam-plan format:** “I will add” violates the required impersonal artifact voice.
