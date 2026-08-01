REQUEST_CHANGES — The proposed operation violates FR-6, breaks an existing terminal-row reader, rewires the wrong production path, and bypasses required process gates.

1. **blocker — `Proposed Code Changes` SQL; FR-6 requires a fresh `started_at`:** The conflict branch never assigns `started_at`, so an existing row retains the prior run's timestamp. This directly defeats the reset contract and makes the first proposed test fail.

2. **blocker — `Proposed Code Changes` binds; repository constants and FR-6 require `status = failed`:** The method binds `SNAPSHOT_STATUS_DEGRADED`, a legacy value that no current writer produces, while every proposed test expects `SNAPSHOT_STATUS_FAILED`.

3. **blocker — Design Decision 2; `admin.rs:snapshot_status` expects `completed_at` on failed rows:** The proposed failed row has `completed_at = NULL`, but the admin reader executes `completed_at.expect(...)` for `failed`, causing that surface to panic.

4. **blocker — `Seam Boundary` and `onboarding.rs` change; the context pack identifies this as an in-progress-run failure path:** Replacing its `record_failed` call resets progress that the retry banner intentionally displays, rather than handling a pre-run dispatch failure. The locked sequence assigns the later caller change to `installation.created`, which currently has no snapshot-state failure writer.

5. **blocker — front matter `tier: 2` / `requires_human_approval: false`; locked Approval Tiers:** The plan changes the database state produced by an existing user action and lies in a behavior-touching epic area, both explicitly Tier 3. Omitting the mandatory human plan and report gates violates the locked process.

6. **major — `Discovery Summary` and `key_points`; complete existing-test inventory:** `failed_rerun_never_shows_prior_runs_removed_count` starts a row and immediately fails it; it does not seed a completed run or nonzero progress and therefore does not pin conflict-branch preservation. The plan's claim that preservation is already covered is false, leaving the locked requirement that `record_failed` preserve semantics remain covered unmet.

7. **major — `Test Plan` SQLx rationale; `docs/web/database.md`:** The plan says `cargo sqlx prepare` is unnecessary because the new query is runtime SQL. Repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings, even when the expected cache diff is empty.

8. **major — `Test Plan` integration commands; `docs/web/testing.md` and root `AGENTS.md`:** The direct test command omits `--features integration`, and the changed-test gate omits `RUN_INTEGRATION=1`. The context pack says the DB integration suite compiles away without those gates, so these commands do not execute the planned acceptance coverage.

9. **major — `merge_strategy` and `Dependencies`; stack ledger:** Both fields name base SHA `4e7d12c9a`, but PR #2035 and current checkout HEAD are exactly `4e7d21c9a`. The submitted branch point and stack-base claims are therefore false.

10. **major — `depends_on: []`, `key_points`, and `Dependencies`; locked sub-issue ordering:** The plan calls this seam independent of seam 0003 while also stacking on its branch and extending the `members_removed` reset semantics introduced there. The master plan explicitly requires CH-003 to land before this reset slice.

11. **major — proposed multibyte truncation test; repository constant:** The test expects the stored reason to be at most 1000 bytes, but `MAX_FAILURE_REASON_LEN` is 2000 bytes. A 3000-byte euro-sign input is truncated to a whole-character value near the 2000-byte cap, so the stated assertion is wrong.

12. **major — missing `Planned Commits` section; seam-plan format:** Every implementation seam plan requires a Planned Commits table with one row per commit slot, including scope, files, and a runnable verification command. This implementation plan has no such table.

13. **major — `Test Plan` documentation command; `docs/web/documentation.md`:** The plan runs `cargo doc --no-deps -p tempo-db`, while the prescribed verification is `cargo doc --no-deps --workspace` with touched-file warnings inspected. The submitted command does not satisfy the repository documentation gate.

14. **minor — front matter `summary`/`key_points` and `Tier Rationale`; proposed file changes:** These fields say the seam adds only a method and tests and has no production caller, but the body and `expected_files` add an onboarding production caller. The skim index and gate rationale do not describe the submitted boundary.

15. **minor — first proposed integration test ID; complete test inventory:** GitHub ID 910007 is already used by `failed_rerun_never_shows_prior_runs_removed_count`, so the proposed sequence does not continue the established IDs as claimed.

16. **minor — first test specification versus `Identified Risks`:** The test steps say only to capture the completed state before dispatch, while the risk table says the seeded row is backdated by a fixed interval. These are different test procedures, and the former retains the documented same-microsecond flake risk even if `started_at` were reset.

17. **minor — Design Decision 1 call-site inventory; complete call-site list:** It names `onboarding.rs:634` as an existing `record_failed` call, but the authoritative location is `onboarding.rs:644`; the only other production call is `sync_org_members.rs:132`.

18. **minor — front matter `description`; seam-plan voice rule:** The description uses first-person phrases (`I will`, `I land`), although the required artifact voice is impersonal.
