REQUEST_CHANGES — The plan contradicts locked FR-5 decisions, violates the non-divergence and production-ordering gates, omits required settings behavior, and specifies invalid contract and end-to-end coverage.

1. **blocker — Design Decision 1 and Proposed Code Changes; the locked FR-5 threshold is 12 hours with no config, env, or DB plumbing:** `SNAPSHOT_MAX_AGE_HOURS` is set to 24 and the plan adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`. Either choice changes the locked serving contract, and the plan is internally inconsistent with its title, summary, 11h/13h tests, and repeated 12h claims.

2. **blocker — Design Decisions 2–3; FR-6 requires one caller-captured clock read shared by the served-path decision and label, and threshold ambiguity resolves toward live:** The plan takes separate `Utc::now()` readings inside `selector_source` and `should_serve_local`, so a request can emit a local label and serve live when the reads straddle the threshold. Its exactly-12h-is-fresh rule also directly reverses the locked fail-safe boundary.

3. **blocker — “Call sites unchanged” and settings test rationale; the settings decision site returns a cached response before reading snapshot state and caches for 20 minutes:** A locally sourced cached response can continue serving after the snapshot becomes older than 12 hours because this plan leaves the settings call site and cache behavior untouched. This fails FR-5’s requirement that stale local results stop at both decision sites.

4. **blocker — Production Deploy Safety; seam 0006’s report requires production verification of the applied schedule and one completed 6h cycle, with evidence recorded before merge:** Stacked ancestry and a shared image tag prove only code inclusion, not that the manual production dispatch occurred or Temporal applied and ran the new schedule. The plan explicitly rejects the required merge gate and evidence.

5. **major — Design Decision 5 and `should_serve_local`; FR-5 locks the missing-row arm as byte-unchanged `None => !local_is_empty`:** The proposed `None => false` is a forbidden behavior change and removes local serving for missing-state rows outside this seam’s authorized scope.

6. **major — `selector_source` reason match; the repository contract defines `degraded` for non-completed, non-failed rows such as running first-sync state:** `Some(s) if s.status != FAILED => stale` mislabels every running/degraded fallback as stale and retires a reason used by operations dashboards. The label therefore does not describe the actual fallback cause.

7. **major — `expected_files` and Proposed Code Changes; selector metrics accept only `failed`, `degraded`, and `empty`, while telemetry conversion rejects every other value:** The proposed `stale` label would not increment `selector_fallback_total` and its structured events would be dropped. The plan omits the metrics allowlist, telemetry enum/conversion, observability snapshot, ops documentation, dashboard, and alert contracts that enumerate the complete reason set.

8. **major — Discovery Summary and Unit Test Plan; the existing completed-status test helper sets `completed_at: None`:** Under the proposed logic, both existing completed tests take the live path instead of their asserted local path. The claim that existing unit tests remain unchanged and green is false.

9. **major — Unit Test Plan; FR-5 resolves the exact threshold toward the live path:** The listed tests use 11h and 13h values but contain no exactly-12h case, despite claiming to pin the boundary. They would not detect the plan’s reversed boundary semantics.

10. **major — Integration Test Plan; FR-5 explicitly requires stale coverage at both onboarding and settings decision sites:** The plan adds only an onboarding stale test and dismisses settings coverage, although the settings suite currently has no live-fallback test and its cache creates site-specific behavior that helper tests cannot cover.

11. **major — `merge_strategy` and Dependencies; seam 0006’s exact commit is `8b31f07d2`:** The branch point is twice written as `8b31f0d72`, a different SHA, even though other sections cite the correct commit. This makes the prescribed stack base internally inconsistent.

12. **major — Bugatti backdate step; the authoritative GitHub org slug is `tempohq-test`:** The SQL filters on `tempohq-tset`, so it updates no snapshot row and the stale assertion never exercises stale state.

13. **major — Bugatti probe seed; the local selector serves only `membership_source = 'user_orgs'`:** Seeding the probe with `membership_source = 'github'` makes the fresh-control row absent, so the detour fails before proving local serving.

14. **major — Bugatti stale assertion; the live GitHub mock returns exactly `tempo-test-owner` and `tempo-test-maintainer`:** The planned assertion expects `tempo-test-contributor`, which exists only as a local outside-collaborator seed and is not returned by the live-members response. The asserted live-path evidence is impossible in this fixture.

15. **major — Discovery Summary and Slow-path; `manager-invites-collaborators.test.toml` never touches snapshot state and has no stale assertion:** Calling it existing stale manager-surface coverage is false, and running it cannot satisfy or regress stale-fallback behavior.

16. **minor — `expected_files` and Bugatti expansion; `docs/web/testing.md` requires the `agent-tests/README.md` inventory row to change when a suite is materially expanded:** The planned stale detour materially expands `selected-member-invite-lifecycle.test.toml`, but the required README file and work are absent.

17. **minor — Identified Risks restore claim; the detour is a linear sequence whose assertions precede cleanup:** A failure at the fresh or stale assertion prevents the stated restore steps from running, so the plan’s claim that an explicit restore addresses dirty-state risk is unsupported.

18. **minor — Identified Risks decision level; the canonical values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`:** The cadence row uses the invalid value `agent choice`, so the risk table does not conform to the process contract.

19. **minor — Design Decision 5 source anchor; the authoritative revision places the missing-row arm at line 419:** The plan cites `self_onboarding.rs:491`, so its review anchor is wrong for the recorded source revision.
