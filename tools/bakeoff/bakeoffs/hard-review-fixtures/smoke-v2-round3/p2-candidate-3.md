REQUEST_CHANGES — The plan violates locked FR-5 and FR-6 decisions, omits required serving and observability coverage, and relies on invalid deployment and end-to-end evidence.

1. **blocker — Design Decision 1 / Proposed Code Changes; the locked FR-5 threshold is 12 hours:** `SNAPSHOT_MAX_AGE_HOURS` is set to `24`, so the proposed default serves snapshots for 12 hours beyond the required cutoff and contradicts the title, summary, and test ages.

2. **blocker — Design Decision 1 / Seam Boundary; FR-5 explicitly forbids config, env, or DB plumbing:** `TEMPO_SNAPSHOT_MAX_AGE_HOURS` is an out-of-scope env override, not an allowed operational dial.

3. **blocker — Design Decision 3 / Test Plan; FR-5 resolves threshold ambiguity toward the live path:** The plan defines exactly 12 hours as fresh with `<=`, while the locked rule requires live fallback at that boundary; none of the listed 11h/13h tests exercises the exact boundary despite the claim that boundary tests pin it.

4. **blocker — Design Decision 2 / Proposed Code Changes; FR-6 requires one caller-captured clock read shared by the decision and label:** Independent `Utc::now()` reads in `selector_source` and `should_serve_local` can straddle the cutoff and make the emitted source/reason disagree with the path actually served.

5. **blocker — Design Decision 5 / `self_onboarding.rs:419`; FR-5 locks `None => !local_is_empty` byte-unchanged:** The plan changes the missing-row arm to `None => false` and cites the wrong source line, 491 instead of 419.

6. **blocker — Proposed Code Changes, “Call sites unchanged”; the settings route returns its 20-minute cache before loading snapshot state or invoking either helper:** A local result cached while fresh can continue serving after the snapshot crosses the cutoff, violating FR-5 at the settings decision site.

7. **blocker — Production Deploy Safety; seam 0006 has a binding pre-merge production-evidence constraint:** Stack ancestry proves only that the cadence code is present; it does not prove the manually deployed production schedule was applied or that one 6-hour cycle completed. The plan explicitly rejects the required merge gate and evidence.

8. **major — `selector_source` proposed reason match; the repository contract assigns `degraded` to running/never-completed rows:** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED` relabels every running first-sync fallback as `stale` and incorrectly retires an active operational distinction.

9. **major — `expected_files` and Proposed Code Changes; the recorded observability contracts recognize only `failed`, `degraded`, and `empty`:** The plan omits `crates/api/src/observability/selector_metrics.rs`, `crates/telemetry/src/selector_schema.rs`, `crates/api/tests/selector_observability_contract_tests.rs`, `docs/ops/member-sync-selector.md`, and both monitoring definitions. As submitted, `stale` is ignored by the fallback counter, rejected and dropped by the telemetry exporter, and absent from the exact test, runbook, dashboard, and alert contracts.

10. **major — Integration Test Plan; locked FR-5 requires stale coverage at both selector decision sites:** The plan explicitly omits `crates/api/tests/settings_local_selector_integration_tests.rs`, although that suite has no live-fallback test and its cache makes the settings path behavior distinct from onboarding.

11. **major — Discovery Summary / Unit Test Plan; the existing completed-status helper sets `completed_at: None`:** The proposed policy treats that value as stale, so `completed_nonempty_serves_local` and `completed_empty_serves_local` cannot remain unchanged and green as claimed.

12. **major — Bugatti stale detour step 1; the local selector serves only `membership_source = 'user_orgs'`:** Seeding the probe with `membership_source = 'github'` prevents the fresh-control row from appearing, so the detour cannot establish local serving.

13. **major — Bugatti stale detour step 3; the authoritative org slug is `tempohq-test`:** The SQL uses `tempohq-tset`, so it does not backdate the intended snapshot row.

14. **major — Bugatti stale detour step 4; the live members mock contains only `tempo-test-owner` and `tempo-test-maintainer`:** `tempo-test-contributor` is a local outside collaborator and cannot appear from the asserted live GitHub fallback.

15. **major — Discovery Summary / Slow-path verification; `manager-invites-collaborators.test.toml` never touches snapshot state or requires suggestions:** Calling it existing stale coverage is false, and running it supplies no stale-fallback evidence.

16. **major — `expected_files` / Bugatti plan; `docs/web/testing.md:66-70` requires inventory updates for materially expanded suites:** The substantial stale detour requires an `agent-tests/README.md` inventory-row change, but that file and obligation are absent.

17. **major — `merge_strategy` and Dependencies; the authoritative seam 0006 HEAD is `8b31f07d2`:** The branch point is twice written as `8b31f0d72`, contradicting both the context pack and the correctly written SHA elsewhere in the plan.

18. **minor — Identified Risks, cadence row; canonical decision levels are an exact three-value set:** `agent choice` is not one of `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.
