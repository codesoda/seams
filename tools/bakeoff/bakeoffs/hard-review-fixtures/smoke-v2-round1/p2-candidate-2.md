REQUEST_CHANGES — The plan violates locked threshold, configuration, decision-consistency, missing-row, coverage, and deployment contracts and relies on contradicted repository claims.

1. **blocker — Design Decision 1 and Proposed Code Changes; the master plan locks the threshold at 12 hours.** The proposed constant is `24`, so the implementation would continue serving snapshots for twelve hours beyond the locked cutoff; this also contradicts the plan's title, summary, and Tier 3 callout.

2. **blocker — Design Decision 3 and Unit Test Plan; the master plan resolves threshold ambiguity toward the live path.** The plan makes an exactly-12-hour-old snapshot fresh, while the locked fail-safe requires live fallback at that boundary; the listed 11h/13h tests do not test the exact boundary despite claiming to pin it.

3. **blocker — Design Decision 1, Seam Boundary, and rollback; the master plan explicitly forbids config, env, or DB plumbing.** `TEMPO_SNAPSHOT_MAX_AGE_HOURS` is a locked-out-of-scope operational override, and permitting it would make the product cutoff differ from the named 12-hour constant.

4. **blocker — Design Decision 2 and “Call sites unchanged”; FR-6 requires one caller-captured clock read shared by the served-path decision and label.** Independent `Utc::now()` calls inside `selector_source` and `should_serve_local` can straddle the cutoff and emit a label inconsistent with the path actually served, so the claimed practical proximity does not satisfy structural non-divergence.

5. **blocker — Design Decision 5 and Proposed Code Changes; the locked missing-row arm is `None => !local_is_empty` and must stay byte-unchanged.** Changing it to `None => false` alters behavior explicitly excluded from this seam.

6. **blocker — Production Deploy Safety and Identified Risks; seam 0006's report requires production activation evidence before this seam merges.** Stacked ancestry and a shared image tag do not prove the manually dispatched production deploy applied the Temporal schedule or completed one 6-hour cycle; the claim that no separate merge gate or deploy evidence is needed contradicts the binding ordering constraint.

7. **major — `selector_source` Proposed Code Changes; repository ground truth preserves `degraded` for running first-sync rows.** Matching every non-failed fallback as `stale` mislabels running snapshots, removes the expected-transient dashboard signal, and changes behavior beyond stale completed snapshots.

8. **major — Proposed Code Changes observability claim; `selector_metrics.rs` has an exact three-value allowlist.** `record_selector_fallback` will discard `"stale"`, so the claim that it accepts new reason strings automatically is false and stale fallbacks would not increment the metric.

9. **major — Integration Test Plan; FR-5 requires stale coverage at both selector decision sites.** Omitting `settings_local_selector_integration_tests.rs` leaves `list_settings_team_suggestions` without the required stale route-level coverage, and that suite currently has no live-fallback test at all.

10. **major — Discovery Summary and Unit Test Plan; existing completed-status unit fixtures set `completed_at: None`.** Under the proposed completed-plus-NULL fallback, `completed_nonempty_serves_local` and `completed_empty_serves_local` cannot remain unchanged and green as claimed.

11. **major — Discovery Summary, Slow-path, and Bugatti stale detour; the context pack contradicts both e2e premises.** `manager-invites-collaborators.test.toml` never touches snapshot state and supplies no stale coverage, while the new probe uses `membership_source = 'github'` even though the local selector serves only `'user_orgs'`, so the fresh-control appearance assertion cannot pass.

12. **major — Bugatti stale detour; `docs/web/testing.md:66-70` requires an inventory update when a suite is materially expanded.** The plan adds a multi-step stale detour but omits the required `agent-tests/README.md` update.

13. **major — Front matter `expected_files`; the context pack establishes additional required touched surfaces.** The list omits `crates/api/src/observability/selector_metrics.rs`, `crates/api/tests/settings_local_selector_integration_tests.rs`, and `agent-tests/README.md`, matching substantive obligations the body incorrectly denies.

14. **major — Front matter `merge_strategy` and Dependencies branch-to-cut; the exact seam 0006 HEAD is `8b31f07d2`.** Both locations name `8b31f0d72`, so the plan gives the wrong base SHA despite naming the correct SHA elsewhere.

15. **minor — Design Decision 5 anchor; the authoritative revision places the missing-row arm at line 419.** The plan cites `self_onboarding.rs:491`, so its review anchor is incorrect.

16. **minor — Identified Risks decision level for cadence ordering; canonical levels are exact enumerated strings.** `agent choice` is not one of `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.
