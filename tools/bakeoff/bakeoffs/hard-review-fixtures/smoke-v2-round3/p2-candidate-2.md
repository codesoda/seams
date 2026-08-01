REQUEST_CHANGES — The plan violates locked selector semantics, omits required serving and observability surfaces, and proposes invalid verification evidence.

1. **blocker — Design Decisions 1 / Proposed Code Changes; CH-004 locked threshold.** The locked default is 12 hours with no config, env, or DB plumbing, but the plan implements `SNAPSHOT_MAX_AGE_HOURS = 24` plus `TEMPO_SNAPSHOT_MAX_AGE_HOURS`; this ships the wrong cutoff and an explicitly forbidden override.

2. **blocker — Design Decision 2 / call-sites-unchanged claim; FR-6 non-divergence invariant.** The plan takes separate `Utc::now()` reads inside `selector_source` and `should_serve_local`, while the invariant requires one caller-captured clock read shared by the label and serving decision. The two decisions can diverge when their reads straddle the cutoff.

3. **blocker — Design Decision 5 / `should_serve_local` proposal; CH-004 missing-row lock.** The plan changes `None => !local_is_empty` to `None => false` even though the master plan requires that legacy arm to stay byte-unchanged. A missing state row with local results would therefore switch paths outside the approved seam.

4. **blocker — Production Deploy Safety; seam 0006 binding deploy constraint.** Stacked ancestry and a shared image do not prove the Temporal schedule is live: seam 0006 requires production schedule application and one completed 6h cycle, with evidence recorded before this seam merges. The plan explicitly discards that gate even though production is manually dispatched and schedule activation occurs only on a later worker pass.

5. **blocker — Proposed Code Changes / settings decision site; FR-5 and the 20-minute settings cache.** `list_settings_team_suggestions` returns cached suggestions before reading snapshot state, so leaving the call site unchanged can serve local results for up to 20 minutes after the snapshot crosses the cutoff. That does not satisfy the requirement that a completed snapshot at the stale boundary stop serving local-only results at both decision sites.

6. **major — Design Decision 3 / boundary tests; CH-004 fail-safe comparison.** The locked ambiguity rule resolves exactly 12 hours toward the live path, but the plan defines `<= 12h` as fresh. Its 11h/13h cases also do not test the exact boundary it claims to pin.

7. **major — Integration Test Plan; FR-5 required coverage at each decision site.** The plan rejects a settings stale test despite the explicit requirement for stale coverage at both onboarding and settings, and omits `crates/api/tests/settings_local_selector_integration_tests.rs` from `expected_files`. Shared helper unit tests and one onboarding route test do not exercise the settings cache or route.

8. **major — New `stale` fallback reason / expected files; complete observability contract.** The plan omits `crates/api/src/observability/selector_metrics.rs`, `crates/telemetry/src/selector_schema.rs`, `crates/api/tests/selector_observability_contract_tests.rs`, `docs/ops/member-sync-selector.md`, and both monitoring definitions. As proposed, metrics ignore `stale`, the exporter drops its events, and every declared label contract remains inconsistent.

9. **major — `selector_source` proposed match; existing `degraded` semantics.** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED` labels every running or otherwise non-completed snapshot as `stale` and retires `degraded`. The context defines `degraded` as the expected-transient first-sync state used by dashboards, so this changes unrelated operational semantics.

10. **major — Discovery Summary / Unit Test Plan; existing selector unit fixtures.** Existing completed-status tests use `snapshot(status)` with `completed_at: None` and expect local serving, while the proposed code treats that state as stale. The claim that those tests remain unchanged and green is false.

11. **major — Front matter `merge_strategy`, Discovery Summary, and Dependencies; deploy/stack SHA.** The exact seam 0006 HEAD is `8b31f07d2`, but the branch instructions and discovery text use `8b31f0d72`; the plan also cites both spellings internally. The submitted branch base is therefore not the recorded dependency revision.

12. **major — Bugatti stale detour step 3; Bugatti org identity.** The backdate query filters `external_slug = 'tempohq-tset'` instead of `tempohq-test`, so it updates no target snapshot row and never creates the stale condition.

13. **major — Bugatti stale detour steps 1–2; local-selector membership contract.** The probe is seeded with `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The fresh control cannot establish local serving because the proposed probe is ineligible.

14. **major — Bugatti stale detour step 4; complete live-GitHub mock inventory.** The plan expects `tempo-test-contributor` from live GitHub, but the mock returns only `tempo-test-owner` and `tempo-test-maintainer`; the contributor is only a local outside-collaborator seed. The stale assertion is unsatisfiable as written.

15. **major — Discovery Summary / Slow-path manager suite claim; Bugatti suite facts.** `manager-invites-collaborators.test.toml` never touches snapshot state and has no stale-fallback assertion, contrary to the plan's claimed existing manager-surface coverage. Running it unchanged supplies no stale regression evidence.

16. **major — `expected_files` / Bugatti expansion; `docs/web/testing.md:66-70`.** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its `agent-tests/README.md` inventory row in the same seam, but that file and obligation are absent.

17. **minor — Identified Risks cadence row; canonical decision levels.** The plan uses `agent choice`, which is not one of the three exact permitted decision-level values.

18. **minor — Design Decision 5 source anchor; recorded source location.** The plan identifies the missing-row arm as `self_onboarding.rs:491`, while the authoritative revision places it at line 419 and `should_serve_local` begins at line 412.
