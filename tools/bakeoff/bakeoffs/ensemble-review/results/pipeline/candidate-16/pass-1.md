REQUEST_CHANGES — The plan violates the locked threshold, clock, rollout, two-site coverage, observability, and end-to-end contracts.

1. **blocker — Design Decision 1 and Proposed Code Changes; CH-004 locks a 12-hour named constant with no config or env plumbing:** The plan implements a 24-hour default plus `TEMPO_SNAPSHOT_MAX_AGE_HOURS`, so it both serves snapshots 12–24 hours old and adds explicitly forbidden configuration. Its proposed 13-hour stale tests cannot pass against the stated default.

2. **blocker — Design Decision 2 and “Call sites unchanged”; FR-6 requires one caller-captured clock read shared by the served-path decision and label:** Independent `Utc::now()` calls inside `selector_source` and the handler’s later `should_serve_local` call can straddle the threshold and emit a label for a path that is not served. Back-to-back execution does not satisfy the structural non-divergence invariant.

3. **blocker — Production Deploy Safety; seam 0006’s report requires production schedule activation, one completed 6-hour cycle, and recorded evidence before merge:** Stacked ancestry and a shared image tag prove only that the cadence code is present, not that a manually dispatched production deploy has occurred, Temporal has applied the schedule, or a cycle has completed. The assertion that no separate merge gate or deploy evidence is needed directly contradicts the binding dependency constraint.

4. **major — Design Decision 5 and `self_onboarding.rs:491`; CH-004 requires `None => !local_is_empty` to remain byte-unchanged at recorded line 419:** The plan changes the missing-row arm to `None => false`, altering an explicitly preserved legacy behavior and citing the wrong source line.

5. **major — Design Decision 3 and Test Plan; CH-004 resolves threshold ambiguity toward the live path:** The plan treats exactly 12 hours as fresh even though the locked fail-safe rule requires live fallback, contradicting its own summary that says “12+ hours.” The listed 11-hour and 13-hour cases do not test the exact boundary.

6. **major — Proposed Code Changes, “Call sites unchanged”; settings selector cache contract:** `list_settings_team_suggestions` returns a cached local list for up to 20 minutes before loading snapshot state or invoking either helper. Leaving that call site unchanged permits local-only results after the snapshot crosses 12 hours, violating read-time staleness at the second decision site.

7. **major — Integration Test Plan; FR-5 requires stale coverage at both decision sites:** The plan explicitly omits a settings stale test, and `settings_local_selector_integration_tests.rs` currently has no live-fallback test of any kind. Shared-helper unit tests and an onboarding route test do not meet the route-specific requirement.

8. **major — `selector_source` reason match; repository contract defines running first-sync rows as `degraded`:** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED => stale` relabels every non-failed fallback, including running snapshots, and retires the operationally distinct `degraded` state. Existing dashboards track that state as expected-transient, so this is not a valid simplification.

9. **major — `expected_files` and Proposed Code Changes; the context pack lists the complete fallback-label contract surfaces:** `selector_metrics.rs` rejects untracked reasons and `selector_schema.rs` drops events that cannot parse, so the proposed `stale` label would be neither counted nor exported. The plan also omits the exact observability contract snapshot, selector rustdoc, ops runbook, dashboard, and alert reason sets, all of which remain limited to `failed`, `degraded`, and `empty`.

10. **major — Discovery Summary and Unit Test Plan; existing completed-status fixtures have `completed_at: None`:** The new helper logic makes both existing completed tests choose live, contrary to their assertions that local is served. The claims that all existing unit tests remain unchanged and green conflict with both the proposed code and the new `completed_at = None` stale case.

11. **major — Bugatti stale detour; selector and mock facts:** The probe uses `membership_source = 'github'`, but the local selector serves only `'user_orgs'`; the backdate targets misspelled slug `tempohq-tset`, so it updates no snapshot; and `tempo-test-contributor` is absent from the live members mock, which contains only owner and maintainer. The fresh control, stale transition, and claimed live assertion therefore cannot establish the intended behavior.

12. **major — Discovery Summary and Slow-path coverage; `manager-invites-collaborators.test.toml` never touches snapshot state:** The claim that this suite already asserts stale fallback is false, so retaining it does not provide the stated manager-surface stale regression coverage.

13. **major — `expected_files` and Bugatti plan; `docs/web/testing.md:66-70` requires inventory updates for material suite expansion:** The proposed stale seed/backdate/restore detour materially expands `selected-member-invite-lifecycle.test.toml`, but `agent-tests/README.md` is absent from the seam boundary and expected files.

14. **major — Front matter `merge_strategy` and Dependencies branch-cut instruction; recorded seam 0006 HEAD is `8b31f07d2`:** Both branch-base references use `8b31f0d72`, contradicting the authoritative SHA and the plan’s own correct SHA elsewhere.

15. **minor — Identified Risks cadence row; canonical decision-level values are exact:** `agent choice` is not one of `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.
