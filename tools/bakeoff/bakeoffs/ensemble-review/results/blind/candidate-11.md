REQUEST_CHANGES — The plan violates locked threshold, non-divergence, missing-row, and deploy-ordering contracts and omits required second-site and observability coverage.

1. **blocker — Design Decision 1 / Proposed Code Changes:** The plan sets `SNAPSHOT_MAX_AGE_HOURS` to 24 and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`, while CH-004 locks the threshold to 12 hours and explicitly forbids config, env, or DB plumbing. The claimed 12-hour behavior would therefore default to 24 hours.

2. **blocker — Design Decision 2 / Proposed Code Changes (“Call sites unchanged”):** Calling `Utc::now()` independently inside `selector_source` and `should_serve_local` violates FR-6’s requirement for one caller-captured clock read shared by the served-path decision and label. The production handlers call the helpers separately, so a threshold crossing between calls can emit a local label while serving live.

3. **blocker — Design Decision 3 / Test Plan:** The plan makes an exactly-12-hour snapshot fresh, but the locked ambiguity rule resolves toward the live path; the summary’s “12+ hours old” also contradicts the chosen comparison. No exact-threshold test is listed, and independent internal clock reads prevent that boundary from being pinned deterministically.

4. **blocker — Design Decision 5 / `should_serve_local`:** Changing the missing-row arm from `None => !local_is_empty` to `None => false` directly violates the locked requirement that this legacy branch remain byte-unchanged.

5. **blocker — Production Deploy Safety / Dependencies:** Stacked ancestry does not satisfy seam 0006’s binding gate that the 6-hour schedule be verified active in production and complete at least one cycle, with evidence recorded before this seam merges. Production is manually dispatched and the Temporal schedule is applied only on a post-deploy worker pass, so a shared image SHA cannot guarantee cadence activation before this behavior serves traffic.

6. **blocker — Proposed Code Changes (“Call sites unchanged”) / settings decision site:** `list_settings_team_suggestions` returns a cached response before loading snapshot state or invoking either helper. A local response cached just before the threshold can therefore continue serving for the 20-minute TTL after the snapshot becomes stale, contrary to FR-5’s read-time behavior for the settings site.

7. **major — Integration Test Plan:** CH-004 explicitly requires stale coverage at both onboarding and settings decision sites, but the plan rejects a settings stale test. Shared helper tests do not exercise the settings route’s cache-before-decision behavior, and the settings integration suite currently has no live-fallback test at all.

8. **major — Proposed `selector_source` reason match:** `Some(s) if s.status != FAILED => stale` relabels running first-sync rows from `degraded` to `stale` and removes an established operational distinction. The context defines `degraded` as the expected-transient running state and routes dashboards by that label.

9. **major — `expected_files` / Proposed Code Changes:** The new `stale` label is omitted from `selector_metrics.rs`, `selector_schema.rs`, `selector_observability_contract_tests.rs`, the ops runbook, dashboard, and alert configuration. As planned, stale fallbacks are not counted, their structured events are dropped by `TryFrom`, and every published allowed-reason contract remains incomplete.

10. **major — Discovery Summary / Unit Test Plan:** The claim that existing unit tests remain unchanged and green is false. Both completed-status tests construct `completed_at: None` and expect local serving, while the proposed completed arm makes those rows fall back live.

11. **major — Discovery Summary / Slow-path tests:** `manager-invites-collaborators.test.toml` never touches snapshot state and has no stale assertion, contrary to the plan’s claimed existing manager-surface stale coverage. Its regression run cannot substitute for the missing second-site stale test.

12. **major — Bugatti stale detour, step 1:** The probe is seeded with `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The fresh control therefore cannot establish local serving as claimed.

13. **major — Bugatti stale detour, step 3:** The backdate query uses `external_slug = 'tempohq-tset'`; the recorded org and mock slug is `tempohq-test`. The update will not backdate the intended snapshot.

14. **major — Bugatti stale detour, step 4:** The stale assertion expects live GitHub to return `tempo-test-contributor`, but the exact mock response contains only `tempo-test-owner` and `tempo-test-maintainer`. The named contributor is a local outside-collaborator seed and cannot prove the live path.

15. **major — Bugatti stale detour / `expected_files`:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its `agent-tests/README.md` inventory row under `docs/web/testing.md:66-70`. That file and obligation are absent, and the cited range `66-71` is inaccurate.

16. **major — Front matter `merge_strategy` / Dependencies:** The branch point is twice written as `8b31f0d72`, but the authoritative seam-0006 commit is `8b31f07d2`. The plan is internally inconsistent because its Discovery Summary and dependency entry use the correct SHA.

17. **minor — Design Decision 5 anchor:** The plan locates the missing-row arm at `self_onboarding.rs:491`, while the authoritative recorded line is 419. This makes the proposed review anchor incorrect.

18. **minor — Identified Risks, cadence row:** The decision level `agent choice` is not one of the three canonical exact values; the table requires exact decision-level vocabulary.

19. **minor — Front matter/title:** The artifact is indexed as issue `GH-3107`, but the title calls it “#927 slice 2”; the complete context identifies no #927 scope for this seam. The title therefore carries an unsupported issue identifier.
