REQUEST_CHANGES — The plan violates the locked threshold, serving-path, observability, two-site coverage, and deploy-ordering contracts, and its proposed end-to-end test cannot exercise the claimed behavior.

1. **blocker — Design Decisions 1 / Proposed Code Changes; the master plan locks the threshold at 12 hours.** `SNAPSHOT_MAX_AGE_HOURS` is set to `24`, so snapshots between 12 and 24 hours old would continue serving local-only results in direct violation of FR-5.

2. **blocker — Design Decisions 1 / Seam Boundary; the master plan explicitly forbids config, env, or DB plumbing for the threshold.** `TEMPO_SNAPSHOT_MAX_AGE_HOURS` introduces the exact env override locked out of scope and permits runtime behavior to depart from the product threshold.

3. **blocker — Production Deploy Safety; seam 0006's report requires production verification of the applied 6h schedule and one completed 6h cycle before this seam merges.** Stacked ancestry and a shared image tag do not establish that condition because production deploy is manual and the Temporal schedule is applied only on a post-deploy worker pass; the plan explicitly and incorrectly waives the required evidence.

4. **blocker — Design Decision 2 / FR-6-of-parent requires one caller-captured clock read shared by the decision and emitted label.** Independent `Utc::now()` calls inside `selector_source` and `should_serve_local` can straddle the threshold and make the label disagree with the served path; unchanged helper signatures cannot satisfy the locked non-divergence design.

5. **blocker — Proposed Code Changes, “Call sites unchanged”; the settings route returns a cached result before loading snapshot state or invoking either helper.** A locally sourced cached response can continue serving for up to the 20-minute cache TTL after the snapshot becomes stale, so FR-5 is not evaluated at read time at the settings decision site.

6. **blocker — Design Decision 5; the locked missing-row arm is `None => !local_is_empty` and must stay byte-unchanged.** Changing it to `None => false` is an expressly prohibited serving-behavior change outside the seam's scope.

7. **major — Design Decision 3 / Proposed Code Changes; threshold ambiguity is locked toward the live path.** The proposed `<=` comparison treats an exactly-12-hour-old snapshot as fresh, whereas the required fail-safe boundary makes it live; the listed 11h/13h tests do not test the disputed exact boundary.

8. **major — Proposed `selector_source` match; existing non-completed snapshots map to `degraded`.** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED => stale` relabels running first-sync snapshots as stale and retires an operationally distinct reason used by dashboards and alerts, rather than adding stale only for completed snapshots that fail the age check.

9. **major — `expected_files` / Proposed Code Changes; the context pack's observability contract recognizes only `failed`, `degraded`, and `empty`.** Without changes to `crates/api/src/observability/selector_metrics.rs`, stale fallbacks are excluded from metrics; without changes to `crates/telemetry/src/selector_schema.rs`, stale events are dropped by the exporter.

10. **major — `expected_files` / Proposed Code Changes; the exact fallback-label contract and operator surfaces omit `stale`.** The plan omits `crates/api/tests/selector_observability_contract_tests.rs`, `docs/ops/member-sync-selector.md`, `monitoring/dashboards/selector-fallbacks.json`, and `monitoring/alerts/selector-fallbacks.yml`, leaving tests, runbooks, dashboards, and routed-reason annotations inconsistent with the new emitted label.

11. **major — Integration Test Plan; FR-5 explicitly requires stale coverage at both selector decision sites.** Omitting `crates/api/tests/settings_local_selector_integration_tests.rs` leaves the settings site untested and cannot detect its cache-before-decision defect; shared helper unit coverage does not satisfy the route-level obligation.

12. **major — Discovery Summary / Unit Test Plan; existing completed-status unit fixtures have `completed_at: None` and assert local serving.** The proposed `is_some_and` logic makes both tests choose live, so the claim that existing unit tests remain unchanged and green is false and the plan does not specify the necessary fixture updates.

13. **major — Bugatti stale detour step 1; the local selector serves only `membership_source = 'user_orgs'`.** Seeding the probe with `membership_source = 'github'` means the fresh-control probe cannot appear, so the detour fails before testing staleness.

14. **major — Bugatti stale detour step 3; the authoritative org slug is `tempohq-test`.** The update filters on misspelled `tempohq-tset`, so it backdates no snapshot row and cannot activate the stale branch.

15. **major — Bugatti stale detour step 4; the live mock returns exactly `tempo-test-owner` and `tempo-test-maintainer`.** `tempo-test-contributor` is only a local outside-collaborator seed and cannot appear on the asserted live path, making the stated stale assertion impossible.

16. **major — Discovery Summary / Slow-path Test Plan; `manager-invites-collaborators.test.toml` never touches snapshot state and has no stale assertion.** Calling it “existing stale coverage” is contradicted by the complete suite inventory, so retaining it does not supply the claimed manager-surface regression evidence.

17. **major — `expected_files` / Bugatti plan; materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its inventory row in `agent-tests/README.md`.** The mandatory documentation change is absent from both the file list and proposed changes.

18. **major — Front matter `merge_strategy` and Dependencies; seam 0006's exact HEAD is `8b31f07d2`.** The proposed base `8b31f0d72` is a different SHA and contradicts both the context pack and the plan's own correctly stated dependency commit, so the branch point is not reproducible as written.

19. **minor — Design Decision 5; the recorded missing-row arm is at `self_onboarding.rs:419`.** The `:491` anchor is factually wrong for the authoritative revision.

20. **minor — Identified Risks, cadence row; risk-table decision levels have a canonical exact vocabulary.** `agent choice` is not one of `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`, so the submitted table violates the process schema.
