REQUEST_CHANGES — The plan violates locked FR-5 and FR-6 behavior, omits required coverage, and removes the binding production-ordering gate.

1. **blocker — Design Decision 1 / Proposed Code Changes:** The plan sets `SNAPSHOT_MAX_AGE_HOURS` to 24 and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`; CH-004 locks the threshold to 12 hours as a named code constant and explicitly forbids config, env, or DB plumbing. The proposed default would continue serving snapshots from 12 through 24 hours and contradicts the plan's 13-hour stale tests.

2. **blocker — Design Decision 2 / Proposed Code Changes:** The plan takes separate `Utc::now()` reads inside `selector_source` and `should_serve_local`, while both route handlers also call the helpers separately. FR-6 requires one caller-captured clock read shared by the served-path decision and emitted label, so unchanged signatures and call sites permit path/label divergence at the boundary.

3. **blocker — Production Deploy Safety:** Stacked ancestry does not prove that seam 0006's Temporal schedule is live in production; production deploy is manual and schedule activation occurs only on a later worker pass. Seam 0006 imposes a binding pre-merge gate requiring production verification of the applied schedule and one completed 6-hour cycle, directly contradicting the claim that no deploy-verification evidence is needed.

4. **major — Design Decision 5 / `should_serve_local`:** The plan changes `None => !local_is_empty` to `None => false`, although the master plan requires the missing-row branch to stay byte-unchanged. This changes selector behavior outside stale completed snapshots and expands the seam beyond FR-5.

5. **major — Design Decision 3 / Test Plan:** The plan treats an exactly 12-hour-old snapshot as fresh and has no exact-12h test, while the locked ambiguity rule resolves toward the live path. The proposed `<=` comparison implements the prohibited boundary behavior.

6. **major — Integration Test Plan / `expected_files`:** FR-5 requires stale coverage at both `list_team_suggestions` and `list_settings_team_suggestions`, but the plan explicitly omits settings route coverage and omits `crates/api/tests/settings_local_selector_integration_tests.rs`. Shared helper tests do not satisfy the locked requirement for each decision site.

7. **major — `selector_source` reason match:** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED` labels running first-sync rows as `stale` and removes the existing `degraded` classification. The repository contract reserves `degraded` for those rows and operations track it as expected-transient, so this is an unrelated observability regression.

8. **major — Discovery Summary / Unit Test Plan:** The claim that existing selector unit tests remain green unchanged is false: their `snapshot(status)` helper gives completed rows `completed_at: None`, which the proposed logic sends to stale fallback. Both existing completed-status assertions would fail unless their fixtures or semantics change.

9. **major — Bugatti stale detour, seed probe:** The probe uses `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The fresh-control row therefore cannot appear, so the detour cannot establish fresh-local versus stale-live behavior.

10. **major — Discovery Summary / Slow-path tests:** `manager-invites-collaborators.test.toml` never touches snapshot state and has no stale-fallback assertion, contrary to the plan's claim that it supplies existing manager-surface stale coverage. Running it cannot provide the stated regression evidence.

11. **major — Bugatti changes / `expected_files`:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its `agent-tests/README.md` inventory row in the same seam. The plan omits that mandatory file and obligation.

12. **major — `merge_strategy` / Dependencies:** The branch point is twice written as `8b31f0d72`, but seam 0006's exact HEAD is `8b31f07d2`. The plan therefore gives an invalid base SHA despite citing the correct commit elsewhere.

13. **minor — Identified Risks, cadence row:** The decision level `agent choice` is not one of the canonical exact values; this risk requires `Agent must confirm with user` because the prior seam's binding production gate cannot be waived by the agent.

14. **minor — Identified Risks / Bugatti restore:** An ordinary restore step does not address failure during the detour: an assertion failure before step 5 prevents cleanup and leaves the shared rows mutated. The risk's `Addressed` status is unsupported by any guaranteed teardown mechanism.
