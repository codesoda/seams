REQUEST_CHANGES — The plan violates multiple locked FR-5/FR-6 decisions and cannot provide the required deployment or test evidence.

1. **blocker** — **Design Decisions 1 / Proposed Code Changes:** The proposed default is `SNAPSHOT_MAX_AGE_HOURS = 24`, while CH-004 locks the threshold to 12 hours. The planned 13-hour stale tests would therefore exercise the local path rather than the asserted fallback.

2. **blocker** — **Summary / Design Decisions 1:** `TEMPO_SNAPSHOT_MAX_AGE_HOURS` contradicts the master plan's explicit requirement for a named code constant with no config, environment, or DB plumbing. The override also permits deployed behavior to violate the locked 12-hour contract.

3. **blocker** — **Design Decisions 2 / Proposed Code Changes:** Calling `Utc::now()` independently in `selector_source` and `should_serve_local` violates FR-6's required single caller-captured clock read. At the threshold, the first call can label the source local while the second call serves the live path.

4. **blocker** — **Design Decisions 5 / `should_serve_local`:** Changing `None => !local_is_empty` to `None => false` directly violates the locked requirement that the missing-row legacy branch remain byte-unchanged.

5. **blocker** — **Design Decisions 3:** Treating exactly 12 hours as fresh contradicts the locked fail-safe rule that threshold ambiguity resolves toward the live path. The proposed `<=` comparison implements the prohibited direction.

6. **blocker** — **Test Plan / expected_files:** FR-5 requires stale coverage at both `list_team_suggestions` and `list_settings_team_suggestions`, but the plan explicitly rejects a settings route test and omits `crates/api/tests/settings_local_selector_integration_tests.rs`. Shared-helper unit tests do not exercise the second decision site.

7. **blocker** — **Production Deploy Safety:** Stacked ancestry and a shared image tag do not satisfy seam 0006's binding gate: the 6-hour production schedule must be applied, complete one cycle, and have evidence recorded before this seam merges. Production is manually dispatched and Temporal applies the schedule only on a later worker pass, so the claim that no merge gate or deploy evidence is needed is false.

8. **major** — **Front matter `merge_strategy` / Dependencies:** The branch point is given as `8b31f0d72`, but the authoritative seam 0006 HEAD is `8b31f07d2`. The plan also cites the correct SHA elsewhere, making its base instructions internally inconsistent.

9. **major** — **Proposed Code Changes, `selector_source`:** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED` relabels running first-sync rows as `stale` and removes the existing `degraded` reason. The context defines `degraded` as the expected-transient running state tracked by operations, so this changes telemetry beyond stale completed snapshots.

10. **major** — **Discovery Summary / Unit Test Plan:** The claim that existing unit tests remain unchanged and green is false. Both completed-status tests construct `completed_at: None` and expect local serving, while Design Decision 4 changes that exact state to stale fallback.

11. **major** — **Bugatti stale detour, step 1:** The probe is seeded with `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The fresh-control assertion cannot establish local serving because the probe cannot appear there.

12. **major** — **Discovery Summary / Slow-path:** `manager-invites-collaborators.test.toml` has no stale coverage, never touches snapshot state, and does not require suggestions. Running it cannot supply the claimed manager-surface stale regression evidence.

13. **major** — **Bugatti stale detour / expected_files:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its `agent-tests/README.md` inventory row under `docs/web/testing.md:66-70`. The plan includes neither that change nor the README in `expected_files`.

14. **major** — **Unit Test Plan:** The listed ages are 11 and 13 hours, so no test pins behavior at exactly 12 hours despite the plan claiming boundary coverage. This leaves its disputed comparison semantics unverified.

15. **minor** — **Identified Risks, cadence row:** The decision level `agent choice` is not one of the three canonical exact values. The context requires `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.
