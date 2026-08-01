REQUEST_CHANGES — The plan contradicts locked freshness, clock, deployment, and selector-label contracts and contains invalid test and ancestry claims.

1. **blocker** — **Design Decisions 1 and Proposed Code Changes: `SNAPSHOT_MAX_AGE_HOURS`**: The context locks the threshold at 12 hours and explicitly prohibits config, environment, and DB plumbing, while the plan sets the default to 24 and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`. This changes the required behavior and violates an explicit scope decision.

2. **blocker** — **Design Decision 3: threshold semantics**: The context requires ambiguity at the threshold to resolve toward the live path, but the plan declares exactly 12 hours fresh. The proposed behavior is opposite to the locked fail-safe rule.

3. **blocker** — **Design Decision 2 and Proposed Code Changes: clock reads**: The context requires one caller-captured clock read shared by the decision and label, while the plan calls `chrono::Utc::now()` independently inside helpers and leaves both call sites unchanged. The two calls can produce a serving/label divergence at the threshold, violating FR-6.

4. **major** — **Design Decision 5: missing-row branch**: The context locks `None => !local_is_empty` byte-unchanged, but the plan changes it to `None => false`. This changes legacy behavior outside the permitted seam.

5. **major** — **Proposed Code Changes: `selector_source` reason match**: The context defines `degraded` for non-completed snapshot rows, but `Some(s) if s.status != SNAPSHOT_STATUS_FAILED` labels every such fallback as `stale`, including `running` first-sync rows. This retires a required existing distinction and mislabels expected-transient fallbacks.

6. **major** — **Proposed Code Changes and `expected_files`: new `stale` label**: The context's metrics, telemetry enum, exact contract snapshot, operations documentation, dashboard variable, and alert annotation accept only `failed`, `degraded`, and `empty`; the plan adds `stale` without listing or updating any of those consumers. The telemetry exporter will drop the new reason and the metrics path will not record it.

7. **major** — **Test Plan, Integration**: FR-5 requires stale coverage at both decision sites, but the plan explicitly omits a stale test for `list_settings_team_suggestions`. The context confirms that the settings suite currently has no live-fallback test of any kind, so shared-helper coverage does not satisfy the required second-site coverage.

8. **major** — **Production Deploy Safety: ordering guarantee**: The plan says stacked ancestry removes the need for production deploy verification, but the context records a binding requirement to verify the 6-hour schedule is active in production and has completed at least one cycle before this behavior reaches production, with evidence before merge. Production deployment is manual; stacking only establishes code ancestry.

9. **major** — **Front matter `merge_strategy` and Dependencies: seam 0006 SHA**: The plan uses `8b31f0d72` in its branch ancestry, while the authoritative seam 0006 commit is `8b31f07d2`; other sections of the plan use the latter. The branch source is therefore both inconsistent and incorrectly identified.

10. **major** — **Bugatti stale detour, steps 1–3**: The plan seeds the probe with `membership_source = 'github'`, but the context says the local selector serves only `membership_source = 'user_orgs'`. The fresh control cannot prove local serving and the detour is invalid.

11. **major** — **Bugatti stale detour, step 4**: The plan expects `tempo-test-contributor` from the live GitHub mock, but the context says that collaborator is local-only and the mock returns exactly `tempo-test-owner` and `tempo-test-maintainer`. The stale assertion checks for a member the live path cannot return.

12. **major** — **Slow-path verification and Discovery Summary**: The plan claims `manager-invites-collaborators.test.toml` already provides stale-fallback coverage, but the context says it never touches snapshot state and has no stale assertion. The claimed regression coverage does not exist.

13. **major** — **Bugatti detour and `expected_files`**: The suite is materially expanded, triggering the documented requirement to update the matching `agent-tests/README.md` inventory row, but that file is absent from the expected files and proposed changes. The seam omits a required process artifact.

14. **major** — **Test Plan, Unit**: The context says the completed unit tests use a helper with `completed_at: None` and assert local serving, while the proposed `is_some_and` implementation makes every such completed row false. The assertion that existing unit tests remain unchanged and green is contradicted by the proposed code.

15. **minor** — **Test Plan, Unit and Identified Risks**: The plan calls its 11-hour and 13-hour cases boundary tests and says they pin threshold semantics, but it includes no exactly-12-hour case. Its stated boundary decision is therefore not tested.

16. **minor** — **Identified Risks: cadence rollout row**: The plan uses the risk-table level `agent choice`, but the context defines the canonical level exactly as `Agent may decide`. This does not match the required process vocabulary.
