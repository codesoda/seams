REQUEST_CHANGES — The plan violates locked serving semantics, observability invariants, deployment gates, and required two-surface coverage.

1. **blocker — Design Decision 1 / Proposed Code Changes:** The proposed default is `SNAPSHOT_MAX_AGE_HOURS = 24`, while CH-004 locks the threshold at 12 hours. Without an override, snapshots from 12 through 24 hours old would continue serving local results.

2. **blocker — Design Decision 2 / Proposed Code Changes:** The plan takes separate internal `Utc::now()` reads in time-dependent helpers while each caller invokes `selector_source` and `should_serve_local` separately. FR-6 requires one caller-captured clock read shared by the served-path decision and its labels, so the proposed structure permits boundary-time path/label divergence.

3. **blocker — Production Deploy Safety / Dependencies:** The claim that stacked ancestry and a shared image eliminate a deploy gate contradicts seam 0006's binding requirement for production evidence before merge: the new schedule must be applied and at least one 6-hour cycle must complete. Production is manually dispatched and the Temporal schedule is applied only on a later worker pass, so code ancestry does not prove cadence activation.

4. **blocker — Design Decision 5 / `should_serve_local`:** Changing the missing-row arm from `None => !local_is_empty` to `None => false` directly violates the locked requirement that this legacy branch remain byte-unchanged. This changes serving behavior outside the approved stale-completed-row case.

5. **major — Design Decision 1 / Seam Boundary:** `TEMPO_SNAPSHOT_MAX_AGE_HOURS` is forbidden by the master plan's explicit “no config, env, or DB plumbing” decision. The claimed operations escape hatch expands the locked scope and makes the product threshold mutable.

6. **major — Design Decision 3 / Unit Test Plan:** The plan treats an exactly 12-hour-old snapshot as fresh and tests only 11- and 13-hour cases, while the master plan resolves threshold ambiguity toward the live path. This also contradicts the front-matter summary that says `12+` hours falls back.

7. **major — `selector_source` Proposed Code Changes:** `Some(s) if s.status != FAILED => stale` relabels running first-sync rows from `degraded` to `stale` and removes an operations-tracked state. The repository contract assigns `degraded` to these expected-transient rows, so this is neither an accurate stale reason nor an in-scope label change.

8. **major — Integration Test Plan / expected_files:** The plan explicitly omits stale coverage for `list_settings_team_suggestions`, although FR-5 requires stale coverage at both decision sites and the settings suite has no live-fallback test today. Shared-helper unit tests do not exercise the second route-level decision site.

9. **major — Discovery Summary / Unit Test Plan:** The claim that existing completed-status unit tests remain green unchanged is false: their helper sets `completed_at: None`, and the proposed logic classifies that value as stale. Both existing completed tests currently assert local serving and therefore conflict with the proposed behavior.

10. **major — Bugatti stale detour, seed probe:** The probe is seeded with `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The fresh control therefore cannot prove local serving and will not establish the stale-to-live transition.

11. **major — Discovery Summary / Slow-path:** `manager-invites-collaborators.test.toml` is claimed as existing stale regression coverage, but the context pack states that it never touches snapshot state and has no stale-fallback assertion. Running it does not supply the stated manager-surface evidence.

12. **major — Bugatti stale detour / expected_files:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its `agent-tests/README.md` inventory row in the same seam. That file and obligation are absent from both the boundary and `expected_files`.

13. **minor — Bugatti stale detour / Identified Risks:** Restoration is sequenced after assertions, so the plan does not establish that cleanup runs when an earlier detour step fails. An explicit final step does not substantiate the risk-table claim that mid-detour contamination is addressed.

14. **minor — Front matter `merge_strategy` / Dependencies:** The branch-point SHA is twice written as `8b31f0d72`, but seam 0006's authoritative HEAD is `8b31f07d2`; other plan sections use the latter. The submitted branch-cut instruction therefore identifies the wrong commit.

15. **minor — Identified Risks, cadence row:** The decision level `agent choice` is not one of the canonical exact values. The allowed value for that level is `Agent may decide`.
