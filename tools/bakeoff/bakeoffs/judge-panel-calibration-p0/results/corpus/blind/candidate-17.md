REQUEST_CHANGES — The plan violates locked serving, observability, coverage, and deployment contracts and specifies end-to-end checks that cannot pass against the recorded fixtures.

1. **blocker — Design Decision 1, Proposed Code Changes, and `key_points`; the master plan locks a 12-hour named constant and explicitly forbids config or env plumbing:** The proposed default is `24`, and `TEMPO_SNAPSHOT_MAX_AGE_HOURS` is an out-of-scope override. At the proposed default, the 13-hour stale tests would still serve local data.

2. **blocker — Production Deploy Safety and Dependencies; seam 0006’s binding report requires production schedule activation plus one completed 6-hour cycle, with evidence recorded before this seam merges:** Stacked ancestry and a shared image do not satisfy that gate because production deploys are manual and the Temporal schedule is applied only after a worker pass. The claim that no deploy-verification evidence is needed directly contradicts the required ordering.

3. **blocker — Design Decision 2 and “Call sites unchanged”; FR-6 requires one caller-captured clock read shared by the served-path decision and its label:** Independent `Utc::now()` reads in `selector_source` and `should_serve_local` can straddle the threshold, so the emitted label and actual path can diverge. “Cannot meaningfully straddle” does not satisfy the structural non-divergence invariant.

4. **major — Design Decision 5 and the proposed `None => false`; the locked missing-row arm at `self_onboarding.rs:419` must remain byte-unchanged as `None => !local_is_empty`:** This changes legacy no-row serving behavior outside FR-5. The plan also anchors the arm at line 491, contrary to the recorded revision.

5. **major — Design Decision 3 and Unit Test Plan; the master plan resolves threshold ambiguity toward the live path:** The plan instead serves local data at exactly 12 hours and provides only 11-hour and 13-hour cases, despite claiming boundary coverage. Its summary’s “12+ hours” wording also contradicts its chosen exactly-12-hour behavior.

6. **major — Proposed Code Changes’ unchanged settings call site; `list_settings_team_suggestions` returns a cached response for up to 20 minutes before reading snapshot state:** A local response cached just before the threshold can continue serving local-only results after 12 hours, violating FR-5 at the settings decision site. Helper-only changes do not address that bypass.

7. **major — Integration Test Plan; FR-5 explicitly requires stale coverage at both onboarding and settings decision sites:** The plan rejects a settings stale test even though `settings_local_selector_integration_tests.rs` has no live-fallback test of any kind. Shared-helper tests do not prove the settings route’s cache and serving behavior.

8. **major — Proposed `stale` label and `expected_files`; the recorded metrics, telemetry enum, exact contract snapshot, ops guide, dashboard, and alert accept only `failed`, `degraded`, and `empty`:** As planned, stale fallbacks are ignored by `record_selector_fallback`, and structured events are dropped by `SelectorFallbackReason::try_from`. The plan omits `selector_metrics.rs`, `selector_schema.rs`, `selector_observability_contract_tests.rs`, `docs/ops/member-sync-selector.md`, and both monitoring artifacts, and it leaves `selector_source`’s exact rustdoc contract stale.

9. **major — Proposed `selector_source` match; the existing `degraded` reason is the defined label for running first-sync rows:** `Some(s) if s.status != FAILED => stale` relabels every running snapshot as stale and retires an ops-significant transient category. This breaks dashboards and runbook routing independently of adding a completed-snapshot stale reason.

10. **major — Discovery Summary and Unit Test Plan; the existing `snapshot(status)` helper always sets `completed_at: None`:** Under the proposed completed-plus-`None` fallback rule, both existing completed-status tests stop serving local and fail. The claim that existing unit tests remain unchanged and green is false.

11. **major — Bugatti seed probe; the local selector serves only `membership_source = 'user_orgs'`:** The planned probe uses `membership_source = 'github'`, so the fresh-control row cannot appear and the detour fails before testing staleness.

12. **major — Bugatti backdate step; the authoritative org slug is `tempohq-test`:** The query uses `tempohq-tset`, so it updates no target snapshot and does not create a stale state.

13. **major — Bugatti stale assertion; the live GitHub mock contains only `tempo-test-owner` and `tempo-test-maintainer`:** `tempo-test-contributor` is a local outside collaborator and cannot appear from the live path, so the asserted proof of fallback is impossible.

14. **major — Discovery Summary and Slow-path plan; `manager-invites-collaborators.test.toml` never touches snapshot state and has no stale assertion:** Running it as “existing stale coverage” supplies no evidence for the behavior this seam changes.

15. **major — `merge_strategy` and Dependencies branch-cut instruction; the authoritative seam-0006 HEAD is `8b31f07d2`:** Both branch-point references use the different SHA `8b31f0d72`, contradicting the correct SHA elsewhere in the same plan.

16. **minor — `expected_files` and Bugatti expansion; `docs/web/testing.md:66-70` requires the `agent-tests/README.md` inventory row to change with a materially expanded suite:** The required README file and obligation are absent.

17. **minor — Identified Risks decision-level column; the canonical values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`:** The cadence row uses the noncanonical value `agent choice`.

18. **minor — Discovery Summary’s seam-0006 evidence; the context pack records the commit, branch, PR, and deployment constraint but no green-CI evidence:** The assertion that PR #2049 is “CI green” is unsupported by the authoritative process record. (unverified)
