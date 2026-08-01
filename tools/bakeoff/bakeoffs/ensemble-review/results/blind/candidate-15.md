REQUEST_CHANGES — The plan violates locked FR-5/FR-6 behavior, omits required selector surfaces, and cannot provide valid deploy or test evidence.

1. **blocker — Design Decision 1 / Proposed Code Changes:** The proposed default is `SNAPSHOT_MAX_AGE_HOURS: i64 = 24`, while CH-004 locks the threshold at 12 hours. This would serve local-only results for up to twice the permitted age and contradicts the title, summary, and test ages.

2. **blocker — Design Decision 2 / FR-6-of-parent:** The plan takes independent `Utc::now()` reads inside `selector_source` and `should_serve_local`, while FR-6 requires one caller-captured clock read shared by the served-path decision and its label. The current handlers call the helpers separately, so the proposed design permits the label and served path to diverge at the threshold.

3. **blocker — Design Decision 5 / Proposed Code Changes:** The plan changes the missing-row arm from `None => !local_is_empty` to `None => false`; CH-004 explicitly requires that legacy branch to remain byte-unchanged. This is an out-of-scope serving-behavior change.

4. **blocker — Production Deploy Safety:** Stacked ancestry proves only that the cadence code is present, not that its Temporal schedule is live in production or that a 6-hour cycle has completed. Seam 0006 requires both facts to be verified and recorded before this behavior seam merges, whereas the plan explicitly claims no deploy-verification evidence is needed.

5. **blocker — Proposed Code Changes “Call sites unchanged” / Integration Test Plan:** The settings endpoint returns its 20-minute cached suggestions before loading snapshot state or invoking either helper, so the plan can continue serving cached local data after the 12-hour boundary. FR-5 requires read-time behavior and stale coverage at both decision sites; the plan omits the settings suite and incorrectly treats onboarding coverage as sufficient.

6. **major — Design Decision 1 / CH-004 locked decisions:** `TEMPO_SNAPSHOT_MAX_AGE_HOURS` directly violates the locked requirement for a named code constant with no config, env, or DB plumbing. The summary, key points, rollback, and risk mitigation all depend on this forbidden override.

7. **major — Proposed Code Changes / expected_files:** Adding `fallback_reason="stale"` without updating the complete three-value contracts means API metrics ignore it, telemetry conversion rejects and drops it, and the observability snapshot remains inconsistent. The plan also omits the required schema, contract test, ops documentation, dashboard, and alert artifacts from `expected_files` and verification scope.

8. **major — `selector_source` reason match:** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED => stale` relabels running first-sync snapshots from `degraded` to `stale`. This destroys the documented transient classification used by dashboards and operations and is unrelated to completed-snapshot age.

9. **major — Design Decision 3 / Unit Test Plan:** The plan treats an exactly-12-hour-old snapshot as fresh, while the locked ambiguity rule resolves toward the live path. Its listed 11-hour and 13-hour cases do not test the exact boundary despite claiming boundary coverage.

10. **major — Discovery Summary / Unit Test Plan:** The claim that existing unit tests remain green unchanged is false: both completed-status tests construct `completed_at: None`, and the proposed completed arm treats that as stale. The submitted test scope therefore does not account for immediate regressions in existing assertions.

11. **major — Bugatti stale detour:** The proposed probe uses `membership_source = 'github'`, but the local selector serves only `'user_orgs'`, so the fresh control cannot establish local serving. The backdate query also misspells `tempohq-test` as `tempohq-tset`, and the stale assertion expects `tempo-test-contributor` even though the live mock returns only owner and maintainer; the detour cannot prove the claimed transition.

12. **major — Discovery Summary / Slow-path:** `manager-invites-collaborators.test.toml` never touches snapshot state and contains no stale-fallback assertion. Calling it existing stale coverage is contradicted by the complete suite record and makes the stated regression evidence invalid.

13. **minor — expected_files / Bugatti section:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires the corresponding `agent-tests/README.md` inventory row to change in the same seam. That file and obligation are absent.

14. **minor — merge_strategy / Dependencies:** The branch base is twice written as `8b31f0d72`, but seam 0006 HEAD is `8b31f07d2`. The plan therefore gives an incorrect SHA for cutting and stacking the implementation branch.

15. **minor — Design Decision 5:** The cited missing-row location is `self_onboarding.rs:491`, while the recorded revision places it at line 419. This makes the plan's code anchor inaccurate.

16. **minor — Identified Risks:** The cadence-ordering row uses decision level `agent choice`, which is not one of the canonical exact values. Risk-table decision levels are limited to `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`.
