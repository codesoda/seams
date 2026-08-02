REQUEST_CHANGES — The plan contradicts locked FR-5/FR-6 behavior, omits required decision-site and observability work, and proposes invalid deployment and end-to-end evidence.

1. **blocker** — **Anchor:** Design Decision 1 and Proposed Code Changes set `SNAPSHOT_MAX_AGE_HOURS` to `24`, while CH-004 locks the threshold at 12 hours. Every proposed 13-hour stale test would exercise the fresh path under the proposed constant, contradicting the plan's summary and expected outcomes.

2. **blocker** — **Anchor:** `key_points`, Design Decision 1, and Rollback add `TEMPO_SNAPSHOT_MAX_AGE_HOURS`; CH-004 explicitly requires a named code constant with no config, env, or DB plumbing. The proposed operational override violates a locked scope decision.

3. **blocker** — **Anchor:** Design Decision 2 captures `Utc::now()` independently inside `selector_source`/`should_serve_local`; FR-6 requires one caller-captured clock read shared by the served-path decision and its label. The separate evaluations can straddle the threshold and emit a source/reason that does not describe the path actually served.

4. **blocker** — **Anchor:** Design Decision 5 and the proposed `None => false` arm alter the missing-row branch; CH-004 requires `None => !local_is_empty` to remain byte-unchanged. The plan also anchors that arm at line 491, while the recorded revision places it at line 419.

5. **blocker** — **Anchor:** Design Decision 3 defines exactly 12 hours as fresh; CH-004 resolves threshold ambiguity toward the live path. The listed “boundary” tests contain only 11-hour and 13-hour cases, so they do not test the locked exactly-12-hour behavior.

6. **blocker** — **Anchor:** “Call sites unchanged” and the settings integration-test omission ignore the settings endpoint's 20-minute cache return before snapshot lookup. That endpoint can continue serving cached local suggestions after the snapshot crosses the threshold, and CH-004 separately requires stale coverage at both decision sites.

7. **blocker** — **Anchor:** Production Deploy Safety says stacked ancestry eliminates any deploy gate or verification evidence; seam 0006 instead binds this seam to evidence, recorded before merge, that the production schedule is applied and at least one 6-hour cycle completed. Production is manually dispatched and Temporal applies the schedule only after a deployed worker pass, so commit ancestry proves neither condition.

8. **major** — **Anchor:** Proposed `selector_source` match maps every non-failed state to `stale` and explicitly retires `degraded`; the current `degraded` label is the defined first-sync/running-state contract. This mislabels running snapshots and breaks the operational distinction between expected-transient first sync and stale completed data.

9. **major** — **Anchor:** `expected_files` and Proposed Code Changes omit every existing fallback-label contract outside `self_onboarding.rs`: `selector_metrics.rs`, `selector_schema.rs`, `selector_observability_contract_tests.rs`, the ops runbook, dashboard, and alert. As proposed, API metrics reject `stale`, telemetry drops its events, and the exact documented/routed reason sets remain inconsistent.

10. **major** — **Anchor:** Discovery Summary and Unit Test Plan say existing completed tests remain green unchanged, but their shared `snapshot(status)` helper always sets `completed_at: None`. The proposed logic treats that value as stale while those tests assert local serving, and the new `completed_at = None` test would assert the opposite outcome for the same state.

11. **major** — **Anchor:** Bugatti stale detour steps 1, 3, and 4 cannot establish their stated controls: the probe uses `membership_source = 'github'` although local serving selects only `'user_orgs'`; the backdate filters typoed slug `tempohq-tset`; and the live mock does not return `tempo-test-contributor`. The fresh probe, state mutation, and live-member assertion therefore each fail independently, even apart from the proposed 24-hour constant.

12. **major** — **Anchor:** Discovery Summary and Slow-path claim `manager-invites-collaborators.test.toml` already covers stale fallback. The suite never touches snapshot state and does not require suggestions, so it supplies no stale regression evidence.

13. **major** — **Anchor:** `merge_strategy` and the final branch-cut instruction use base SHA `8b31f0d72`; the authoritative seam-0006 HEAD is `8b31f07d2`, which the plan itself uses elsewhere. The submitted branch base is internally inconsistent and does not identify the recorded dependency commit.

14. **minor** — **Anchor:** `expected_files` omits `agent-tests/README.md` despite materially expanding `selected-member-invite-lifecycle.test.toml`. `docs/web/testing.md:66-70` requires that inventory row to change in the same seam.

15. **minor** — **Anchor:** Identified Risks labels the cadence decision level `agent choice`; the canonical allowed values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`. The risk table therefore violates the required decision-level vocabulary.
