REQUEST_CHANGES — The plan violates locked FR-5/FR-6 contracts, omits required second-site coverage, and relies on false test and deployment assumptions.

1. **blocker — Design Decision 1 / Proposed Code Changes:** The plan sets `SNAPSHOT_MAX_AGE_HOURS` to `24`, while CH-004 locks the threshold to 12 hours; its proposed 13-hour stale tests also contradict the proposed 24-hour implementation. This would keep snapshots serving locally for twice the permitted age.

2. **blocker — Design Decision 1 / Seam Boundary:** The `TEMPO_SNAPSHOT_MAX_AGE_HOURS` override violates the locked requirement that the threshold be a named code constant with “no config, env, or DB plumbing.” This expands the contract into explicitly excluded operational configuration.

3. **blocker — Design Decision 3 / Test Plan:** Treating an exactly-12-hour-old snapshot as fresh via `<=` contradicts the locked instruction that threshold ambiguity resolves toward the live path. The proposed tests omit the exact 12-hour boundary and therefore do not verify the required comparison.

4. **blocker — Design Decision 2 / Proposed Code Changes:** Independent `Utc::now()` calls inside `selector_source` and `should_serve_local` violate FR-6’s requirement for one caller-captured clock read shared by the served-path decision and its label. The two evaluations can straddle the threshold, so the emitted source can diverge from the path actually served.

5. **blocker — Design Decision 5 / `should_serve_local`:** Changing `None => !local_is_empty` to `None => false` directly violates the locked requirement that the missing-row legacy branch stay byte-unchanged. This also introduces serving behavior outside the approved stale-completed-row slice.

6. **blocker — Integration Test Plan / expected_files:** FR-5 explicitly requires stale coverage at both `list_team_suggestions` and `list_settings_team_suggestions`, but the plan rejects a settings-route stale test and omits `crates/api/tests/settings_local_selector_integration_tests.rs`. Shared helper tests do not satisfy the locked per-decision-site requirement.

7. **blocker — Production Deploy Safety:** Stacked ancestry does not prove that seam 0006’s Temporal schedule is live in production: production deploy is manual, schedule application occurs on a later worker pass, and seam 0006 requires evidence of both schedule application and one completed 6-hour cycle before this seam merges. The claim that no deploy-verification evidence is needed contradicts that binding constraint.

8. **major — `selector_source` Proposed Code Changes:** `Some(s) if s.status != FAILED => STALE` mislabels running first-sync rows as stale and removes the existing `degraded` classification. The context states that operations track `degraded` as expected-transient, so this changes established telemetry semantics unrelated to completed-snapshot age.

9. **major — Discovery Summary / Unit Test Plan:** The claim that existing completed-status unit tests remain green unchanged is false: their shared `snapshot(status)` helper sets `completed_at: None`, while the plan makes a completed row with no completion time fall back live. Both existing tests assert local serving and would fail without fixture changes.

10. **major — Discovery Summary / Slow-path:** `manager-invites-collaborators.test.toml` has no stale coverage, never touches snapshot state, and does not require suggestions to appear. Running it unchanged cannot provide the claimed manager-surface stale regression evidence.

11. **major — Bugatti stale detour, step 1:** The probe is seeded with `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The fresh control therefore cannot prove local serving and should not find the proposed probe.

12. **major — expected_files / Bugatti stale detour:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating that suite’s inventory row in `agent-tests/README.md`, but the file and obligation are absent from the plan. This contradicts the repository testing standard at `docs/web/testing.md:66-70`.

13. **major — Front matter `merge_strategy` / Dependencies:** The branch base is twice given as `8b31f0d72`, which is not seam 0006’s authoritative commit `8b31f07d2`; another dependency bullet uses the correct SHA. The inconsistent base makes the claimed stack ancestry unverifiable as submitted.

14. **major — Identified Risks / Bugatti stale detour:** A final restore step does not address the stated mid-detour failure case because a failed assertion can prevent that step from running. The plan’s “Addressed” status is unsupported and leaves shared snapshot/probe state contaminated after failure.

15. **minor — Identified Risks:** The cadence-ordering row uses decision level `agent choice`, but the canonical levels are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`. The risk table is not process-conformant.
