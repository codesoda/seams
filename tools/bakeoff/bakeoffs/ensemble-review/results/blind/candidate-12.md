REQUEST_CHANGES — The plan violates locked FR-5/FR-6 behavior, omits required serving surfaces and observability contracts, proposes invalid tests, and contains incorrect deploy and e2e claims.

1. **blocker — Design Decisions 1 and 3 / Proposed Code Changes, versus CH-004/FR-5:** The proposed default is `24` hours rather than the locked `12`, adds an env override (`TEMPO_SNAPSHOT_MAX_AGE_HOURS`) despite config/env plumbing being explicitly out of scope, and proposes serves exactly-12h-old snapshots locally despite the locked fail-safe direction toward live serving. These choices implement a different product contract.

2. **blocker — Design Decision 2 and "Call sites unchanged," versus FR-6-of-parent:** `selector_source` and `should_serve_local` each capture `Utc::now()` independently, so the label decision and served-path decision can diverge when the reads straddle the threshold. FR-6 requires one caller-captured clock read shared by both decisions and structural non-divergence.

3. **blocker — Design Decision 5 / `None => false`, versus CH-004/FR-5:** The master plan requires the missing-row arm `None => !local_is_empty` to remain byte-unchanged. Changing it to `None => false` broadens this seam beyond stale completed snapshots and changes legacy serving behavior.

4. **blocker — Production Deploy Safety, versus seam 0006's binding deploy constraint:** Stacked code ancestry does not prove that the 6h Temporal schedule is active in production, because production deploy is manual and schedule activation occurs on a later worker pass. Seam 0006 requires production schedule verification plus one completed 6h cycle, with evidence recorded before merge; the plan explicitly and incorrectly waives that gate.

5. **major — Design Decision 3 / boundary semantics:** The plan treats exactly 12 hours as fresh (`<= 12h`) while the locked ambiguity rule resolves toward the live path. The plan's own callout describes the cutoff as `≥12h`, creating internal inconsistency with the master plan.

6. **major — Proposed fallback-reason match, versus the current fallback-reason contract:** Mapping every non-failed snapshot to `stale` retires the required `degraded` label for running/first-sync snapshots, even though `degraded` is a distinct expected-transient operational category defined in the context pack. Retiring that arm corrupts dashboards and runbook routing rather than merely adding the stale-completed case.

7. **major — Proposed Code Changes / expected_files and Test Plan, versus selector observability artifacts:** The new `stale` value is not added to `TRACKED_FALLBACK_REASONS`, `SelectorFallbackReason`, the observability contract snapshot, the ops documentation, the dashboard variable, or the alert annotation. Events with `stale` are currently rejected or untracked, and the exact reason snapshot would fail.

8. **major — Integration Test Plan and settings route, versus FR-5 coverage requirements:** FR-5 requires stale coverage at both `list_team_suggestions` and `list_settings_team_suggestions`. The plan adds only an onboarding integration test and explicitly omits the settings suite. Additionally, the settings endpoint can return its 20-minute cached suggestions before reading snapshot state, so the plan neither handles this cache path nor adds a settings integration test to validate stale enforcement at that decision site.

9. **major — Unit Test Plan, versus the proposed constant and existing test fixtures:** With the proposed 24h default, both the 11h and 13h cases are fresh, so the stated 13h stale tests cannot pass; no exactly-12h test pins the claimed boundary. The existing completed-status tests use `completed_at: None`, which would fall back live under the proposed logic rather than remain green unchanged.

10. **major — Bugatti stale detour steps 1–4, versus the selector seed contract and mock inventory:** The probe is seeded with `membership_source = 'github'`, while the local selector serves only `membership_source = 'user_orgs'`, so the fresh control cannot find it. The plan also asserts that `tempo-test-contributor` appears from live GitHub, but the mock returns only `tempo-test-owner` and `tempo-test-maintainer`; the contributor is only a local outside-collaborator seed. The asserted live-path outcome is impossible.

11. **major — Discovery Summary / Slow-path Bugatti coverage, versus the recorded suites:** `manager-invites-collaborators.test.toml` never touches snapshot state and contains no stale assertion, contrary to the plan's claimed existing stale coverage. Materially expanding `selected-member-invite-lifecycle.test.toml` also requires an `agent-tests/README.md` inventory update at `docs/web/testing.md:66-70`, which is absent from the boundary, expected files, and proposed plan changes.

12. **major — `merge_strategy` and Dependencies, versus deploy/stack state:** The branch point is given as both `8b31f0d72` and `8b31f07d2`, but the authoritative seam 0006 HEAD is `8b31f07d2`. The submitted branch-cut instruction therefore targets an incorrect SHA.

13. **minor — Unit Test plan boundary coverage:** No test covers the exact cutoff at 12 hours or the locked live-path behavior at exactly 12 hours, despite the plan claiming boundary tests pin the threshold rule.

14. **minor — Source anchors / Design Decision 5 and Bugatti section:** The missing-row arm is at `self_onboarding.rs:419`, not `:491`, and the cited testing rule is at `docs/web/testing.md:66-70`, not `:66-71`. Both submitted anchors are factually wrong.

15. **minor — Identified Risks decision levels:** The cadence-ordering row uses `agent choice`, which is not one of the canonical exact values (`Agent may decide`, `Agent must check instructions`, `Agent must confirm with user`). This makes the risk metadata nonconforming.

16. **minor — Identified Risks stale-detour cleanup row:** A later restore step does not address the stated scenario where the detour fails before reaching that step. The "Addressed" status is unsupported by any guaranteed teardown mechanism in the plan.

17. **minor — Discovery Summary, seam 0006 evidence:** The claim that PR #2049 has green CI is not present in the authoritative process state, which records its commit, branch, PR, cadence, and deploy constraint but no CI result. The plan presents unverified process evidence as established fact.
