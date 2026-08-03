REQUEST_CHANGES — The plan violates locked serving semantics, observability invariants, deploy ordering, and required two-site coverage, while its proposed tests cannot validate the stated behavior.

1. **blocker — Production Deploy Safety / Dependencies:** Seam 0006 requires production evidence that the 6h schedule is applied and one cycle has completed before this serving change is merged, but the plan explicitly replaces that gate with code ancestry and says no deploy-verification evidence is needed. A shared image and stacked history do not make a manually dispatched production schedule active before this API behavior serves traffic.

2. **blocker — Design Decision 2 / Proposed Code Changes:** FR-6 requires one caller-captured clock read shared by the served-path decision and its label, while the plan takes separate `Utc::now()` reads inside `selector_source` and `should_serve_local`. Back-to-back reads can straddle the threshold, so the proposed structure permits the emitted label to diverge from the path actually served.

3. **blocker — Design Decision 1 / Proposed Code Changes:** The locked threshold is 12 hours with no configuration plumbing, but both proposed declarations set `SNAPSHOT_MAX_AGE_HOURS` to 24 and add `TEMPO_SNAPSHOT_MAX_AGE_HOURS`. The 13h stale unit and integration cases would remain fresh under the proposed default, directly contradicting their expected results.

4. **major — Design Decision 3 / Test Plan:** The master plan resolves threshold ambiguity toward the live path, but the plan defines exactly 12h as fresh and supplies no exact-12h test. This changes the locked boundary from `age >= 12h` fallback to `age > 12h` fallback.

5. **major — Design Decision 5 / `should_serve_local`:** The master plan requires the missing-row arm `None => !local_is_empty` to remain byte-unchanged, but the plan changes it to `None => false`. Its `self_onboarding.rs:491` anchor is also inconsistent with the recorded line 419.

6. **major — Settings decision site / Production behavior:** `list_settings_team_suggestions` returns a cached response before reading snapshot state, and that cache can retain local suggestions for 20 minutes after the snapshot crosses 12 hours. The plan leaves the call site and cache unchanged, so the settings selector does not satisfy the read-time rule that a snapshot at the threshold stops serving local-only results.

7. **major — Integration Test Plan:** FR-5 explicitly requires stale coverage at both onboarding and settings decision sites, but the plan rejects a settings route test and omits `crates/api/tests/settings_local_selector_integration_tests.rs`. Shared-helper unit coverage cannot prove the settings route's cache-first behavior or live fallback.

8. **major — Proposed `stale` fallback reason / expected_files:** `record_selector_fallback` ignores any reason outside `failed`, `degraded`, and `empty`, and telemetry rejects and drops events for unknown reasons. The plan adds `stale` without changing the metrics allowlist, telemetry enum/parser, observability contract snapshot, ops guide, dashboard, or alert, so stale fallbacks would be absent from required counters and exported events.

9. **major — `selector_source` reason match:** The proposed leading `status != failed` arm relabels running first-sync rows from `degraded` to `stale` and claims the degraded arm can be retired. The repository defines `degraded` as the expected-transient running state and uses it distinctly in dashboards and runbooks; staleness applies to completed snapshots, not every non-failed row.

10. **major — Discovery Summary / Unit Test Plan:** Existing completed-status unit fixtures have `completed_at: None`, so the proposed freshness predicate makes both existing completed tests fall back instead of serving local. The claim that those tests remain green unchanged is contradicted by the recorded fixture helper.

11. **major — Bugatti seed probe:** The probe is seeded with `membership_source = 'github'`, but the local selector only serves `membership_source = 'user_orgs'`. The fresh-control assertion therefore cannot establish local serving and should fail before testing staleness.

12. **major — Bugatti backdate step:** The update targets `external_slug = 'tempohq-tset'`, while the suite organization and mock are `tempohq-test`. The update therefore does not backdate the intended snapshot, so the stale assertion does not exercise stale fallback.

13. **major — Bugatti stale assertion:** The plan expects live GitHub to return `tempo-test-contributor`, but the complete mock inventory contains only `tempo-test-owner` and `tempo-test-maintainer`. That assertion cannot pass on the live path and does not distinguish the intended fallback correctly.

14. **major — Discovery Summary / Slow-path:** `manager-invites-collaborators.test.toml` never touches snapshot state and makes no suggestions-presence assertion, contrary to the claim that it already covers stale manager serving. Running it unchanged supplies no stale-fallback evidence.

15. **major — `expected_files` / Bugatti expansion:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its inventory row in `agent-tests/README.md`, but that file and obligation are absent. The cited testing rule is recorded at lines 66–70, not 66–71.

16. **major — `merge_strategy` / Dependencies:** The authoritative seam-0006 SHA is `8b31f07d2`, but the front matter and branch-cut instruction use `8b31f0d72`; the plan elsewhere uses the correct SHA. The submitted base is internally inconsistent and does not identify the recorded dependency commit.

17. **minor — Identified Risks:** The cadence row uses the noncanonical decision level `agent choice`. The complete allowed values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`.
