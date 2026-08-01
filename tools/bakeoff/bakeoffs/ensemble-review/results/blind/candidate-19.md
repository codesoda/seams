REQUEST_CHANGES — The plan violates locked FR-5/FR-6 behavior, omits required serving and observability surfaces, and specifies tests and deployment gates that cannot establish the contract.

1. **blocker — Design Decisions 1 / Proposed Code Changes; the locked FR-5 threshold is 12 hours and explicitly permits no config, env, or DB plumbing.** The proposed default is 24 hours and `TEMPO_SNAPSHOT_MAX_AGE_HOURS` is forbidden; with that default, every planned 13-hour stale test remains on the fresh path.

2. **blocker — Design Decision 3 / Unit Test Plan; FR-5 resolves threshold ambiguity toward the live path.** The plan instead serves local at exactly 12 hours and does not include an exact-12-hour test despite claiming to pin the boundary rule.

3. **blocker — Design Decision 2 and “Call sites unchanged”; FR-6 requires one caller-captured clock read shared by the label and served-path decision.** Separate `Utc::now()` calls in `selector_source` and `should_serve_local` can straddle the threshold, so the emitted source can disagree with the path actually served.

4. **blocker — Design Decision 5 / Proposed `None => false`; FR-5 locks the missing-row arm as byte-unchanged.** Replacing `None => !local_is_empty` changes behavior that the master plan explicitly excludes from this seam.

5. **blocker — Integration Test Plan and unchanged settings call site; FR-5 covers both decision sites and requires stale coverage at each.** The settings handler returns its 20-minute cache before loading snapshot state, so leaving it unchanged can serve local results after the threshold, and the plan expressly omits the required settings stale test.

6. **blocker — Production Deploy Safety; seam 0006’s report requires production schedule activation, one completed 6-hour cycle, and recorded evidence before this seam merges.** Stacked ancestry only proves the cadence code is present in a SHA: production is manually dispatched and the Temporal schedule changes on a later worker pass, so the claim that no separate merge gate or deployment evidence is needed contradicts the binding constraint.

7. **major — `expected_files` and Proposed Code Changes; the repository’s accepted fallback-reason set is complete at `failed`, `degraded`, and `empty`.** As scoped, `stale` is ignored by `selector_metrics`, rejected and dropped by the telemetry schema, absent from the exact observability snapshot, and absent from the ops documentation, dashboard, and alert; none of those files is planned.

8. **major — Proposed `selector_source` match; `degraded` identifies running first-sync rows and is tracked as an expected transient.** Matching every non-failed state as `stale` retires a still-required semantic and mislabels running snapshots, contradicting the documented runbook and dashboard contract.

9. **major — Discovery Summary / Unit Test Plan; the completed-status unit tests use a helper whose `completed_at` is `None`.** Under the proposed completed arm those existing tests fall back as stale, so the claims that they are unaffected and remain green unchanged are false.

10. **major — Bugatti seed probe step; the local selector serves only `membership_source = 'user_orgs'`.** Seeding the probe with `membership_source = 'github'` makes the fresh-control row absent before staleness is tested.

11. **major — Bugatti backdate step; the authoritative org slug is `tempohq-test`.** The query uses `tempohq-tset`, so it updates no matching snapshot state and cannot create the stale condition.

12. **major — Bugatti stale assertion; the live GitHub mock returns only `tempo-test-owner` and `tempo-test-maintainer`.** `tempo-test-contributor` is a local outside-collaborator seed, so requiring it after live fallback is incompatible with the mock inventory.

13. **major — Discovery Summary / Slow-path justification; `manager-invites-collaborators.test.toml` never touches snapshot state or requires suggestions.** It supplies no existing stale coverage, contrary to the plan’s basis for retaining it as a stale-serving regression.

14. **major — `expected_files` / Bugatti detour; `docs/web/testing.md:66-70` requires the `agent-tests/README.md` inventory row to change when a suite is materially expanded.** The proposed detour is a material expansion, but the README is absent from both the file list and the changes.

15. **major — Front matter `merge_strategy` and Dependencies; the authoritative seam-0006 HEAD is `8b31f07d2`.** The branch-cut SHA is twice written as `8b31f0d72`, contradicting both the context pack and the correct SHA used elsewhere in the plan.

16. **minor — Design Decision 5 source anchor; the recorded missing-row arm is at `self_onboarding.rs:419`.** The plan anchors it at line 491.

17. **minor — Identified Risks, cadence row; risk decision levels are a closed canonical set.** `agent choice` is not one of `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.

18. **minor — Discovery Summary, seam-0006 process evidence; the complete context records the commit, branch, PR, and deploy-ordering constraint but no green-CI evidence.** The assertion that PR #2049 is “CI green” is unsupported.

19. **minor — Title and description; the authoritative issue and master-plan identifier is GH-3107.** The `#927` parent/slice attribution has no support in the complete context pack.
