REQUEST_CHANGES — The plan violates locked selector semantics, omits required cross-surface coverage and observability changes, and proposes an end-to-end test that cannot exercise the claimed path.

1. **blocker — Design Decision 1 / Proposed Code Changes:** `SNAPSHOT_MAX_AGE_HOURS` is set to `24`, while CH-004 locks the threshold at 12 hours. The title, summary, test ages, and proposed constant therefore describe different production behavior.

2. **blocker — Design Decision 1 / front-matter `key_points`:** `TEMPO_SNAPSHOT_MAX_AGE_HOURS` directly violates the locked requirement for a named code constant with no config, environment, or DB plumbing. The claimed operational override is expressly out of scope.

3. **blocker — Design Decision 3 / Test Plan:** The plan serves an exactly-12-hour-old snapshot locally, but the master plan resolves comparison ambiguity toward the live path. The front-matter summary also says `12+` hours falls back, contradicting the chosen `<= 12h` implementation.

4. **blocker — Design Decision 5 / `should_serve_local`:** Changing `None => !local_is_empty` to `None => false` violates the locked requirement that the missing-row legacy branch remain byte-unchanged. The plan's policy rationale cannot override that locked decision.

5. **blocker — Design Decision 2 / Proposed Code Changes `Call sites unchanged`:** Independent `Utc::now()` reads inside `selector_source` and `should_serve_local` violate FR-6's single caller-captured clock requirement. Because `selector_source` first delegates to `should_serve_local` and each route then calls `should_serve_local` again, a threshold crossing can make the emitted source/reason disagree with the path actually served.

6. **blocker — Production Deploy Safety / Dependencies:** Stack ancestry does not satisfy seam 0006's binding production gate. Production is manually dispatched, the Temporal schedule is applied only on a later worker pass, and the recorded constraint requires evidence that the 6h schedule is live and has completed one cycle before this seam merges; the claim that no separate gate or evidence is needed is false.

7. **major — Proposed Code Changes `selector_source`:** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED => FALLBACK_REASON_STALE` relabels running first-sync rows as `stale` and retires the operationally distinct `degraded` reason. The context defines `degraded` as the expected-transient label for a snapshot that has not completed, so this match corrupts existing reason semantics.

8. **major — Proposed Code Changes / front-matter `expected_files`:** The new `stale` value is absent from `crates/api/src/observability/selector_metrics.rs`, `crates/telemetry/src/selector_schema.rs`, and `crates/api/tests/selector_observability_contract_tests.rs`. As planned, the API metric ignores stale fallbacks, the exporter drops their events, and the exact observability contract remains limited to `failed`, `degraded`, and `empty`.

9. **major — Proposed Code Changes / front-matter `expected_files`:** The plan also omits the externally consumed reason inventories in `docs/ops/member-sync-selector.md`, `monitoring/dashboards/selector-fallbacks.json`, and `monitoring/alerts/selector-fallbacks.yml`. Those complete lists would continue to exclude the newly emitted `stale` reason.

10. **major — Proposed Code Changes `Call sites unchanged`:** The settings route returns its 20-minute cached suggestions before reading snapshot state or invoking either helper. The plan therefore allows cached local results to continue serving after the snapshot crosses the locked staleness threshold, contrary to read-time evaluation and FR-5's coverage of the settings decision site.

11. **major — Integration Test Plan:** Omitting a stale settings-route test directly violates CH-004's requirement for stale coverage at both the onboarding and settings decision sites. The context specifically records that the settings integration suite has no live-fallback test today, so shared-helper unit tests do not meet this obligation.

12. **major — Unit Test Plan / Discovery Summary:** Existing completed-status unit tests are not unaffected: their `snapshot(status)` helper sets `completed_at: None`, while the proposed implementation classifies completed rows with no timestamp as stale. Those tests currently assert local serving and cannot remain green unchanged.

13. **major — Unit Test Plan / Identified Risks:** The listed 11h and 13h cases do not test exactly 12 hours, despite the plan claiming that unit tests pin its exact-threshold rule. No proposed test checks the disputed equality behavior.

14. **major — Bugatti stale detour step 1:** The probe is seeded with `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The fresh control cannot find this probe, so the detour cannot establish local serving.

15. **major — Bugatti stale detour step 3:** The backdate query uses `external_slug = 'tempohq-tset'` instead of the recorded org slug `tempohq-test`. It updates no intended snapshot row, so the stale assertion does not exercise stale fallback.

16. **major — Bugatti stale detour step 4:** The plan expects live GitHub to return `tempo-test-contributor`, but the complete mock inventory contains only `tempo-test-owner` and `tempo-test-maintainer`. The named contributor is a local outside-collaborator seed and cannot prove the live path.

17. **major — Discovery Summary / Slow-path:** `manager-invites-collaborators.test.toml` has no stale coverage: it never touches snapshot state and does not require suggestions. Calling it existing manager-surface stale coverage is contradicted by the context pack.

18. **major — front-matter `expected_files` / Bugatti plan:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its inventory row in `agent-tests/README.md`. That required file and obligation are absent from the plan.

19. **major — front-matter `merge_strategy` / Dependencies:** The proposed base SHA is written twice as `8b31f0d72`, but seam 0006's authoritative HEAD is `8b31f07d2`, which the plan itself uses elsewhere. The branch-cut and stack metadata do not identify the recorded dependency commit consistently.

20. **minor — Design Decision 5 anchor:** The plan locates the missing-row arm at `self_onboarding.rs:491`; the recorded revision places it at line 419. The implementation anchor is stale even apart from the forbidden behavior change.

21. **minor — Identified Risks `Bugatti stale detour fails mid-way`:** A restore step after assertions does not address failure cleanup: if an earlier assertion aborts the suite, the later reset and deletes do not run. The risk table's `Addressed` status is unsupported by the described sequence.

22. **minor — Identified Risks `Cadence increase ... not yet live`:** The decision level `agent choice` is not one of the canonical values. The context permits only `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.
