REQUEST_CHANGES — The plan contradicts locked behavior, breaks selector-label invariants, and omits required route, observability, deployment, and e2e obligations.

1. **blocker** — **Design Decisions 1 / Proposed Code Changes**: `SNAPSHOT_MAX_AGE_HOURS` is defined as 24 and is overridable through `TEMPO_SNAPSHOT_MAX_AGE_HOURS`, but CH-004 locks a 12-hour named constant and explicitly forbids config, env, and DB plumbing. The default implementation would serve snapshots for 24 hours and violates the locked contract.

2. **blocker** — **Design Decisions 2–3**: Each helper independently calls `chrono::Utc::now()`, while FR-6 requires one caller-captured clock read shared by the decision and label. The plan also treats exactly 12 hours as fresh, but the locked ambiguity rule resolves toward the live path.

3. **major** — **Proposed Code Changes / selector_source**: The proposed match labels every non-failed snapshot as `stale`, including `running` first-sync rows whose locked label is `degraded`. This makes `fallback_reason` diverge from the actual reason and retires an existing contract required by dashboards and runbooks.

4. **major** — **Design Decision 5 / Proposed Code Changes**: Changing `None => !local_is_empty` to `None => false` violates the locked requirement that the missing-row branch remain byte-unchanged. The context pack places that branch at line 419, not the plan’s cited line 491.

5. **major** — **Test Plan, Unit**: The plan says existing completed-status tests remain green, but their `snapshot(status)` helper sets `completed_at: None` and both completed tests assert local serving. The proposed `is_some_and(...)` condition makes those rows fall back instead.

6. **blocker** — **Test Plan, Integration**: FR-5 requires stale coverage at both decision sites, but the plan adds only onboarding coverage and explicitly excludes settings coverage. The settings route checks a 20-minute suggestions cache before reading snapshot state, so stale local results can continue to be served without evaluating the new helper.

7. **major** — **Expected files / selector reason**: Adding `stale` without updating the complete downstream reason contracts is incomplete. `selector_metrics.rs` tracks only `failed|degraded|empty`, telemetry rejects `stale`, the observability snapshot contains the old exact set, and the ops docs, dashboard variable, and alert annotation all enumerate only the old labels.

8. **major** — **Bugatti stale detour, steps 1–3**: The probe is seeded with `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`, which is the value written by snapshot sync. The fresh-control assertion therefore cannot prove local serving.

9. **major** — **Bugatti stale detour, step 4**: The plan expects `tempo-test-contributor` from the live GitHub response, but the complete mock inventory contains only `tempo-test-owner` and `tempo-test-maintainer`; the contributor is only a local outside collaborator. The stale assertion’s expected live result is false.

10. **major** — **Discovery Summary / Verification, Slow-path**: The plan claims `manager-invites-collaborators.test.toml` already covers stale fallback, but the context pack says it never touches snapshot state and has no stale assertion. The proposed verification command consequently does not provide the claimed regression coverage.

11. **major** — **Production Deploy Safety**: Stack ancestry does not establish production activation. Production deploy is manual, and seam 0006’s report requires live schedule application plus at least one completed 6-hour cycle, with evidence recorded before this behavior reaches production; the plan incorrectly says no deploy-verification evidence is needed.

12. **major** — **Bugatti changes / Expected files**: The stale detour materially expands `selected-member-invite-lifecycle.test.toml`, triggering the testing rule requiring the corresponding `agent-tests/README.md` inventory row update. That required file and obligation are absent.

13. **minor** — **Front matter / Discovery Summary / Dependencies**: Seam 0006’s canonical commit is `8b31f07d2`, but the plan repeatedly uses `8b31f0d72` for the merge base and dependency. The stated branch ancestry and seam dependency do not identify the recorded seam commit.

14. **minor** — **Identified Risks**: The cadence risk uses `agent choice`, but the canonical risk decision levels are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`. The plan’s process-state value is not one of the allowed levels.
