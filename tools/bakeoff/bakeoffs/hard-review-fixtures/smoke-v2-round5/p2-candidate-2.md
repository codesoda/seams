REQUEST_CHANGES — The plan contradicts locked FR-5/FR-6 behavior, omits required second-site and observability work, falsely dismisses the production gate, and specifies an E2E test that cannot exercise stale fallback.

1. **blocker — Design Decision 1 / Proposed Code Changes vs. CH-004 locked 12-hour threshold:** The proposed constant is `SNAPSHOT_MAX_AGE_HOURS: i64 = 24`, so 13-hour snapshots remain local despite the title, summary, and FR-5. The proposed 13-hour stale tests therefore fail under the specified implementation.

2. **blocker — Design Decision 1 / key point vs. CH-004 prohibition on configuration:** `TEMPO_SNAPSHOT_MAX_AGE_HOURS` directly violates the locked requirement for a named code constant with “no config, env, or DB plumbing.”

3. **blocker — Design Decision 2 / unchanged call sites vs. FR-6 single-clock invariant:** Calling `Utc::now()` independently inside `selector_source` and `should_serve_local` permits the emitted label decision and served-path decision to straddle the threshold. FR-6 requires one caller-captured clock read shared by both decisions.

4. **blocker — Design Decision 3 / Test Plan vs. CH-004 threshold ambiguity rule:** The plan serves local data at exactly 12 hours, while the locked fail-safe rule resolves the boundary toward the live path. No proposed test covers the exact boundary despite the claim that boundary tests pin it.

5. **blocker — Design Decision 5 / Proposed Code Changes vs. locked missing-row behavior:** Changing `None => !local_is_empty` to `None => false` violates the requirement that the legacy missing-row branch remain byte-unchanged. The cited line 491 is also wrong; the authoritative revision places that arm at line 419.

6. **blocker — Proposed Code Changes and Integration Test Plan vs. FR-5 second decision site:** Leaving the settings call site unchanged lets its 20-minute cache return local suggestions without any read-time snapshot check, including after the snapshot crosses the stale boundary. Omitting a settings stale integration test also violates the explicit requirement for stale coverage at both decision sites; that suite currently has no live-fallback test at all.

7. **major — `selector_source` reason match vs. existing fallback contract:** `Some(s) if s.status != FAILED => stale` relabels running/first-sync snapshots from `degraded` to `stale`. This destroys the documented transient distinction used by operations rather than merely adding a stale-completed reason.

8. **major — `expected_files` / new `stale` label vs. complete related-artifact list:** The plan omits `selector_metrics.rs`, whose allowlist would ignore `stale`, and `selector_schema.rs`, whose conversion would reject it and cause exported events to be dropped. It also omits the observability contract snapshot, ops runbook, dashboard, and alert reason set, all of which enumerate the complete existing labels.

9. **blocker — Production Deploy Safety / dependency risk vs. seam 0006 binding constraint:** Stack ancestry and a shared image do not prove the new Temporal schedule is live or that a 6-hour cycle completed; production is manually dispatched and schedule application occurs only on a later worker pass. Seam 0006 requires that live-production evidence be recorded before this seam merges, contrary to the plan’s claim that no merge gate or deploy evidence is needed.

10. **major — Discovery Summary / Unit Test Plan vs. current unit fixtures:** Existing completed-status tests use `completed_at: None`; the proposed completed-arm treats those rows as stale. Those tests are affected and cannot remain green unchanged as claimed.

11. **major — Discovery Summary / Slow-path plan vs. manager suite facts:** `manager-invites-collaborators.test.toml` never touches snapshot state and contains no stale-fallback assertion. Treating it as existing stale coverage makes the stated regression run irrelevant to this behavior.

12. **major — Bugatti seed probe vs. selector data contract:** The probe uses `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The fresh control therefore cannot prove local serving.

13. **major — Bugatti backdate step vs. authoritative org slug:** The update targets `tempohq-tset`, not `tempohq-test`, so it does not backdate the intended org’s snapshot and cannot trigger stale fallback.

14. **major — Bugatti stale assertion vs. live-mock inventory:** The plan requires `tempo-test-contributor` to appear from live GitHub, but the mock returns exactly `tempo-test-owner` and `tempo-test-maintainer`; the contributor exists only as a local outside collaborator. The asserted live-path proof is impossible.

15. **major — `expected_files` / materially expanded Bugatti suite vs. testing documentation:** Expanding `selected-member-invite-lifecycle.test.toml` requires updating its inventory row in `agent-tests/README.md`, but that file is absent from both the plan and expected files.

16. **major — `merge_strategy` and Dependencies vs. canonical seam 0006 SHA:** The branch point is twice written as `8b31f0d72`, while the authoritative commit is `8b31f07d2`; the plan also uses the correct SHA elsewhere, making its dependency instructions internally inconsistent.

17. **minor — Identified Risks decision-level column vs. canonical process values:** The cadence row uses `agent choice`, which is not one of the exact allowed values `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.
