REQUEST_CHANGES — The plan violates locked FR-5/FR-6 behavior, omits required settings and observability work, relies on invalid deployment ordering, and specifies an end-to-end test that cannot pass.

1. **blocker — Design Decision 1 / Proposed Code Changes; context-pack CH-004/FR-5:** The plan sets `SNAPSHOT_MAX_AGE_HOURS` to 24 and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`, while the locked contract requires a 12-hour named constant and explicitly forbids config, env, or DB plumbing. This changes the product threshold and adds a prohibited operational override.

2. **blocker — Design Decision 2 and unchanged call sites; context-pack FR-6-of-parent:** Separate `Utc::now()` reads inside `selector_source` and `should_serve_local` are not the required single caller-captured clock read shared by the served-path decision and its label. Because each endpoint calls `selector_source` and then `should_serve_local`, a threshold crossing between reads can emit a local label while serving live, or emit a stale label while serving local.

3. **blocker — Design Decision 3; context-pack CH-004/FR-5:** The plan defines an exactly-12-hours-old snapshot as fresh via `<=`, but the locked ambiguity rule resolves exactly at the threshold toward the live path. The proposed comparison therefore serves local data at a boundary that must fall back live.

4. **blocker — Design Decision 5 / `should_serve_local`; context-pack CH-004/FR-5:** The plan changes the missing-row arm from `None => !local_is_empty` to `None => false`, although that legacy branch is locked to remain byte-unchanged. This is an additional serving-behavior change outside the seam contract.

5. **blocker — Proposed Code Changes, “Call sites unchanged”; context-pack settings decision site:** `list_settings_team_suggestions` returns its 20-minute cached suggestions before loading snapshot state or invoking either helper. A local response cached immediately before the 12-hour boundary can therefore continue serving after the snapshot is stale, so unchanged call sites do not satisfy FR-5 on the settings surface.

6. **blocker — Production Deploy Safety; context-pack deploy/stack state:** Stacked ancestry guarantees code inclusion, not that seam 0006's Temporal schedule is live in production or has completed a 6-hour cycle. Production is manually dispatched, and seam 0006 imposes a binding pre-merge requirement for recorded production activation and cycle evidence; the plan incorrectly says no deploy-verification evidence is needed.

7. **blocker — Bugatti stale detour step 1; context-pack probe/member seeding:** The probe is seeded with `membership_source = 'github'`, but the local selector only serves `membership_source = 'user_orgs'`. The fresh-control assertion cannot establish local serving because the proposed probe is ineligible for the local result.

8. **blocker — Bugatti stale detour step 3; context-pack Bugatti org identity:** The update filters on the misspelled slug `tempohq-tset` instead of `tempohq-test`. It will not backdate the intended snapshot, so the stale assertion does not exercise stale fallback.

9. **blocker — Bugatti stale detour step 4; context-pack live-GitHub mock inventory:** The plan requires live fallback to return `tempo-test-contributor`, but the mock returns exactly `tempo-test-owner` and `tempo-test-maintainer`; the contributor exists only in the local outside-collaborator seed. The asserted live-path outcome is impossible.

10. **major — `selector_source` reason match; context-pack existing reason semantics:** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED => "stale"` classifies running first-sync rows as stale and removes the established `degraded` classification. Operations explicitly tracks `degraded` as the expected transient state, so this match corrupts the reason contract rather than adding a distinct completed-but-old reason.

11. **major — Expected Files / Proposed Code Changes; context-pack related selector artifacts:** The new `stale` value is absent from `selector_metrics.rs`, `selector_schema.rs`, `selector_observability_contract_tests.rs`, `docs/ops/member-sync-selector.md`, the dashboard, and the alert definition. As submitted, metrics ignore `stale`, telemetry conversion rejects it and drops exporter events, and the exact observability contract remains inconsistent with the emitted label.

12. **major — Test Plan, settings suite; context-pack CH-004/FR-5 and integration suites:** The master plan explicitly requires stale coverage at both decision sites, but the plan rejects a settings stale test and omits `crates/api/tests/settings_local_selector_integration_tests.rs`. Shared-helper tests and one onboarding route test do not cover the settings endpoint's pre-decision cache behavior.

13. **major — Discovery Summary / Unit Test Plan; context-pack `selector_instrumentation_tests`:** Existing completed-status tests use a helper whose `completed_at` is `None` and assert local serving. The proposed completed-`None` behavior is stale fallback, so the claim that existing unit tests are unaffected and remain green unchanged is false.

14. **major — Front matter `merge_strategy` and Dependencies; context-pack seam 0006 SHA:** The branch base is twice given as `8b31f0d72`, but the authoritative seam 0006 commit is `8b31f07d2`. The plan's own Discovery Summary and dependency line use the authoritative SHA, making its branch-cut instructions internally inconsistent.

15. **major — Discovery Summary / Slow-path coverage; context-pack `manager-invites-collaborators.test.toml`:** The plan claims this suite already asserts stale fallback, but it never touches snapshot state and has no stale-fallback assertion. Running it unchanged cannot supply the stated existing stale regression coverage.

16. **major — Expected Files / Bugatti detour; context-pack `docs/web/testing.md:66-70`:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its `agent-tests/README.md` inventory row in the same seam. That required file and obligation are absent from the plan.

17. **minor — Unit boundary tests; context-pack threshold ambiguity rule:** The listed cases cover 11 and 13 hours but not exactly 12 hours, despite the plan claiming boundary tests pin its threshold rule. The contract's disputed boundary has no proposed direct test.

18. **minor — Design Decision 5 source anchor; context-pack repository excerpt:** The plan locates the missing-row branch at `self_onboarding.rs:491`, while the authoritative recorded line is 419. This is an incorrect code anchor for a proposed behavior change.

19. **minor — Identified Risks, cadence row; context-pack canonical decision levels:** The decision level `agent choice` is not one of the three canonical values. The table requires the exact process vocabulary, including capitalization.
