REQUEST_CHANGES — The plan violates locked FR-5/FR-6 behavior, omits required coverage at both decision sites, contains impossible Bugatti assertions, and lacks production evidence before merge.

1. **blocker — Design Decision 1 and Proposed Code Changes; CH-004 locks a 12-hour threshold with no config or env plumbing:** The plan implements a 24-hour default plus `TEMPO_SNAPSHOT_MAX_AGE_HOURS` environment override, directly contradicting the locked constraint. Its proposed 13-hour stale tests cannot pass against the stated default.

2. **blocker — Design Decision 2 and "Call sites unchanged"; FR-6 requires one caller-captured clock read shared by the serving decision and label:** Independent `Utc::now()` calls inside `selector_source` and the handler's later decision can straddle the threshold, causing the label to diverge from the serving decision and violating the structural non-divergence invariant.

3. **blocker — Integration Test Plan; FR-5 explicitly requires stale coverage at both decision sites:** The plan adds only onboarding coverage and explicitly declines a stale test in `settings_local_selector_integration_tests.rs`, omitting the required second decision site coverage.

4. **blocker — Production Deploy Safety; seam 0006's constraint requires production schedule activation with recorded evidence before merge:** Stacked ancestry and shared image tag prove only that the cadence code is present, not that a manually dispatched production deploy has occurred, Temporal has applied the schedule, or a cycle has completed. The plan explicitly states no such evidence is needed, directly contradicting the binding dependency constraint.

5. **major — Design Decision 3 and Test Plan; CH-004 resolves threshold ambiguity toward the live path:** The plan treats exactly 12 hours as fresh, but the locked rule requires live fallback at that boundary. The listed test cases (11-hour and 13-hour) do not test the exact 12-hour boundary condition.

6. **major — Design Decision 5 and `self_onboarding.rs:491`; CH-004 requires `None => !local_is_empty` to remain byte-unchanged at recorded line 419:** The plan changes the missing-row arm to `None => false`, altering an explicitly preserved legacy behavior and citing the wrong source line.

7. **major — Proposed Code Changes / `selector_source` reason match; repository contract defines running first-sync rows as `degraded`:** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED => stale` relabels every non-failed fallback, including running snapshots, and retires the operationally distinct `degraded` state. Existing dashboards track `degraded` as expected-transient, making this relabeling invalid.

8. **major — Proposed Code Changes and observability contract; stale label lacks tracking infrastructure:** `selector_metrics.rs` rejects untracked reasons and `selector_schema.rs` drops events that cannot parse. Introducing `stale` without updates to these systems, `selector_source` rustdoc, ops runbook, dashboard, and alert reason sets leaves stale events untracked or dropped. The authoritative reason set remains `failed`, `degraded`, and `empty`.

9. **major — Test Plan / Unit tests; `completed_at: None` logic breaks existing completed-status tests:** Existing completed-status fixtures have `completed_at: None`, and the new helper logic makes both tests choose live, contrary to their assertions that local is served. The claims that all existing unit tests remain unchanged and green directly conflict with the proposed code.

10. **major — Proposed Code Changes / "Call sites unchanged"; `list_settings_team_suggestions` cache contract violation:** This call site returns a cached local list for up to 20 minutes before loading snapshot state. Leaving it unchanged permits local-only results after the snapshot crosses 12 hours, violating read-time staleness at the second decision site.

11. **major — Bugatti stale detour; multiple impossible assertions:** The seed probe uses `membership_source = 'github'`, but the local selector serves only `'user_orgs'`, so the fresh-control assertion cannot establish local serving. The backdate query targets misspelled slug `tempohq-tset`, which will not match the authoritative organization slug `tempohq-test`, so the update will not affect the intended organization. The stale assertion requires `tempo-test-contributor` from live GitHub, but the complete mock response contains only `tempo-test-owner` and `tempo-test-maintainer`; the contributor exists only as a local outside-collaborator seed.

12. **major — Verification commands / manager-invites-collaborators; no stale fallback coverage:** The plan claims this suite already asserts stale fallback, but `manager-invites-collaborators.test.toml` never touches snapshot state and has no live-fallback assertion, providing no regression coverage for the claimed behavior.

13. **major — Proposed Files / Bugatti changes; `agent-tests/README.md` inventory update required:** The materially expanded `selected-member-invite-lifecycle.test.toml` requires a same-seam inventory-row update to `agent-tests/README.md`, which is absent from `expected_files` and all proposed changes. This contradicts `docs/web/testing.md:66-70` inventory requirements.

14. **major — Front matter `merge_strategy` and Dependencies branch-cut instruction; recorded branch SHA mismatch:** Both branch-base references use `8b31f0d72`, contradicting the authoritative seam 0006 HEAD recorded as `8b31f07d2`. The plan is not reproducibly pinned to the stated dependency.

15. **minor — Identified Risks cadence row; canonical decision-level values are exact:** `agent choice` is not one of the canonical values: `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.
