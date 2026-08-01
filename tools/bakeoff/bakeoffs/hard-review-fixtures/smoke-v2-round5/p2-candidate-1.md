REQUEST_CHANGES — The plan violates locked FR-5/FR-6 decisions, omits the required second-site behavior and observability contracts, and proposes invalid verification.

1. **blocker — Design Decision 1 / Proposed Code Changes; FR-5 locks the threshold at 12 hours.** The proposed `SNAPSHOT_MAX_AGE_HOURS` value is `24`, so snapshots from 12 through 24 hours old would continue serving local results; the planned 13-hour stale tests also contradict the proposed implementation.

2. **blocker — Front-matter summary, key points, Design Decision 1, and risk table; FR-5 explicitly locks out config, env, and DB plumbing.** `TEMPO_SNAPSHOT_MAX_AGE_HOURS` and its operational override are outside the approved contract.

3. **blocker — Design Decision 3; FR-5 resolves threshold ambiguity toward the live path.** The plan instead declares an exactly-12-hour-old snapshot fresh, and its listed 11-hour/13-hour cases do not test the exact boundary it claims to pin.

4. **blocker — Design Decision 5 / `should_serve_local`; FR-5 requires `None => !local_is_empty` to remain byte-unchanged.** Replacing that arm with `None => false` changes a specifically locked legacy behavior.

5. **blocker — Design Decision 2 / unchanged call sites; FR-6 requires one caller-captured clock read shared by the served-path decision and its label.** Independent `Utc::now()` reads inside helpers allow `selector_source` and the subsequent `should_serve_local` call to disagree at the threshold, directly violating the non-divergence invariant.

6. **blocker — Integration Test Plan / “settings suite needs no stale test”; FR-5 requires stale coverage at both decision sites.** The settings route can return a cached local result for up to 20 minutes before either helper runs, so shared-helper tests neither cover nor prevent post-threshold local serving on that site.

7. **blocker — Production Deploy Safety and Dependencies; seam 0006’s report requires production schedule activation, one completed 6-hour cycle, and recorded evidence before this seam merges.** Stacked ancestry and a shared image tag do not satisfy that gate because production is manually dispatched and the Temporal schedule is applied only after the worker’s next schedule pass.

8. **major — Proposed `selector_source` match; the existing `degraded` label identifies non-completed first-sync rows and is tracked as an expected transient.** `Some(s) if s.status != FAILED => stale` reclassifies every running/degraded snapshot as stale and silently retires an operationally distinct contract.

9. **major — `expected_files` and Proposed Code Changes; the context pack lists the complete stale-label contract surfaces.** The plan omits `selector_metrics.rs`, `selector_schema.rs`, `selector_observability_contract_tests.rs`, the ops runbook, dashboard, and alert contract, so `stale` metrics would be ignored and structured events would be dropped.

10. **major — Discovery Summary and Unit Test Plan; the existing completed-status tests construct `completed_at: None`.** Under the plan’s own `completed_at = None => stale` rule, both tests stop serving local and cannot remain unchanged or green as claimed.

11. **major — Bugatti stale detour step 1; the local selector serves only `membership_source = 'user_orgs'`.** Seeding the probe with `membership_source = 'github'` makes the fresh-control assertion impossible.

12. **major — Bugatti stale detour step 3; the authoritative org slug is `tempohq-test`.** The update filters on the misspelled `tempohq-tset`, so it does not backdate the target snapshot.

13. **major — Bugatti stale detour step 4; the live mock returns only `tempo-test-owner` and `tempo-test-maintainer`.** `tempo-test-contributor` is a local outside collaborator and cannot prove live fallback by appearing after staleness.

14. **major — Discovery Summary and Slow-path plan; `manager-invites-collaborators.test.toml` never touches snapshot state or asserts suggestions.** Calling it existing manager-surface stale coverage is false, so retaining it does not discharge any stale-fallback obligation.

15. **major — `expected_files` / Bugatti expansion; `docs/web/testing.md:66-70` requires the `agent-tests/README.md` inventory row to change when a suite is materially expanded.** The substantial stale detour is planned without that required file or obligation.

16. **major — `merge_strategy` and branch-cut dependency; the authoritative seam-0006 SHA is `8b31f07d2`.** Both occurrences of `8b31f0d72` identify a different SHA, contradicting the correct SHA used elsewhere in the same plan.

17. **minor — Design Decision 5 source anchor; the recorded missing-row arm is `self_onboarding.rs:419`.** The plan cites line 491.

18. **minor — Identified Risks, cadence row; canonical decision levels are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`.** `agent choice` is not a valid decision level.
