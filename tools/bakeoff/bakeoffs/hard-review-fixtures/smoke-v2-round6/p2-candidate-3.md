REQUEST_CHANGES — The plan violates locked FR-5/FR-6 behavior, omits a required production gate and second decision-site coverage, and proposes tests and observability changes that cannot work as written.

1. **blocker** — **Anchor: Design Decision 1 / Proposed Code Changes; context: FR-5 locks a 12-hour named constant and explicitly forbids config, env, or DB plumbing.** The proposed default is 24 hours and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`, so a 13-hour snapshot would remain local and the stated stale tests would fail under the default configuration.

2. **blocker** — **Anchor: Design Decision 3 / Test Plan; context: FR-5 resolves threshold ambiguity toward the live path.** The plan makes exactly-12-hours-old snapshots fresh with `<= 12h` and provides no exactly-12-hour test despite claiming boundary coverage.

3. **blocker** — **Anchor: Design Decision 2 and “Call sites unchanged”; context: FR-6 requires one caller-captured clock read shared by the served-path and label decisions.** Independent `Utc::now()` reads inside helper invocations can make `selector_source` report a different decision from the subsequent `should_serve_local` call when the threshold is crossed.

4. **blocker** — **Anchor: Design Decision 5 / `should_serve_local`; context: FR-5 requires the missing-row arm `None => !local_is_empty` to stay byte-unchanged.** Changing it to `None => false` alters explicitly locked legacy serving behavior.

5. **blocker** — **Anchor: Proposed Code Changes and Integration Test Plan; context: settings returns a cached suggestion list before loading snapshot state, and FR-5 requires read-time staleness plus stale coverage at both decision sites.** Leaving both settings call-site behavior and `settings_local_selector_integration_tests.rs` unchanged permits stale local results for up to the 20-minute cache TTL and leaves the second required site untested.

6. **blocker** — **Anchor: Production Deploy Safety / Dependencies; context: seam 0006's binding constraint requires production schedule activation and one completed 6-hour cycle to be evidenced before this seam merges.** Stacked ancestry and a shared image tag do not satisfy that operational gate because production is manually dispatched and Temporal applies the schedule only on a later worker pass; the plan incorrectly says no deploy-verification evidence is needed.

7. **major** — **Anchor: `selector_source` reason match; context: existing `degraded` labels represent running first-sync rows and are tracked by dashboards.** `Some(s) if s.status != FAILED => stale` relabels every running row as stale and retires a still-required operational distinction.

8. **major** — **Anchor: `expected_files` and Proposed Code Changes; context: stale is absent from selector metrics, telemetry conversion, the observability snapshot, ops docs, dashboard options, and alert routing.** With those complete contract surfaces unchanged, API metrics discard `stale` and the telemetry exporter drops its events, while operational consumers cannot select or route the new reason.

9. **major** — **Anchor: Discovery Summary and Unit Test Plan; context: the existing completed-status test helper sets `completed_at: None` and both completed tests expect local serving.** The proposed null-timestamp behavior makes those tests fall back live, contradicting the claim that existing unit tests remain unchanged and green.

10. **major** — **Anchor: Bugatti stale detour steps 1, 3, and 4; context: local selection requires `membership_source='user_orgs'`, the org slug is `tempohq-test`, and the live mock returns only owner and maintainer.** The proposed `'github'` probe cannot establish the fresh control, `tempohq-tset` backdates no target row, and `tempo-test-contributor` cannot establish live fallback.

11. **major** — **Anchor: Identified Risks / Bugatti restore; context: the detour mutates shared snapshot and member state before assertions.** A final sequential restore step does not run after an intervening failed assertion, so the plan's claim that explicit restore addresses mid-detour contamination is false.

12. **major** — **Anchor: Discovery Summary and Slow-path Test Plan; context: `manager-invites-collaborators.test.toml` never touches snapshot state or requires suggestions.** It contains no existing stale coverage and cannot serve as the claimed stale regression test.

13. **major** — **Anchor: `expected_files` / Bugatti section; context: `docs/web/testing.md:66-70` requires the `agent-tests/README.md` inventory row to change when a suite is materially expanded.** The multi-step stale detour is a material expansion, but the required README update is absent from both scope and expected files.

14. **minor** — **Anchor: `merge_strategy` and Dependencies; context: seam 0006's exact commit is `8b31f07d2`.** The branch point is twice written as `8b31f0d72`, conflicting with both ground truth and the correct hash elsewhere in the plan.

15. **minor** — **Anchor: Design Decision 5; context: the recorded missing-row arm is at `self_onboarding.rs:419`.** The plan anchors it at line 491.

16. **minor** — **Anchor: Discovery Summary; context: the authoritative seam-0006 state records the commit, branch, PR, cadence, and production-ordering constraint but no CI result.** The claim that PR #2049 is “CI green” asserts evidence absent from the complete process record.

17. **minor** — **Anchor: Identified Risks decision-level column; context: canonical values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`.** The value `agent choice` is not a valid decision level.
