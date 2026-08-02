REQUEST_CHANGES — The plan contradicts locked selector semantics and cannot pass its stated tests or deploy safely.

1. **blocker — Design Decision 1 / Proposed Code Changes:** The locked FR-5 decision is a named 12-hour constant with no config, environment, or database plumbing; the plan defines the constant as 24 and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`. This changes the required threshold and adds explicitly forbidden scope.

2. **blocker — Design Decision 2 / Proposed Code Changes:** The FR-6 invariant requires one caller-captured clock read shared by the serving decision and its label; the plan calls `Utc::now()` independently inside `should_serve_local` and `selector_source`. The label and served path can therefore disagree at the boundary.

3. **blocker — Design Decision 3 / Boundary tests:** The locked ambiguity rule resolves toward the live path, but the plan declares an exactly-12-hour snapshot fresh. This reverses the required fail-safe boundary.

4. **blocker — Proposed Code Changes / fallback labels:** The complete existing fallback contract is `failed`, `degraded`, and `empty` across metrics, telemetry, contract tests, documentation, dashboards, and alerts. The plan emits `stale`, retires `degraded`, and names none of those consumers for update; metrics will ignore `stale` and the telemetry exporter will drop events that cannot convert it.

5. **major — Proposed Code Changes / `selector_source`:** The repository uses `degraded` for a running first-sync snapshot, but the proposed `Some(s) if s.status != ...FAILED` arm labels every such snapshot `stale`. This misclassifies an existing operational state even before downstream consumers process the label.

6. **major — Design Decision 5 / `should_serve_local`:** The locked missing-row behavior is byte-unchanged `None => !local_is_empty`; the plan changes it to `None => false`. This alters the legacy nonempty-local behavior outside the approved staleness change.

7. **major — Integration Test:** FR-5 requires stale coverage at both the onboarding and settings decision sites, but the plan explicitly omits a settings stale test. The settings route is an independent site and shared helper tests do not provide route-level coverage for it.

8. **major — Integration Test / settings cache:** Settings returns cached suggestions before reading snapshot state or calling the selector helpers, with a 20-minute TTL. The plan provides no read-time stale handling or cache-aware verification, so a cached local result can continue serving after the snapshot becomes stale.

9. **major — Unit Test Plan:** Existing completed-status unit rows use `completed_at: None` and assert local serving; the proposed completed arm treats `None` as stale. The claim that existing unit tests remain unchanged and green is contradicted by the stated implementation.

10. **major — Production Deploy Safety:** The recorded seam-0006 constraint requires production evidence that the schedule is applied and at least one six-hour cycle has completed before this behavior reaches production. Production deployment is manual and stacking ancestry does not establish that runtime evidence, so the plan’s statement that no deploy-verification evidence is needed is false.

11. **major — Bugatti stale detour / Seed probe:** The local selector serves only `membership_source = 'user_orgs'`, but the probe is seeded with `membership_source = 'github'`. The fresh control cannot demonstrate local serving and the detour cannot establish its premise.

12. **major — Bugatti stale assertion:** The live GitHub mock returns only `tempo-test-owner` and `tempo-test-maintainer`; `tempo-test-contributor` is a local outside collaborator and is not in that response. The expected stale live result cannot pass.

13. **major — Bugatti backdate:** The target org slug in the recorded mock inventory is `tempohq-test`, while the SQL uses `tempohq-tset`. The update does not identify the stated test org and may update no snapshot row.

14. **major — Discovery Summary / slow path:** The plan claims `manager-invites-collaborators.test.toml` already covers stale fallback, but that suite never touches snapshot state and has no stale assertion. The claimed regression coverage does not exist.

15. **major — Bugatti detour / expected files:** The testing process requires an `agent-tests/README.md` inventory-row update when a suite is materially expanded. The plan expands `selected-member-invite-lifecycle.test.toml` but omits that required file and process obligation.

16. **major — Front matter `merge_strategy` / Dependencies:** The front matter names seam-0006 base SHA `8b31f0d72`, while the exact recorded SHA is `8b31f07d2`; the latter is used elsewhere in the same plan. The branch provenance is wrong and internally inconsistent.

17. **minor — Identified Risks / Decision level:** The risk table uses `agent choice`, but the canonical decision-level values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`. This process metadata is invalid.

18. **minor — Unit Test Plan / Identified Risks:** The plan says boundary tests pin the threshold rule, but the listed cases are only 11 hours and 13 hours; no exactly-12-hour case tests the claimed boundary semantics.

19. **minor (unverified) — Discovery Summary:** The plan asserts that seam 0006’s CI is green, but the authoritative process record contains no CI result. That evidence claim is unsupported by the available ground truth.
