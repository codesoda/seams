REQUEST_CHANGES — The plan violates locked threshold, decision-path, coverage, and deployment contracts, and several proposed tests cannot establish the claimed behavior.

1. **blocker — Design Decision 1 / Proposed Code Changes:** `SNAPSHOT_MAX_AGE_HOURS` is set to `24`, while CH-004 locks the threshold at 12 hours. The implementation would continue serving snapshots for an additional 12 hours and contradicts the plan title and summary.

2. **blocker — Front matter `summary` and `key_points`, Design Decision 1:** The `TEMPO_SNAPSHOT_MAX_AGE_HOURS` override violates the locked requirement that the threshold be a named constant with no config, env, or DB plumbing. The proposed operational dial changes a locked product contract at runtime.

3. **blocker — Design Decision 2 / Proposed Code Changes:** Separate `Utc::now()` calls inside `selector_source` and `should_serve_local` violate FR-6's requirement for one caller-captured clock read shared by the label and served-path decision. Because each handler calls `selector_source` and then `should_serve_local`, crossing the threshold between calls can emit `local` while serving the live path.

4. **blocker — Design Decision 5 / `should_serve_local`:** Changing `None => !local_is_empty` to `None => false` directly violates CH-004's requirement that the missing-row legacy branch remain byte-unchanged. This also changes behavior outside the completed-snapshot staleness case.

5. **blocker — Design Decision 3 / Unit Test Plan:** The `<= 12h` rule serves local data at exactly 12 hours, while the master plan resolves threshold ambiguity toward the live path. The listed 11-hour and 13-hour tests do not exercise the exact locked boundary despite the claim that boundary tests pin it.

6. **blocker — Integration Test Plan / `expected_files`:** FR-5 requires stale coverage at both decision sites, but the plan omits a stale test in `settings_local_selector_integration_tests.rs`. The context pack states that suite has no live-fallback test today, so shared helper tests and onboarding coverage do not satisfy the per-site requirement.

7. **blocker — Production Deploy Safety:** Stacked ancestry does not satisfy seam 0006's binding requirement that the 6-hour schedule be live in production and complete one cycle, with evidence recorded before this seam merges. Production is manually dispatched and Temporal applies the schedule only after a worker pass, so a shared image ancestry cannot make the required activation ordering automatic.

8. **blocker — Bugatti stale detour, step 1:** The probe is seeded with `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The fresh-control assertion therefore cannot prove local serving and is expected not to find the probe.

9. **major — Proposed `selector_source` match:** `Some(s) if s.status != FAILED => stale` relabels running first-sync rows from `degraded` to `stale`. The context pack identifies `degraded` as an expected-transient operational signal, so retiring it is an unrelated label-contract change and makes the reason inaccurate.

10. **major — Discovery Summary / Unit Test Plan:** The claim that existing unit tests remain unchanged and green is false. Their `snapshot(status)` helper sets `completed_at: None`, so both completed-status tests would switch from their asserted local path to stale fallback under the proposed completed arm.

11. **major — Discovery Summary / Slow-path:** `manager-invites-collaborators.test.toml` contains no stale coverage, never touches snapshot state, and does not require suggestions to appear. Describing its run as retained stale-fallback coverage is contradicted by the context pack.

12. **major — Bugatti plan / `expected_files`:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its `agent-tests/README.md` inventory row in the same seam. The plan neither lists nor proposes that required file change.

13. **major — Front matter `merge_strategy` / Dependencies:** The branch point is written as `8b31f0d72`, but seam 0006 HEAD is `8b31f07d2`; the plan also uses the correct SHA elsewhere. The inconsistent base identifier makes the stated stack cut non-reproducible.

14. **minor — Identified Risks, cadence row:** The decision level `agent choice` is not one of the canonical exact values. The context pack permits only `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.
