REQUEST_CHANGES — The plan contradicts locked FR-5/FR-6 contracts, omits required site and observability coverage, and contains incorrect deploy and e2e claims.

1. **blocker** — **Design Decisions 1 / Proposed Code Changes: threshold** — The master plan locks a named 12-hour constant and explicitly prohibits config, env, or DB plumbing; this plan sets the default to 24 hours and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`. The implemented behavior would not satisfy FR-5.

2. **blocker** — **Production Deploy Safety / risk table** — The plan says stacked ancestry makes production ordering guaranteed and that no deploy-verification evidence is needed. Seam 0006’s report requires the 6-hour schedule to be verified live and active in production, including one completed 6-hour cycle, before this behavior reaches production; production deploy is manual dispatch, not merge-only.

3. **major** — **Design Decision 2 / Proposed Code Changes** — FR-6 requires one caller-captured clock read shared by the decision and label, while the plan calls `Utc::now()` independently inside helpers and leaves both call sites unchanged. The resulting decision and `selector_source` label can diverge, especially because the onboarding path calls `selector_source` and then `should_serve_local` again.

4. **major** — **Design Decision 3 / Tier 3 Callout** — The plan treats exactly 12 hours as fresh (`<= 12h`) while the locked ambiguity rule resolves toward the live path; its own callout describes the cutoff as `≥12h`. The boundary semantics and stated product behavior are internally inconsistent with the master plan.

5. **major** — **Design Decision 5 / Proposed Code Changes** — The plan changes the missing-row arm to `None => false`, but FR-5 locks `None => !local_is_empty` byte-unchanged. This unapproved change alters existing selector behavior outside the staleness seam.

6. **major** — **Proposed Code Changes: fallback-reason match** — Mapping every non-failed snapshot to `stale` retires the required `degraded` label for running first-sync rows. The context pack defines `degraded` as an existing expected-transient reason and requires the label to remain aligned with the served path.

7. **major** — **Proposed Code Changes / expected_files / Test Plan** — The new `stale` value is not added to `TRACKED_FALLBACK_REASONS`, `SelectorFallbackReason`, the observability contract snapshot, the ops documentation, the dashboard variable, or the alert annotation. Events with `stale` are currently rejected or untracked, and the exact reason snapshot would fail.

8. **major** — **Integration Test / statement that settings needs no stale test** — FR-5 requires stale coverage at both `list_team_suggestions` and `list_settings_team_suggestions`, but the plan adds only an onboarding integration test and explicitly omits the settings suite. The context pack says the settings suite has no live-fallback test of any kind today.

9. **major** — **Design Decisions 2 / settings route coverage** — The settings endpoint can return its 20-minute cached suggestions before reading snapshot state or applying the staleness decision. The plan does not address that cache path, so a snapshot can age past the threshold while local-only suggestions remain served.

10. **major** — **Bugatti stale detour, steps 1–4** — The probe is seeded with `membership_source = 'github'`, but the local selector only serves `membership_source = 'user_orgs'`; the claimed fresh-control appearance therefore cannot prove local serving. The plan also asserts that `tempo-test-contributor` appears from live GitHub, while the complete mock response contains only `tempo-test-owner` and `tempo-test-maintainer`.

11. **major** — **Discovery Summary / Slow-path verification** — The plan claims `manager-invites-collaborators.test.toml` already covers stale fallback, but that suite never touches snapshot state and has no stale assertion. Running it as regression-only cannot supply the claimed evidence.

12. **major** — **Bugatti stale detour / Proposed Plan Changes** — Expanding the selected-member suite requires updating its `agent-tests/README.md` inventory row in the same seam under `docs/web/testing.md:66-70`. The plan lists no README change and says proposed plan changes are none.

13. **major** — **front matter `merge_strategy` and Dependencies** — The plan gives the seam 0006 base as both `8b31f0d72` and `8b31f07d2`; the authoritative commit is `8b31f07d2`. The front-matter branch base is therefore an incorrect SHA.

14. **major** — **Unit Test plan / existing completed tests** — The proposed `completed_at.is_some_and(...)` logic makes a completed row with `completed_at = None` fall back live, while the existing `snapshot(status)` helper creates `completed_at: None` and the two completed tests assert local serving. The claim that existing unit tests remain green unchanged is false.

15. **minor** — **Unit Test plan** — The listed 11-hour and 13-hour cases do not test the exact cutoff, despite the plan claiming boundary tests pin the threshold rule. No test covers the locked live-path behavior at exactly 12 hours.

16. **minor** — **Identified Risks decision levels** — The cadence risk uses `agent choice`, but the canonical risk-table levels are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`. The submitted risk table does not use the required level.
