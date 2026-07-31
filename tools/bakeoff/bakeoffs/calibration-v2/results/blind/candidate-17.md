REQUEST_CHANGES — The plan contradicts the locked FR-5 threshold, clock invariant, deploy gate, and required two-site coverage.

1. **blocker — Design Decision 1 / Proposed Code Changes:** The master plan locks a 12-hour named constant with no config or environment plumbing, but the plan sets `SNAPSHOT_MAX_AGE_HOURS` to 24 and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`. This would serve snapshots from 12 through 24 hours old by default and introduces an explicitly forbidden operational override.

2. **blocker — Design Decision 3 / Test Plan:** The master plan resolves threshold ambiguity toward the live path, but the plan defines exactly 12 hours as fresh. The listed 11-hour and 13-hour tests do not test the exact boundary despite claiming to pin it.

3. **blocker — Design Decision 2 / Proposed Code Changes:** FR-6 requires one caller-captured clock read shared by the served-path decision and its label, while the plan has `selector_source` and `should_serve_local` read `Utc::now()` independently and leaves callers invoking both helpers. Those reads can straddle the threshold and emit a label for a path different from the one actually served.

4. **blocker — Production Deploy Safety:** Seam 0006's report requires production evidence that the new schedule is applied and one 6-hour cycle has completed before this seam merges, but the plan says stacked ancestry eliminates that gate. Production is manually dispatched and the Temporal schedule applies only after a worker pass, so code ancestry and a shared image tag do not establish the required live state.

5. **major — Design Decision 5 / `should_serve_local`:** The master plan requires the legacy `None => !local_is_empty` branch to remain byte-unchanged, but the plan changes it to `None => false`. This is an additional serving-contract change outside the seam's locked scope.

6. **major — Integration Test Plan / `expected_files`:** FR-5 explicitly requires stale coverage at both onboarding and settings decision sites, but the plan rejects a settings stale test as duplicative and omits `crates/api/tests/settings_local_selector_integration_tests.rs`. The settings suite currently has no live-fallback test of any kind, so shared unit coverage does not satisfy the route-level obligation.

7. **major — Proposed `selector_source` match:** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED` labels running first-sync rows as `stale` and retires `degraded`. The repository contract assigns `degraded` to those rows and operations tracks it as expected-transient, so this unrelated relabeling corrupts existing telemetry semantics.

8. **major — Discovery Summary / Unit Test Plan:** The plan says existing unit tests remain unchanged, but their completed-state helper sets `completed_at: None`, which the proposed logic treats as stale. Both existing completed-status tests assert local serving and would fail unless changed.

9. **major — Bugatti stale detour step 1:** The probe is seeded with `membership_source = 'github'`, while the local selector serves only `membership_source = 'user_orgs'`. The fresh-control assertion therefore cannot prove local serving because the probe is ineligible for the local path.

10. **major — Discovery Summary / Slow-path verification:** The plan claims `manager-invites-collaborators.test.toml` already covers stale fallback, but that suite never touches snapshot state and has no stale assertion. Treating it as existing stale coverage is false verification evidence.

11. **major — Bugatti changes / `expected_files`:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its `agent-tests/README.md` inventory row in the same seam, but the plan neither proposes nor lists that file. This violates the repository's documented test-maintenance rule.

12. **major — `merge_strategy` / Dependencies:** The branch-point SHA is written as `8b31f0d72`, while the authoritative seam-0006 commit is `8b31f07d2`; the plan also uses both spellings internally. The stated branch-cut command therefore does not identify the recorded dependency commit.

13. **minor — Identified Risks:** The cadence-ordering row uses `agent choice`, which is not one of the canonical exact decision-level values. Risk tables permit only `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.
