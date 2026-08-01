REQUEST_CHANGES — The plan violates locked FR-5/FR-6 behavior, omits required serving surfaces and observability contracts, and proposes tests that cannot establish the claimed fallback.

1. **blocker — Design Decisions 1 and 3 / Proposed Code Changes, versus CH-004/FR-5:** The proposed default is `24` hours rather than the locked `12`, adds an env override despite config/env plumbing being explicitly out of scope, and serves exactly-12h-old snapshots locally despite the locked fail-safe direction toward live serving. These choices implement a different product contract.

2. **blocker — Design Decision 2 and “Call sites unchanged,” versus FR-6-of-parent:** `selector_source` and `should_serve_local` each capture `Utc::now()` independently, so the label decision and served-path decision can diverge when the reads straddle the threshold. FR-6 requires one caller-captured clock read shared by both decisions and structural non-divergence.

3. **blocker — Design Decision 5 / `None => false`, versus CH-004/FR-5:** The master plan requires the missing-row arm `None => !local_is_empty` to remain byte-unchanged. Changing it broadens this seam beyond stale completed snapshots and changes legacy serving behavior.

4. **blocker — Production Deploy Safety, versus seam 0006’s binding deploy constraint:** Stacked code ancestry does not prove that the 6h Temporal schedule is active in production, because production deploy is manual and schedule activation occurs on a later worker pass. Seam 0006 requires production schedule verification plus one completed 6h cycle, with evidence recorded before merge; the plan explicitly and incorrectly waives that gate.

5. **major — Proposed `selector_source` match, versus the current fallback-reason contract:** `Some(s) if s.status != FAILED => stale` relabels running/first-sync snapshots from `degraded` to `stale`, even though `degraded` is a distinct expected-transient operational category. Retiring that arm corrupts dashboards and runbook routing rather than merely adding the stale-completed case.

6. **major — `expected_files` and Proposed Code Changes, versus selector observability artifacts:** The plan emits `stale` without accounting for `selector_metrics.rs`, which silently ignores it, or `selector_schema.rs`, whose conversion causes the exporter to drop it. It also omits the exact observability contract test, ops documentation, dashboard reason options, and alert routed-reason set, leaving the new label unsupported end to end.

7. **major — “Call sites unchanged” and Integration Test Plan, versus the settings decision site:** The settings endpoint returns a cached response for up to 20 minutes before reading snapshot state, so helper-only changes can continue serving cached local suggestions after the snapshot crosses 12 hours. FR-5 requires read-time enforcement and stale coverage at both decision sites, but the plan neither handles this cache path nor adds a settings integration test.

8. **major — Unit Test Plan, versus the proposed constant and existing test fixtures:** With the proposed 24h default, both the 11h and 13h cases are fresh, so the stated 13h stale tests cannot pass; no exactly-12h test pins the claimed boundary. The existing completed-status tests use `completed_at: None`, so they will flip to fallback under Design Decision 4 rather than remain green unchanged.

9. **major — Bugatti stale detour steps 1 and 3, versus the selector seed contract:** The probe is seeded with `membership_source = 'github'`, while the local selector serves only `membership_source = 'user_orgs'`, so the fresh control cannot find it. The backdate query also uses the nonexistent slug `tempohq-tset`, so it updates no `tempohq-test` snapshot and never creates the stale condition.

10. **major — Bugatti stale detour step 4, versus the live-GitHub mock inventory:** The stale assertion requires `tempo-test-contributor` to appear from live GitHub, but the mock returns exactly `tempo-test-owner` and `tempo-test-maintainer`; the contributor is only a local outside-collaborator seed. The asserted live-path outcome is impossible.

11. **major — Discovery Summary / Slow-path Bugatti coverage, versus the recorded suites:** `manager-invites-collaborators.test.toml` never touches snapshot state and contains no stale assertion, contrary to the plan’s claimed existing stale coverage. Materially expanding `selected-member-invite-lifecycle.test.toml` also requires an `agent-tests/README.md` inventory update, which is absent from the boundary, expected files, and test plan.

12. **major — `merge_strategy` and Dependencies, versus deploy/stack state:** The branch point is twice written as `8b31f0d72`, but seam 0006 HEAD is `8b31f07d2`; the plan elsewhere uses the correct SHA. The submitted branch-cut instruction therefore targets the wrong commit.

13. **minor — Identified Risks, stale-detour cleanup row:** A later restore step does not address the stated scenario where the detour fails before reaching that step. The “Addressed” status is unsupported by any guaranteed teardown mechanism in the plan.

14. **minor — Identified Risks decision level:** The cadence-ordering row uses `agent choice`, which is not one of the canonical exact values (`Agent may decide`, `Agent must check instructions`, `Agent must confirm with user`). This makes the risk metadata nonconforming.

15. **minor — Source anchors in Design Decision 5 and Bugatti section:** The missing-row arm is at `self_onboarding.rs:419`, not `:491`, and the cited testing rule is at `docs/web/testing.md:66-70`, not `:66-71`. Both submitted anchors are factually wrong.

16. **minor — Discovery Summary, seam 0006 evidence:** The claim that PR #2049 has green CI is not present in the authoritative process state, which records its commit, branch, PR, cadence, and deploy constraint but no CI result. The plan presents unverified process evidence as established fact.
