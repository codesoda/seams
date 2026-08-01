REQUEST_CHANGES — The plan violates locked threshold, clock, deploy-ordering, and two-site coverage contracts and proposes tests that cannot exercise the claimed behavior.

1. **blocker — Design Decisions 1 / Proposed Code Changes; the master plan locks a 12-hour named constant and explicitly forbids config or env plumbing.** The plan sets `SNAPSHOT_MAX_AGE_HOURS` to 24 and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`, so both the default behavior and configuration surface violate the locked contract.

2. **blocker — Design Decisions 2–3 / Clock Sharing and Threshold Interpretation**: Each helper independently calls `chrono::Utc::now()`, while FR-6 requires one caller-captured clock read shared by the decision and label. The plan also treats exactly 12 hours as fresh, but the locked ambiguity rule resolves toward the live path. Calling `Utc::now()` inside `selector_source` and again inside `should_serve_local` permits the label decision and actual serving decision to straddle the threshold.

3. **blocker — Production Deploy Safety; seam 0006's report requires production schedule activation and one completed 6-hour cycle, with evidence recorded before merge.** Stacked ancestry only puts the cadence code in the image; the context states that production is manually dispatched and the Temporal schedule remains `@daily` until a post-deploy schedule pass, so the claim that no merge gate or deploy evidence is needed is false.

4. **blocker — Test Plan, Integration; FR-5 requires stale coverage at both decision sites.** The plan adds only onboarding coverage and explicitly excludes settings coverage. The settings route checks a 20-minute suggestions cache before reading snapshot state, so stale local results can continue serving without evaluating the new helper.

5. **major — Design Decision 5 / proposed `None => false`; the locked FR-5 decision requires the missing-row arm to stay byte-unchanged.** The context pack places that branch at line 419, but the plan cites line 491, so its code anchor is false for the reviewed revision. Changing `None => !local_is_empty` to `None => false` changes behavior expressly excluded from the seam.

6. **major — Proposed `selector_source` match; the repository contract reserves `degraded` for non-completed first-sync rows.** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED` labels every running or otherwise non-failed incomplete snapshot as `stale`, deleting an operationally distinct state and contradicting the plan's claim that only completed stale snapshots gain the new reason. This makes `fallback_reason` diverge from the actual reason and retires an existing contract required by dashboards and runbooks.

7. **major — Expected Files / Proposed Code Changes and downstream contracts; the complete metrics, telemetry, snapshot-test, ops-doc, dashboard, and alert reason sets contain only `failed`, `degraded`, and `empty`.** With no changes to `selector_metrics.rs`, `selector_schema.rs`, `selector_observability_contract_tests.rs`, the runbook, dashboard, or alert, `stale` metrics are ignored and structured events are dropped while published contracts remain wrong. Adding `stale` without updating the complete downstream reason contracts is incomplete.

8. **major — "Call sites unchanged" / settings design; `list_settings_team_suggestions` returns its 20-minute cache before reading snapshot state or invoking either helper.** A local result cached before the threshold can continue serving after the snapshot becomes stale, so FR-5 is not enforced at read time at the settings decision site.

9. **major — Unit Test Plan; the existing completed-status tests construct rows with `completed_at: None`.** Under the proposed helper those tests select stale fallback rather than local, so the claim that existing tests remain unchanged and green is contradicted by the recorded fixtures.

10. **major — Design Decision 3 / Unit Test Plan; the locked threshold ambiguity resolves toward live serving.** The plan instead declares an exactly 12-hour-old snapshot fresh and provides only 11-hour and 13-hour cases, so it neither implements nor tests the required exact-threshold behavior.

11. **major — Bugatti seed probe; the local selector serves only `membership_source = 'user_orgs'`.** Seeding the probe with `membership_source = 'github'` makes the required fresh-control row absent before staleness is introduced, so the fresh-control assertion cannot prove local serving.

12. **major — Bugatti backdate step; the authoritative organization slug is `tempohq-test`.** The query uses `tempohq-tset`, so it updates no target snapshot row.

13. **major — Bugatti stale assertion; the live GitHub mock returns exactly `tempo-test-owner` and `tempo-test-maintainer`.** `tempo-test-contributor` is only a local outside-collaborator seed, so the stale assertion's expected live result is false and requiring it to appear cannot prove the live path and cannot pass on that path.

14. **major — Discovery Summary / Verification, Slow-path; `manager-invites-collaborators.test.toml` never touches snapshot state and has no stale assertion.** The plan claims it already covers stale fallback and calling it existing stale coverage and relying on it as a stale regression check are false evidence claims. The proposed verification command does not provide the claimed regression coverage.

15. **major — Expected Files / Bugatti expansion; `docs/web/testing.md:66-70` requires the `agent-tests/README.md` inventory row to change when a suite is materially expanded.** The plan materially adds a database-backed detour but omits that required file and obligation.

16. **major — Front matter `merge_strategy` and Dependencies branch-cut instruction; seam 0006's exact HEAD is `8b31f07d2`.** Both branch points use the different SHA `8b31f0d72`, making the submitted stack base inconsistent with the authoritative process state and with the plan's own dependency entry.

17. **minor — Identified Risks / Bugatti restore; an ordinary restore step does not run after an earlier assertion aborts the detour.** The claimed mitigation does not address the stated mid-detour failure mode that leaves the snapshot backdated or probe rows present.

18. **minor — Identified Risks decision levels; the canonical values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`.** The cadence row uses the noncanonical value `agent choice`.
