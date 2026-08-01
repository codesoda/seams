REQUEST_CHANGES — The plan violates locked FR-5 and FR-6 behavior, omits required second-site and observability work, and specifies tests that cannot pass.

1. **blocker — Design Decision 1 / Proposed Code Changes vs. master-plan CH-004:** `SNAPSHOT_MAX_AGE_HOURS` is set to 24 even though the locked threshold is 12 hours. The proposed 13-hour unit, integration, and Bugatti cases would remain on the local path under the proposed implementation.

2. **blocker — Design Decision 1 / Seam Boundary vs. master-plan CH-004:** `TEMPO_SNAPSHOT_MAX_AGE_HOURS` adds env/config plumbing that the locked decision explicitly excludes. The claimed operational override is outside the approved seam contract.

3. **blocker — Design Decisions 2-3 vs. FR-5 and FR-6:** The plan makes exactly-12-hour snapshots fresh and takes separate `Utc::now()` reads, while the locked contract resolves threshold ambiguity toward live fallback and requires one caller-captured clock read shared by path and label. Back-to-back reads can straddle the boundary and emit a source label that disagrees with the served path.

4. **blocker — Design Decision 5 / Proposed Code Changes vs. master-plan CH-004:** Changing the missing-row arm to `None => false` directly violates the requirement that `None => !local_is_empty` remain byte-unchanged. The cited location is also wrong: the authoritative revision places the arm at line 419, not line 491.

5. **blocker — Integration Test Plan / Proposed Code Changes vs. FR-5 second-site requirement:** The plan explicitly omits stale coverage for `list_settings_team_suggestions`, although FR-5 requires stale coverage at both decision sites. The settings route returns a cached local response before reading snapshot state, so leaving the call site unchanged can continue serving local results for up to the 20-minute cache TTL after the snapshot crosses the threshold.

6. **blocker — Production Deploy Safety vs. seam 0006 binding deploy constraint:** Stacked ancestry proves only that the cadence code is present; it does not prove that the manually dispatched production deploy applied the Temporal schedule or completed one 6-hour cycle. Seam 0006 requires that live-production evidence to be recorded before this behavior seam merges, contrary to the plan's claim that no merge gate or deploy evidence is needed.

7. **major — Proposed Code Changes / `selector_source` reason match vs. existing reason contract:** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED => stale` reclassifies running/first-sync snapshots from `degraded` to `stale`. This breaks the documented transient meaning and the dashboards that distinguish sustained failures from expected first-sync degradation.

8. **major — Expected Files / Proposed Code Changes vs. complete observability surfaces:** Adding `fallback_reason="stale"` without changing `crates/api/src/observability/selector_metrics.rs` means the fallback counter discards it, and without changing `crates/telemetry/src/selector_schema.rs` the exporter drops its events. The plan also omits the exact observability contract test, ops documentation, dashboard reason options, alert routed-reason annotation, and the helper rustdoc whose complete reason set currently contains only `failed`, `degraded`, and `empty`.

9. **major — Unit Test Plan / Discovery Summary vs. `selector_instrumentation_tests`:** The claim that existing tests remain unchanged and green is false because their `snapshot(status)` helper sets `completed_at: None`. Both existing completed-status tests currently expect local serving and would switch to fallback under the proposed completed-without-timestamp rule.

10. **major — Test Plan boundary coverage vs. master-plan CH-004:** The listed unit cases cover only 11 and 13 hours, not the exact 12-hour boundary whose fail-safe semantics are locked. Calling these boundary tests does not pin the required comparison behavior.

11. **major — Discovery Summary / Slow-path claim vs. `manager-invites-collaborators.test.toml`:** The plan relies on this suite as existing stale coverage, but the suite never touches snapshot state and makes no stale-fallback assertion. Its green result cannot supply the claimed manager/settings-surface evidence.

12. **major — Bugatti stale detour step 1 vs. selector seed contract:** The probe is seeded with `membership_source = 'github'`, while the local selector serves only `membership_source = 'user_orgs'`. The fresh-control assertion therefore cannot establish local serving and should fail before staleness is exercised.

13. **major — Bugatti stale detour step 3 vs. authoritative org identity:** The backdate query uses the misspelled slug `tempohq-tset` instead of `tempohq-test`. It updates no target snapshot row, so the stale assertion does not test stale state.

14. **major — Bugatti stale detour step 4 vs. live-GitHub mock inventory:** The plan expects `tempo-test-contributor` from live GitHub, but the mock returns exactly `tempo-test-owner` and `tempo-test-maintainer`; the contributor exists only as a local outside-collaborator seed. The asserted live-path witness is impossible.

15. **major — Expected Files / Bugatti expansion vs. `docs/web/testing.md:66-70`:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its `agent-tests/README.md` inventory row in the same seam. That required file and obligation are absent from the plan.

16. **major — Front matter `merge_strategy` / Dependencies vs. deploy stack state:** The proposed branch base is written as `8b31f0d72`, but seam 0006 HEAD is `8b31f07d2`. The plan is internally inconsistent because its Discovery Summary uses the authoritative SHA while its branch-cut instructions use the wrong one.

17. **minor — Identified Risks, Bugatti cleanup row:** A final restore step does not address a detour that aborts on an earlier failed assertion; in that case the backdated state or probe rows remain. The risk's `Addressed` status is unsupported by the stated execution sequence.

18. **minor — Identified Risks `Decision level` vs. canonical process values:** `agent choice` and `Agent must check instructions` do not consistently use the exact allowed labels; the cadence row must use one of `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`. The table therefore does not conform to the authoritative decision-level vocabulary.
