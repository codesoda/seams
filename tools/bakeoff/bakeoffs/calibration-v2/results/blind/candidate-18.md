REQUEST_CHANGES — The plan violates the locked 12-hour contract, label/path non-divergence invariant, two-site coverage requirement, and production ordering gate.

1. **blocker — Design Decision 1 / Proposed Code Changes; the master plan locks a 12-hour named constant and explicitly forbids config, env, or DB plumbing.** The proposed default is `24`, and `TEMPO_SNAPSHOT_MAX_AGE_HOURS` adds the expressly forbidden env override.

2. **blocker — Design Decision 2 / “Call sites unchanged”; FR-6 requires one caller-captured clock read shared by the served-path decision and its labels.** `selector_source` delegates to `should_serve_local`, after which each handler calls `should_serve_local` again, so separate `Utc::now()` reads can emit `local` immediately before serving the live path at the boundary.

3. **blocker — Design Decision 3; the master plan resolves threshold ambiguity toward the live path.** The proposed `<= 12h` comparison serves local data at exactly 12 hours, and the listed 11h/13h tests do not test the claimed exact-boundary rule.

4. **blocker — Design Decision 5 / `should_serve_local`; the locked FR-5 decision requires `None => !local_is_empty` to stay byte-unchanged.** Replacing it with `None => false` changes behavior outside the completed-snapshot staleness case.

5. **blocker — Integration Test Plan / expected files; FR-5 requires stale coverage at both the onboarding and settings decision sites.** The plan explicitly rejects a settings stale test and omits `crates/api/tests/settings_local_selector_integration_tests.rs`, even though that suite has no live-fallback test today.

6. **blocker — Production Deploy Safety; seam 0006’s report requires production evidence before merge that the new schedule is applied and one 6-hour cycle has completed.** Stacked ancestry proves only that the code is present; manual production dispatch and deferred Temporal schedule application make the claim that no deploy-verification evidence is needed false.

7. **major — Bugatti stale detour step 1; the context pack says the local selector serves only `membership_source = 'user_orgs'`.** Seeding the probe with `membership_source = 'github'` makes the fresh-control assertion unable to establish local serving.

8. **major — Discovery Summary / Slow-path; `manager-invites-collaborators.test.toml` never touches snapshot state and has no stale assertion.** Calling it existing manager-surface stale coverage is a false repository claim and leaves the proposed regression command without the stated coverage.

9. **major — Discovery Summary / Unit Test Plan; the existing completed-status tests use a helper whose `completed_at` is `None`.** Design Decision 4 makes those rows stale, so the claim that the tests remain unchanged and green contradicts the exact test fixture state.

10. **major — `selector_source` reason match; the existing `degraded` label covers running first-sync rows and is tracked as expected-transient.** Matching every non-failed fallback as `stale` silently reclassifies running rows and changes an operations contract unrelated to FR-5.

11. **major — expected files / Bugatti section; `docs/web/testing.md:66-70` requires the `agent-tests/README.md` inventory row to change when a suite is materially expanded.** The plan adds a multi-step database-backed detour but omits that required file and obligation.

12. **major — `merge_strategy` and Dependencies; the authoritative seam-0006 HEAD is `8b31f07d2`.** Both branch-point references use the different SHA `8b31f0d72`, contradicting the correct SHA elsewhere in the plan and making the specified base unverifiable.

13. **minor — Identified Risks, cadence-ordering row; canonical decision levels are limited to three exact strings.** `agent choice` is not one of `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.

14. **minor — Identified Risks / Bugatti restore; cleanup exists only as the final step after assertions that may fail.** The plan contains no failure-path cleanup, so an explicit later restore step does not address the stated mid-detour failure scenario.
