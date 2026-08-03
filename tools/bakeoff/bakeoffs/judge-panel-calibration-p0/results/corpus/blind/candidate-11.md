REQUEST_CHANGES — The plan violates locked FR-5/FR-6 behavior, omits required settings and observability work, and specifies invalid deployment and test evidence.

1. **blocker — Design Decision 1 / Proposed Code Changes; FR-5 locks a 12-hour named constant with no config or environment plumbing:** The plan sets `SNAPSHOT_MAX_AGE_HOURS` to 24 and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`, both contrary to the locked contract. At the proposed default, its 13-hour stale tests and advertised 12-hour fallback would still serve local data.

2. **blocker — Design Decision 3 / unit boundary tests; FR-5 resolves threshold ambiguity toward the live path:** The proposed `<= 12h` comparison makes an exactly-12-hour snapshot fresh, directly reversing the locked fail-safe rule. The test plan has only 11-hour and 13-hour cases, so it does not pin the required exact-threshold behavior.

3. **blocker — Design Decision 2 / unchanged call sites; FR-6 requires one caller-captured clock read shared by the served-path decision and label:** `selector_source` and the later `should_serve_local` call would evaluate separate `Utc::now()` reads, allowing the emitted source to diverge from the path actually served at the threshold. Calling them back-to-back does not satisfy a structural non-divergence invariant.

4. **blocker — Design Decision 5 / `should_serve_local`; FR-5 locks the missing-row arm byte-unchanged as `None => !local_is_empty`:** The plan changes that arm to `None => false`, altering behavior expressly excluded by the master plan. Its cited location `self_onboarding.rs:491` is also wrong; the authoritative line is 419.

5. **blocker — “Call sites unchanged” and settings test omission; FR-5 covers both decision sites and requires stale coverage at each:** The settings route returns a cached local response for up to 20 minutes before reading snapshot state, so unchanged call sites can continue serving local data after the snapshot crosses 12 hours. Omitting `settings_local_selector_integration_tests.rs` also violates the explicit per-site stale-coverage requirement.

6. **blocker — Production Deploy Safety; seam 0006 imposes a binding pre-merge production-evidence gate:** Stacked ancestry proves only that the cadence code is present, not that the manually dispatched production deploy applied the Temporal schedule and completed one 6-hour cycle. The plan expressly rejects the evidence that must be recorded before merge, while merge to `main` deploys only staging automatically.

7. **major — Proposed `selector_source` reason match; existing reason semantics reserve `degraded` for non-completed snapshots:** `Some(s) if s.status != FAILED => stale` relabels running first-sync rows as stale and retires the expected-transient `degraded` signal. This contradicts the current operational reason contract rather than adding a distinct stale case.

8. **major — Expected files / observability changes; the context pack lists the complete consumers of fallback reasons:** The plan omits `selector_metrics.rs`, `selector_schema.rs`, the observability contract snapshot, the selector rustdoc, the ops runbook, dashboard, and alert updates. Consequently `stale` counters are ignored, structured events are dropped, and the documented/routed reason sets remain incomplete.

9. **major — Unit test claim; the existing completed-status helper always sets `completed_at: None`:** The proposed null-timestamp rule sends those completed fixtures to live fallback, so `completed_nonempty_serves_local` and `completed_empty_serves_local` cannot remain unchanged and green as claimed.

10. **major — Bugatti stale detour step 1; the local selector serves only `membership_source = 'user_orgs'`:** Seeding the probe with `membership_source = 'github'` makes the fresh-control row invisible, so the detour cannot establish local serving.

11. **major — Bugatti stale detour step 3; the authoritative org slug is `tempohq-test`:** The update filters on the misspelled `tempohq-tset`, so it backdates no snapshot and cannot exercise stale fallback.

12. **major — Bugatti stale detour step 4; the live-members mock returns only owner and maintainer:** `tempo-test-contributor` is a local outside collaborator and is absent from the live response, so the required assertion that it appears after fallback is impossible.

13. **major — Discovery Summary / Slow-path claim about `manager-invites-collaborators.test.toml`:** That suite never touches snapshot state and has no stale-fallback assertion. Treating it as existing manager-surface stale coverage is contradicted by the complete suite inventory.

14. **major — Expected files / Bugatti expansion obligation:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires the corresponding `agent-tests/README.md` inventory row to change in the same seam. The plan omits that mandatory file and obligation.

15. **major — Front-matter `merge_strategy` and Dependencies branch point; seam 0006 HEAD is `8b31f07d2`:** Both branch-point fields use the transposed SHA `8b31f0d72`, contradicting the context pack and the plan’s own correctly stated dependency SHA.

16. **minor — Identified Risks decision-level column; canonical values are exact:** The cadence row uses noncanonical `agent choice` instead of one of `Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`.
