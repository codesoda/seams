REQUEST_CHANGES — The plan violates locked FR-5/FR-6 contracts, omits required coverage and deploy evidence, and proposes tests that cannot establish the claimed behavior.

1. **blocker — Design Decision 1 / Proposed Code Changes:** The proposed `SNAPSHOT_MAX_AGE_HOURS` value is `24`, while CH-004 locks the threshold at 12 hours. This would serve local-only results for snapshots the acceptance contract defines as stale.

2. **blocker — Front matter `key_points` / Design Decision 1:** `TEMPO_SNAPSHOT_MAX_AGE_HOURS` directly violates the locked requirement for a named code constant with “no config, env, or DB plumbing.” The override makes the locked serving threshold mutable at runtime.

3. **blocker — Design Decision 3 / Test Plan, Unit:** Treating an exactly-12-hour-old snapshot as fresh contradicts the locked instruction that threshold ambiguity resolves toward the live path. The listed 11h/13h tests also omit the exact-threshold case they claim to pin.

4. **blocker — Design Decision 5 / Proposed Code Changes:** Changing the missing-row arm from `None => !local_is_empty` to `None => false` violates the explicit requirement that this legacy branch stay byte-unchanged.

5. **blocker — Design Decision 2 / Proposed Code Changes:** Independent `Utc::now()` calls inside `selector_source` and `should_serve_local` violate FR-6’s requirement for one caller-captured clock read shared by the served-path decision and emitted label. The two route calls can straddle the threshold, so path and telemetry are not structurally incapable of divergence.

6. **blocker — Test Plan, Integration / `expected_files`:** FR-5 requires stale coverage at both decision sites, but the plan explicitly declines a stale settings test and omits `crates/api/tests/settings_local_selector_integration_tests.rs`. Shared helper unit coverage does not satisfy the required route-level coverage at each site.

7. **blocker — Production Deploy Safety:** Stacked ancestry does not satisfy seam 0006’s binding gate requiring the 6h schedule to be live in production, with one cycle completed and evidence recorded before merge. Production deploy is manual and Temporal applies the schedule only after a worker pass, so a common code SHA cannot prove production activation.

8. **major — Bugatti stale detour, step 1:** The probe is seeded with `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The fresh-control lookup therefore cannot prove local serving as claimed.

9. **major — Discovery Summary / Slow-path:** The claim that `manager-invites-collaborators.test.toml` already covers stale fallback is false; the context pack says it never touches snapshot state and has no stale assertion. Its regression run cannot serve as the stated existing stale coverage.

10. **major — Discovery Summary / Test Plan, Unit:** Existing completed-status tests cannot remain unchanged: their helper sets `completed_at: None`, while the proposed completed arm requires `completed_at.is_some_and(...)`. Both existing tests that assert local serving would switch to fallback.

11. **major — Proposed Code Changes, `selector_source`:** Mapping every non-failed row to `stale` removes the existing `degraded` classification for running first-sync rows. This changes an operations-visible transient state into stale and invalidates the documented dashboard distinction outside the seam’s staleness contract.

12. **major — Bugatti stale detour / `expected_files`:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its `agent-tests/README.md` inventory row in the same seam. The plan omits that file and obligation.

13. **major — Front matter `merge_strategy` / Dependencies:** The stated branch point `8b31f0d72` is not seam 0006’s HEAD; the authoritative SHA is `8b31f07d2`. The plan is internally inconsistent because its report reference uses the correct SHA while both branch-cut instructions use the wrong one.

14. **minor — Identified Risks, cadence row:** The decision level `agent choice` is not one of the three canonical exact labels. The context pack requires `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.
