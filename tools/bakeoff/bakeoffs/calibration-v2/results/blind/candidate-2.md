REQUEST_CHANGES — The plan violates FR-6, breaks an existing terminal-row reader and mid-run failure path, misclassifies the seam, and omits required verification and process obligations.

1. **blocker — Proposed Code Changes (`record_dispatch_failed`) / FR-6:** The conflict branch never assigns `started_at`, so an existing row retains the prior run’s timestamp instead of receiving the fresh failed-attempt timestamp required by FR-6. The method therefore does not implement its stated reset contract.

2. **blocker — Proposed Code Changes (`record_dispatch_failed`) / FR-6 and status constants:** The method binds `SNAPSHOT_STATUS_DEGRADED`, while FR-6 requires `status = failed` and the repository record says `degraded` is legacy with no current writer. This also directly contradicts the proposed tests’ `SNAPSHOT_STATUS_FAILED` assertions.

3. **blocker — Design Decision 2 / `admin.rs:snapshot_status`:** The plan writes `completed_at = NULL` for a failed row and claims readers ignore that field, but the admin reader executes `completed_at.expect(...)` for every `failed` row. Surfacing this state would panic the admin route.

4. **blocker — Seam Boundary and `onboarding.rs:644` / authoritative call-site description:** The plan says this path represents a run that never started, but it is a mid-flight failure path whose preserved counters drive the retry banner. Replacing `record_failed` there resets user-visible progress and is not the “equivalent” write claimed by the tier and deploy-safety sections.

5. **blocker — `tier`, `requires_human_approval`, and Tier Rationale / locked Approval Tiers:** This behavior-touching CH-005 seam is Tier 3, and its proposed production call-site change alters the database after a user action. `tier: 2`, `requires_human_approval: false`, and auto-proceed omit both mandatory human approval gates.

6. **blocker — Discovery Summary and test scope / locked CH-005 test obligation:** The plan claims `failed_rerun_never_shows_prior_runs_removed_count` covers preserve-progress behavior over a completed run, but the exact test starts a run, immediately fails it, and only checks a zero removed count. Leaving existing tests unmodified does not cover the locked byte-identical preserve-progress conflict semantics.

7. **major — `depends_on`, key points, and Dependencies / locked sub-issue ordering:** The plan declares no seam dependency and calls the slice independent of seam 0003, although CH-003 must land first and this reset extends CH-003’s `members_removed` semantics. Its own stack-base declaration also contradicts that independence claim.

8. **major — `merge_strategy` and Dependencies / stack ledger:** Both locations name base SHA `4e7d12c9a`; the exact PR #2035 head and current checkout SHA is `4e7d21c9a`. The plan is anchored to a nonexistent recorded stack state.

9. **major — Test Plan (`cargo sqlx prepare`) / `docs/web/database.md`:** The plan says runtime SQL requires no SQLx re-verification, but repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings. The mandatory zero-diff check is absent.

10. **major — Test Plan (commands 2 and 4) / integration-test gates:** The direct cargo test omits `--features integration`, and the changed-test acceptance command omits `RUN_INTEGRATION=1`. Under the documented gates, both commands can compile away the database integration tests instead of exercising the new contract.

11. **major — Proposed test 3 / repository failure-reason constant:** The test requires the stored reason to be at most 1000 bytes, but `MAX_FAILURE_REASON_LEN` is exactly 2000 bytes and the method reuses it. A 3000-byte euro-sign input will be truncated near 2000 bytes, so this test’s stated bound is false.

12. **major — Test Plan (command 3) / documentation verification norm:** `cargo doc --no-deps -p tempo-db` is not the required `cargo doc --no-deps --workspace` verification command. The plan therefore omits the mandated workspace documentation check.

13. **major — Artifact structure / seam-plan format:** This implementation plan has no Planned Commits table, although one row per commit slot with scope, files, and a runnable verification command is mandatory. The absent `commit_slots` field defaults to one and does not waive the table.

14. **minor — Proposed tests / complete test inventory:** Test 1 reuses github_id `910007`, which already belongs to `failed_rerun_never_shows_prior_runs_removed_count`; it does not continue the suite’s sequential IDs as claimed.

15. **minor — Design Decision 1 / complete call-site list:** The plan cites `onboarding.rs:634` as an existing `record_failed` call site, but the exact call site is line 644. This is inconsistent with both the context record and the plan’s other references.

16. **minor — Proposed test 1 versus Identified Risks:** The specified test sequence contains no timestamp backdating step, while the risk table claims the completed row is backdated to avoid equal Postgres `now()` values. As written, the test procedure and its determinism justification are inconsistent.

17. **minor — front-matter `description` / seam-plan voice rule:** The description uses first-person “I will,” despite the required impersonal artifact voice.
