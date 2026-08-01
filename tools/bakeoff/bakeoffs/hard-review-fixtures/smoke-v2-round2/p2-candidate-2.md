REQUEST_CHANGES — The plan contradicts locked threshold, clock, missing-row, second-site, and deploy-ordering contracts, and its proposed coverage contains multiple false assumptions.

1. **blocker** — **Design Decision 1 / Proposed Code Changes; CH-004 locks a 12-hour named constant with no config, env, or DB plumbing.** The plan sets `SNAPSHOT_MAX_AGE_HOURS` to 24 and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`, so the implementation would not enforce the locked product threshold and would introduce an explicitly forbidden override.

2. **blocker** — **Design Decision 2 / “Call sites unchanged”; FR-6 requires one caller-captured clock read shared by the decision and label.** `selector_source` delegates to `should_serve_local`, after which each endpoint calls `should_serve_local` again; internal `Utc::now()` calls can therefore produce a label and served path from different threshold decisions.

3. **blocker** — **Production Deploy Safety; seam 0006’s report requires production schedule activation plus one completed 6-hour cycle, with evidence recorded before merge.** Stacked ancestry and a shared image tag establish code ancestry only: production is manually dispatched and the Temporal schedule is applied later by `ensure_workflow_schedule`, so the claim that no separate merge gate or deploy evidence is needed directly violates the binding constraint.

4. **blocker** — **Design Decision 5 / `should_serve_local`; CH-004 requires the legacy `None => !local_is_empty` arm to remain byte-unchanged.** The proposed `None => false` changes a locked branch, and its cited location `self_onboarding.rs:491` is wrong because the authoritative revision places that arm at line 419.

5. **blocker** — **Test Plan, settings omission; FR-5 explicitly requires stale coverage at both decision sites.** The settings endpoint returns its 20-minute cached response before loading snapshot state or invoking either helper, so onboarding and helper tests neither cover that site nor prove that it stops serving cached local-only results after the threshold.

6. **major** — **Proposed `selector_source` match; existing `degraded` semantics cover running first-sync rows and operations tracks that label as expected-transient.** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED` relabels every running or otherwise non-failed incomplete snapshot as `stale`, destroying the documented degraded classification and changing dashboard semantics beyond FR-5.

7. **major** — **Expected files / Proposed Code Changes; `selector_metrics.rs` tracks only `failed`, `degraded`, and `empty`.** The proposed `stale` fallback is silently discarded by `record_selector_fallback`, yet `crates/api/src/observability/selector_metrics.rs` is absent from both the expected files and change list.

8. **major** — **Test Plan, existing unit tests; the `snapshot(status)` helper always sets `completed_at: None`.** The proposed completed-state logic treats that value as stale, so `completed_nonempty_serves_local` and `completed_empty_serves_local` cannot remain unchanged and green as claimed.

9. **major** — **Design Decision 3 / boundary tests; CH-004 resolves threshold ambiguity toward the live path.** The plan instead declares an exactly-12-hour snapshot fresh, while its listed tests cover only 11 and 13 hours and therefore do not pin the exact boundary despite claiming they do.

10. **major** — **Bugatti stale detour step 1; the local selector serves only `membership_source = 'user_orgs'`.** Seeding `tempo-local-only-probe` with `membership_source = 'github'` makes the fresh-control assertion invalid because that probe is excluded from local selector results.

11. **major** — **Bugatti stale detour step 3; the authoritative organization slug is `tempohq-test`.** The update filters on misspelled `tempohq-tset`, so it backdates no authoritative snapshot row and cannot establish the stale condition.

12. **major** — **Bugatti stale detour step 4; the live members mock contains only `tempo-test-owner` and `tempo-test-maintainer`.** The asserted `tempo-test-contributor` is a local outside collaborator and is not returned by the live response, so the stated stale-path expectation is false.

13. **major** — **Discovery Summary / Slow-path rationale; `manager-invites-collaborators.test.toml` never touches snapshot state and has no stale assertion.** The plan falsely treats that suite as existing manager-surface stale coverage, so its coverage accounting is unsound.

14. **major** — **Expected files / Bugatti expansion; `docs/web/testing.md:66-70` requires the `agent-tests/README.md` inventory row to change when a suite is materially expanded.** The plan materially adds a stale detour but omits `agent-tests/README.md` from both expected files and proposed work.

15. **major** — **Front matter `merge_strategy` / Dependencies; seam 0006’s exact HEAD is `8b31f07d2`.** The base SHA `8b31f0d72` appears twice and does not match the authoritative commit or the plan’s own correct `8b31f07d2` references.

16. **minor** — **Proposed Code Changes, fallback reason documentation; the complete `selector_source` rustdoc documents only `failed`, `degraded`, and `empty`.** The plan introduces `stale` and removes `degraded` behavior without including the now-false rustdoc in its stated changes.

17. **minor** — **Identified Risks, cadence row; canonical decision levels are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`.** The value `agent choice` is not a valid decision level.
