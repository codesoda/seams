REQUEST_CHANGES — The plan violates locked FR-5 behavior, path/label atomicity, deploy gating, and required cross-surface coverage, and its proposed tests cannot establish the claimed behavior.

1. **blocker — Design Decision 1 / Proposed Code Changes; the master plan locks the threshold at 12 hours:** `SNAPSHOT_MAX_AGE_HOURS` is set to `24`, so snapshots between 12 and 24 hours old would continue serving local-only results. This also contradicts the plan's title, summary, and claimed locked default.

2. **blocker — Design Decision 1 and front-matter `key_points`; the master plan explicitly forbids config, env, or DB plumbing:** `TEMPO_SNAPSHOT_MAX_AGE_HOURS` is outside the locked seam contract. The proposed operations dial changes a fixed product decision into runtime configuration.

3. **blocker — Design Decision 3 / Unit Test Plan; the master plan resolves threshold ambiguity toward the live path:** The plan makes an exactly-12-hour-old snapshot fresh, while the locked fail-safe rule requires live fallback at the boundary. Its listed 11h/13h tests do not test the exact boundary it claims to pin.

4. **blocker — Design Decision 2 / Proposed Code Changes; FR-6 requires one caller-captured clock read shared by the path and label:** Independent `Utc::now()` calls inside `selector_source` and `should_serve_local` can produce a local label and live path, or the reverse, when the threshold is crossed between calls. “Back-to-back” timing is not structural non-divergence.

5. **blocker — Proposed Code Changes and Integration Test Plan; the settings decision site returns a cached value before reading snapshot state:** Leaving `list_settings_team_suggestions` unchanged permits cached local-only suggestions to serve for up to the 20-minute cache TTL after the snapshot reaches the threshold. FR-5 also requires stale coverage at both decision sites, but the plan explicitly omits a settings stale test.

6. **blocker — Design Decision 5 / `should_serve_local`; the locked missing-row arm is `None => !local_is_empty` and must stay byte-unchanged:** Changing it to `None => false` alters behavior expressly excluded from this seam. The cited location is also wrong: the authoritative arm is at line 419, not 491.

7. **blocker — Production Deploy Safety / Dependencies; seam 0006 imposes a binding pre-merge production-evidence gate:** Stack ancestry only guarantees code ancestry; it does not prove that the manually dispatched production deploy applied the Temporal schedule and completed one 6-hour cycle. The claims that no deploy evidence or external condition is needed directly contradict the recorded constraint.

8. **major — `selector_source` reason match; current `degraded` semantics cover running first-sync rows:** Matching every non-failed state as `stale` mislabels running snapshots and removes the expected-transient `degraded` signal used by operations. Staleness cannot be inferred from `status != failed` alone.

9. **major — `expected_files` / new `stale` fallback reason; the current metric, telemetry, contract, docs, dashboard, and alert reason sets contain only `failed`, `degraded`, and `empty`:** `record_selector_fallback` would silently ignore `stale`, and `SelectorFallbackReason::try_from` would reject it so the exporter drops those events. The plan omits every affected observability contract surface while claiming a distinct stable reason.

10. **major — Discovery Summary / Unit Test Plan; the completed-status unit-test helper sets `completed_at: None`:** The proposed logic treats that value as stale, so `completed_nonempty_serves_local` and `completed_empty_serves_local` cannot remain unchanged and green as claimed.

11. **major — front-matter `merge_strategy` and Dependencies; the authoritative seam-0006 SHA is `8b31f07d2`:** Both branch-point references use the different SHA `8b31f0d72`, contradicting the correct SHA stated elsewhere in the plan and failing to identify the recorded parent commit.

12. **major — Bugatti stale detour step 1; the local selector serves only `membership_source = 'user_orgs'`:** Seeding the probe with `membership_source = 'github'` makes the fresh-control row absent, so the detour cannot prove fresh local serving.

13. **major — Bugatti stale detour step 3; the authoritative org slug is `tempohq-test`:** The update filters on the misspelled `tempohq-tset`, so it backdates no snapshot row and never creates the stale condition.

14. **major — Bugatti stale detour step 4; the live members mock contains only `tempo-test-owner` and `tempo-test-maintainer`:** `tempo-test-contributor` is a local outside-collaborator seed and cannot appear as the claimed proof of live GitHub fallback.

15. **major — Discovery Summary / Slow-path rationale; `manager-invites-collaborators.test.toml` never touches snapshot state or requires suggestions:** Calling it existing stale coverage is false, and running it does not verify stale fallback on the manager surface.

16. **major — `expected_files` / Bugatti expansion; `docs/web/testing.md:66-70` requires the README inventory row to change with a materially expanded suite:** The stale detour materially expands `selected-member-invite-lifecycle.test.toml`, but `agent-tests/README.md` is absent from the seam boundary.

17. **minor — Identified Risks, cadence row; the canonical decision-level values are exact:** `agent choice` is not one of `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.

18. **minor — Identified Risks / Bugatti restore sequence:** A restore step placed after stale assertions does not address a failure that stops execution before that step. No teardown mechanism is specified, so the risk status “Addressed” is unsupported.
