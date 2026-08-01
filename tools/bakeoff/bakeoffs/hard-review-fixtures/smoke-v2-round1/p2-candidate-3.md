REQUEST_CHANGES — The plan violates locked FR-5/FR-6 decisions, proposes code that does not compile, omits required coverage, and does not satisfy the production-ordering gate.

1. **blocker** — **Anchor:** `Design Decisions 1` and `Proposed Code Changes`; the master plan locks the threshold at 12 hours, but the proposed constant is `SNAPSHOT_MAX_AGE_HOURS: i64 = 24`. **Why it matters:** The implementation contradicts the plan summary, and the proposed 13-hour stale tests would exercise the fresh path.

2. **blocker** — **Anchor:** `Proposed Code Changes` / `selector_source`; the proposed match has only guarded `Some(s)` arms and no unguarded `Some(_)` arm. **Why it matters:** Rust does not treat complementary guards as exhaustive, so this match does not compile.

3. **blocker** — **Anchor:** `Design Decisions 2` and `Proposed Code Changes`; FR-6 requires one caller-captured clock read shared by the served-path decision and label, while the plan calls `Utc::now()` independently inside each helper and leaves both call sites unchanged. **Why it matters:** A threshold crossing between calls can emit a label that disagrees with the path actually served.

4. **blocker** — **Anchor:** `Production Deploy Safety`; seam 0006 requires recorded evidence before merge that its schedule is active in production and has completed one 6-hour cycle, but the plan says ancestry removes the need for deploy-verification evidence. **Why it matters:** Production is manually dispatched and schedule activation occurs only after a worker pass, so merge ancestry cannot satisfy the binding rollout gate.

5. **blocker** — **Anchor:** `Test Plan` / Integration; FR-5 requires stale coverage at both selector decision sites, but the plan explicitly omits a settings stale test and excludes `crates/api/tests/settings_local_selector_integration_tests.rs` from `expected_files`. **Why it matters:** The settings serving path remains unverified despite having its own repository lookup and route handler.

6. **blocker** — **Anchor:** `Bugatti — stale detour`, step 1; the probe is seeded with `membership_source = 'github'`, while the local selector serves only `membership_source = 'user_orgs'`. **Why it matters:** The fresh control cannot find the probe, so the proposed end-to-end stale-path test is invalid.

7. **major** — **Anchor:** `Design Decisions 1`, `Seam Boundary`, and `Rollback`; the locked decision requires a named code constant with no config or environment plumbing, but the plan adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS` and relies on raising it for rollback. **Why it matters:** This introduces an explicitly forbidden operational contract and expands the seam beyond approved scope.

8. **major** — **Anchor:** `Design Decisions 3` and Unit Test Plan; the master plan resolves threshold ambiguity toward the live path, but the plan treats exactly 12 hours as fresh with `<=`. **Why it matters:** The listed tests omit an exact-12-hour case despite claiming to pin the boundary, so the locked fail-safe behavior is both reversed and untested.

9. **major** — **Anchor:** `Design Decisions 5` and `should_serve_local`; the master plan requires the missing-row arm `None => !local_is_empty` to remain byte-unchanged, but the plan changes it to `None => false`. **Why it matters:** This adds an unapproved serving-behavior change for organizations with no snapshot row.

10. **major** — **Anchor:** `Proposed Code Changes` / fallback-reason match; the plan labels every non-failed snapshot as `stale` and retires `degraded`, while `degraded` specifically identifies running first-sync rows and is tracked by operations. **Why it matters:** Expected-transient first-sync fallback would be misclassified as age-based staleness and existing dashboard semantics would regress.

11. **major** — **Anchor:** `Proposed Code Changes` / “No observability-file change”; `record_selector_fallback` returns early for reasons outside `TRACKED_FALLBACK_REASONS`, whose complete list is `failed`, `degraded`, and `empty`. **Why it matters:** The new `stale` fallback would emit no counter, contrary to the plan's observability claim, and `crates/api/src/observability/selector_metrics.rs` is missing from `expected_files`.

12. **major** — **Anchor:** `Discovery Summary` and Unit Test Plan; existing completed-status tests use a helper whose `completed_at` is `None`, while the proposed logic treats completed rows with `completed_at = None` as stale. **Why it matters:** The claim that existing unit tests remain unchanged and green is false.

13. **major** — **Anchor:** `Discovery Summary` and Slow-path Test Plan; the plan claims `manager-invites-collaborators.test.toml` already covers stale fallback, but that suite never touches snapshot state and has no stale assertion. **Why it matters:** The plan counts a regression run as evidence it cannot provide.

14. **major** — **Anchor:** `Bugatti — stale detour` and `expected_files`; materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its `agent-tests/README.md` inventory row in the same seam. **Why it matters:** The required documentation change is absent from both the proposed changes and expected files.

15. **major** — **Anchor:** front-matter `merge_strategy` and `Dependencies`; seam 0006's authoritative SHA is `8b31f07d2`, but both branch-cut references use `8b31f0d72`. **Why it matters:** The plan identifies the wrong stack base and contradicts its own Discovery Summary.

16. **major** — **Anchor:** `Identified Risks` / Bugatti cleanup; the only restore operation is a later test step after assertions that may fail. **Why it matters:** The plan provides no cleanup path that runs when the detour fails mid-sequence, so it does not address the stated contamination risk.

17. **minor** — **Anchor:** `Design Decisions 5`; the plan locates the missing-row branch at `self_onboarding.rs:491`, while the recorded revision places it at line 419. **Why it matters:** The implementation anchor is incorrect.

18. **minor** — **Anchor:** `Identified Risks` / cadence row; the decision level is `agent choice`, but the canonical allowed values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`. **Why it matters:** The risk record does not conform to the required process vocabulary.
