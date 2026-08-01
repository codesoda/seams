REQUEST_CHANGES — The plan violates locked FR-5/FR-6 decisions, omits required second-site behavior and coverage, and specifies invalid deployment and end-to-end evidence.

1. **blocker** — **Anchor:** Design Decision 1 and Proposed Code Changes set `SNAPSHOT_MAX_AGE_HOURS` to `24` and add `TEMPO_SNAPSHOT_MAX_AGE_HOURS`; the master plan locks the threshold to 12 hours and explicitly forbids config, env, or DB plumbing. **Why it matters:** The proposed default serves snapshots for twice the allowed age, and the override makes a locked product invariant operationally mutable.

2. **blocker** — **Anchor:** Design Decision 2 and “Call sites unchanged”; FR-6 requires one caller-captured clock read shared by the serving decision and label. **Why it matters:** Internal clock reads across `selector_source` and the subsequent `should_serve_local` call can straddle the threshold, so the emitted label can disagree with the path actually served.

3. **blocker** — **Anchor:** Production Deploy Safety says stacked ancestry removes any separate merge gate; seam 0006’s report requires production schedule activation and one completed 6h cycle, with evidence recorded before seam 0007 merges. **Why it matters:** Production is manually dispatched and Temporal applies the schedule only after deploy, so code ancestry and a shared image tag do not prove the cadence is live before this behavior reaches production.

4. **blocker** — **Anchor:** Design Decision 5 and the proposed `None => false` arm; FR-5 locks the missing-row `None => !local_is_empty` branch byte-unchanged. **Why it matters:** This changes behavior outside the approved stale-completed-snapshot slice and directly violates a locked decision.

5. **blocker** — **Anchor:** Design Decision 3 declares exactly 12 hours fresh; the master plan resolves threshold ambiguity toward the live path. **Why it matters:** The plan serves possibly stale local data at the locked boundary and also contradicts its front-matter summary that says “12+ hours old” falls back.

6. **blocker** — **Anchor:** “Call sites unchanged” and the settings integration rationale; the settings route returns its 20-minute cache before loading snapshot state or invoking either helper. **Why it matters:** Cached local suggestions can continue serving after the snapshot reaches the staleness threshold, so FR-5 is not implemented at the settings decision site.

7. **blocker** — **Anchor:** Test Plan says the settings suite needs no stale test; FR-5 explicitly requires stale coverage at both the onboarding and settings decision sites. **Why it matters:** Shared helper tests and one onboarding integration test do not satisfy the locked second-site acceptance criterion or exercise the settings cache path.

8. **major** — **Anchor:** Proposed `selector_source` match maps every non-failed snapshot to `stale`; the repository contract maps running/non-completed rows to `degraded`, and operations track that value as expected-transient. **Why it matters:** Running first-sync snapshots would be mislabeled stale and the existing degraded operational signal would be silently retired outside the seam boundary.

9. **major** — **Anchor:** Proposed Code Changes and `expected_files` omit `crates/api/src/observability/selector_metrics.rs`; its complete allowlist is `failed`, `degraded`, and `empty`. **Why it matters:** `record_selector_fallback("stale")` will discard every new stale fallback, so the new reason will not increment `selector_fallback_total` despite both decision sites calling the recorder.

10. **major** — **Anchor:** Discovery Summary and Unit Test Plan claim existing completed-status unit tests remain green unchanged; their shared helper sets `completed_at: None`. **Why it matters:** The proposed completed arm treats those fixtures as stale, reversing both existing assertions from local to live.

11. **major** — **Anchor:** Unit Test Plan calls 11h/13h cases boundary tests but contains no exactly-12h case. **Why it matters:** The disputed threshold behavior is neither exercised nor pinned, while the stated expected behavior at that boundary is itself contrary to the locked fail-safe rule.

12. **major** — **Anchor:** Bugatti seed probe uses `membership_source = 'github'`; the local selector serves only `membership_source = 'user_orgs'`. **Why it matters:** The fresh-control assertion cannot prove local serving because the probe is ineligible for the local result set.

13. **major** — **Anchor:** Bugatti backdate SQL filters `external_slug = 'tempohq-tset'`; the recorded organization and mock path use `tempohq-test`. **Why it matters:** The update matches no intended snapshot row, so the stale assertion does not exercise stale state.

14. **major** — **Anchor:** Bugatti stale assertion expects live GitHub to return `tempo-test-contributor`; the complete live-members mock contains only `tempo-test-owner` and `tempo-test-maintainer`. **Why it matters:** The asserted live-path evidence is false and the proposed test will fail even when fallback works.

15. **major** — **Anchor:** Discovery Summary and Slow-path claim `manager-invites-collaborators.test.toml` already covers stale fallback; the suite never touches snapshot state and has no stale assertion. **Why it matters:** The plan counts a regression command as evidence for behavior it does not exercise.

16. **major** — **Anchor:** `expected_files` and the Bugatti expansion omit `agent-tests/README.md`; `docs/web/testing.md:66-70` requires its inventory row to change whenever a suite is materially expanded. **Why it matters:** The proposed seam fails a documented test-maintenance obligation.

17. **major** — **Anchor:** Front-matter `merge_strategy` and the final branch-cut instruction use `8b31f0d72`, while the authoritative seam 0006 HEAD and the plan’s own Discovery Summary use `8b31f07d2`. **Why it matters:** The branch base is internally inconsistent and does not identify the recorded dependency commit.

18. **major** — **Anchor:** Identified Risks marks mid-detour cleanup as addressed by a final restore step. **Why it matters:** A failed assertion before that step prevents restoration, leaving the backdated snapshot or probe rows exactly as the stated risk describes.

19. **minor** — **Anchor:** Identified Risks labels the cadence-ordering decision level `agent choice`; the canonical values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`. **Why it matters:** The risk table does not use the required process taxonomy.
