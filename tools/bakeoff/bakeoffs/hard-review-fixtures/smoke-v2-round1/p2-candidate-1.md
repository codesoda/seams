REQUEST_CHANGES — The plan violates locked threshold, path-label, missing-row, coverage, and deployment contracts and relies on contradicted repository claims.

1. **blocker — Design Decision 1 / Proposed Code Changes:** The plan sets `SNAPSHOT_MAX_AGE_HOURS` to 24 and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`, while CH-004 locks the threshold to 12 hours and explicitly forbids config, env, or DB plumbing. This would ship the wrong serving threshold and an out-of-scope operational override.

2. **blocker — Design Decision 2 / Proposed Code Changes:** Independent `Utc::now()` reads inside helpers contradict FR-6's required single caller-captured clock read shared by the served-path decision and emitted label. Because each decision site calls `selector_source` and then `should_serve_local`, a threshold crossing between reads can label one path and serve the other.

3. **blocker — Design Decision 3 / Unit Test Plan:** The plan defines exactly 12 hours old as fresh, while the locked ambiguity rule resolves toward the live path. Its listed 11-hour and 13-hour tests do not cover the exact-threshold contract it claims to pin.

4. **blocker — Design Decision 5 / `should_serve_local` missing-row arm:** The plan changes `None => !local_is_empty` to `None => false`, despite the master plan requiring that legacy arm to stay byte-unchanged. The cited location `self_onboarding.rs:491` also contradicts the recorded line 419.

5. **blocker — Production Deploy Safety / Identified Risks:** Stacked ancestry and a shared image tag do not satisfy seam 0006's binding requirement that the 6-hour schedule be verified active in production and complete one cycle, with evidence recorded before this seam merges. Production is manually dispatched and the Temporal schedule is only applied on a post-deploy worker pass, so the plan's assertion that no separate merge gate or deployment evidence is needed is false.

6. **major — `selector_source` Proposed Code Changes:** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED => FALLBACK_REASON_STALE` relabels running first-sync rows from `degraded` to `stale`. The repository contract reserves `degraded` for those rows and operations track it as expected-transient, so retiring that arm corrupts established telemetry semantics.

7. **major — Observability claim / expected files:** `record_selector_fallback` does not accept new reasons automatically; it drops every reason outside `TRACKED_FALLBACK_REASONS = ["failed", "degraded", "empty"]`. With `selector_metrics.rs` absent from `expected_files`, stale fallbacks would emit no counter.

8. **major — Integration Test Plan / expected files:** FR-5 requires stale coverage at both decision sites, but the plan explicitly omits `settings_local_selector_integration_tests.rs`. The settings suite currently has no live-fallback test, so shared-helper unit coverage and one onboarding route test do not satisfy the second-site obligation.

9. **major — Unit Test Plan / Discovery Summary:** Existing completed-status tests cannot remain unchanged because their helper sets `completed_at: None`, while the proposed behavior classifies a completed row with no timestamp as stale. The claims that those tests are unaffected and remain green are internally incompatible with the proposed code.

10. **major — Bugatti stale detour step 1:** The probe is seeded with `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The fresh-control assertion that this probe appears therefore cannot pass or prove local serving.

11. **major — Bugatti scope / expected files:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its `agent-tests/README.md` inventory row in the same seam under `docs/web/testing.md:66-70`. That required file and obligation are absent.

12. **major — Front matter `merge_strategy` / Dependencies:** The branch point is twice recorded as `8b31f0d72`, but seam 0006's exact HEAD is `8b31f07d2`. This also contradicts the correct SHA used elsewhere in the same plan and makes the declared stack base unreliable.

13. **minor — Discovery Summary / Slow-path Test Plan:** `manager-invites-collaborators.test.toml` never touches snapshot state and has no stale-fallback assertion, contrary to the plan's claim that it provides existing manager-surface stale coverage. Running it as a regression cannot supply the asserted stale evidence.

14. **minor — Identified Risks decision-level column:** The value `agent choice` is not one of the canonical exact levels `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`. The risk table therefore violates the recorded process vocabulary.
