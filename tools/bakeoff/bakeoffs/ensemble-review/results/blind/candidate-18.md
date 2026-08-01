REQUEST_CHANGES — The plan violates locked FR-5/FR-6 behavior, omits required coverage and label integrations, and contains false repository and deploy-state claims.

1. **blocker — Design Decision 1 / Proposed Code Changes; the master plan locks a 12-hour named constant.** The proposed `SNAPSHOT_MAX_AGE_HOURS` is `24`, so 13-hour snapshots and every proposed 13-hour stale test remain fresh under the default behavior.

2. **blocker — Design Decision 1 / key points; the master plan explicitly forbids config, env, or DB plumbing.** `TEMPO_SNAPSHOT_MAX_AGE_HOURS` violates that locked scope, and the claimed operational override is not an allowed design choice.

3. **blocker — Design Decision 2; FR-6 requires one caller-captured clock read shared by the serving decision and label.** Independent `Utc::now()` calls inside `selector_source` and `should_serve_local` can straddle the threshold and emit a label for a path that is not served; being back-to-back does not satisfy structural non-divergence.

4. **blocker — Proposed Code Changes, "Call sites unchanged"; the settings route returns its 20-minute cache before reading snapshot state.** A locally sourced cache entry can continue serving after the snapshot crosses 12 hours, so the plan does not implement read-time staleness at the settings decision site required by FR-5.

5. **blocker — Design Decision 5 / `self_onboarding.rs:491`; the locked missing-row arm is `None => !local_is_empty` at line 419 and must stay byte-unchanged.** Changing it to `None => false` violates an explicit locked decision and the cited line is wrong.

6. **blocker — Design Decision 3; the master plan resolves threshold ambiguity toward the live path.** Treating exactly 12 hours as fresh is the opposite policy, and the test plan contains no exact-boundary case to pin the required behavior.

7. **blocker — Production Deploy Safety; seam 0006 requires production evidence that its schedule is applied and one 6-hour cycle has completed before this seam merges.** Stacked ancestry and a shared image tag do not activate the Temporal schedule before API traffic; the plan explicitly discards the required merge gate and evidence.

8. **major — `selector_source` reason match; the repository defines `degraded` for running/first-sync rows.** Matching every non-failed row as `stale` retires a live operational distinction, contradicts the helper rustdoc, and mislabels running snapshots as stale.

9. **major — Expected files / Proposed Code Changes; the complete tracked reason sets contain only `failed`, `degraded`, and `empty`.** Adding `stale` without changing `crates/api/src/observability/selector_metrics.rs`, `crates/telemetry/src/selector_schema.rs`, `crates/api/tests/selector_observability_contract_tests.rs`, `docs/ops/member-sync-selector.md`, and both monitoring definitions makes metrics ignore it, makes the exporter drop its events, and leaves contracts and runbooks false.

10. **major — Integration Test Plan; FR-5 requires stale coverage at both selector decision sites.** Omitting `crates/api/tests/settings_local_selector_integration_tests.rs` leaves the settings route—and its pre-decision cache—without the mandated stale-path test.

11. **major — Discovery Summary / Unit Test Plan; the existing completed-status helper sets `completed_at: None`.** The proposed rule treats those rows as stale, so `completed_nonempty_serves_local` and `completed_empty_serves_local` will fail rather than remain green unchanged.

12. **major — Bugatti seed probe; the local selector only serves `membership_source = 'user_orgs'`.** Seeding the probe with `membership_source = 'github'` makes the fresh-control assertion fail.

13. **major — Bugatti backdate step; the authoritative organization slug is `tempohq-test`.** The SQL filters on the misspelled `tempohq-tset`, so it updates no snapshot row and never creates the stale condition.

14. **major — Bugatti stale assertion; the live GitHub mock returns only `tempo-test-owner` and `tempo-test-maintainer`.** Requiring `tempo-test-contributor` to appear on the live path cannot pass because that user exists only as a local outside-collaborator seed.

15. **major — Discovery Summary / Slow-path; `manager-invites-collaborators.test.toml` never touches snapshot state and does not require suggestions.** Calling it existing manager-surface stale coverage is false, so the claimed second end-to-end stale check supplies no such evidence.

16. **major — Bugatti verification / `expected_files`; `docs/web/testing.md:66-70` requires updating the `agent-tests/README.md` inventory row when a suite is materially expanded.** The plan materially expands `selected-member-invite-lifecycle.test.toml` but omits the required README change.

17. **major — Identified Risks, Bugatti cleanup row; a linear restore step does not run after an earlier assertion aborts the detour.** The plan therefore does not address its stated risk of leaving the snapshot backdated or probe rows behind on mid-detour failure.

18. **major — `merge_strategy` and `Dependencies`; the authoritative seam-0006 HEAD is `8b31f07d2`.** The branch point is recorded as `8b31f0d72` (transposed digits), making the stated stack ancestry and current-HEAD claim unverifiable and potentially targeting the wrong base.

19. **minor — Identified Risks, cadence row; risk decision levels have an exact canonical vocabulary.** `agent choice` is not one of `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.

20. **minor — Test Plan: "boundary tests pin the threshold rule"; the listed age cases are 11h and 13h, with no exactly-12h case.** The claimed unit coverage does not verify the plan's stated boundary semantics, even aside from those semantics contradicting the locked fail-safe rule.
