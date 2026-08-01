REQUEST_CHANGES — The plan violates locked FR-5/FR-6 contracts, omits required second-site and observability work, and specifies invalid deploy and end-to-end evidence.

1. **blocker — Design Decision 1, `summary`, and Proposed Code Changes; the master plan locks a 12-hour named constant and explicitly forbids config or env plumbing.** The proposed default is 24 hours and `TEMPO_SNAPSHOT_MAX_AGE_HOURS` makes the threshold configurable, so 13-hour snapshots would remain local under the proposed default despite the Test Plan expecting stale fallback.

2. **blocker — Design Decision 2 and “Call sites unchanged”; FR-6 requires one caller-captured clock read shared by the served-path decision and its label.** Independent `Utc::now()` calls inside `selector_source`/`should_serve_local`, followed by the handlers' separate `should_serve_local` call, can straddle the threshold and emit a label that disagrees with the path actually served.

3. **blocker — Design Decisions 3 and Test Plan; the locked threshold ambiguity resolves toward the live path.** The plan declares an exactly-12-hour snapshot fresh, contradicts its own `summary` claim that “12+ hours” falls back, and provides no exactly-12-hour test despite claiming the boundary is pinned.

4. **blocker — Design Decision 5 and Proposed Code Changes; FR-5 requires the missing-row arm `None => !local_is_empty` to remain byte-unchanged.** The plan changes it to `None => false` and also cites line 491 although the authoritative revision places that arm at line 419.

5. **blocker — Production Deploy Safety and Identified Risks; seam 0006's report requires production schedule activation plus one completed 6-hour cycle, with evidence recorded before merge.** Stacked ancestry and a shared image tag do not satisfy that gate because production deploy is manual and the Temporal schedule changes only after the worker's post-deploy schedule pass; the claim that no deploy evidence is needed directly violates the binding dependency.

6. **blocker — Integration Test Plan and “Call sites unchanged”; FR-5 requires stale coverage at both decision sites.** The plan explicitly omits a settings stale test, and the settings route can return a cached local response for up to 20 minutes before loading snapshot state, so shared-helper unit tests and an onboarding integration test do not establish settings-site compliance.

7. **major — `selector_source` Proposed Code Changes; the current reason contract distinguishes failed, degraded, and empty states.** Matching every non-failed fallback as `stale` mislabels running first-sync rows and removes the expected-transient `degraded` signal used by operations.

8. **major — `expected_files`, Proposed Code Changes, and Verification; the complete observability contracts recognize only `failed`, `degraded`, and `empty`.** The plan adds `stale` without changing `crates/api/src/observability/selector_metrics.rs`, `crates/telemetry/src/selector_schema.rs`, `crates/api/tests/selector_observability_contract_tests.rs`, the ops runbook, dashboard, or alert, so stale metrics are ignored and stale structured events are dropped.

9. **major — Discovery Summary and Unit Test Plan; the existing completed-status unit fixtures set `completed_at: None` and assert local serving.** Those tests cannot remain unchanged and green when Design Decision 4 makes a completed row with no completion timestamp fall back live.

10. **major — Bugatti stale detour steps 1–4; the proposed probe cannot prove either path.** It seeds `membership_source = 'github'` although the local selector only serves `'user_orgs'`, backdates slug `tempohq-tset` instead of `tempohq-test`, and expects live member `tempo-test-contributor` although the live mock returns exactly owner and maintainer.

11. **major — Discovery Summary and Slow-path claim for `manager-invites-collaborators.test.toml`; the suite never touches snapshot state and contains no stale assertion.** Running it cannot supply the claimed existing manager-surface stale coverage.

12. **major — Bugatti detour and `expected_files`; materially expanding `selected-member-invite-lifecycle.test.toml` requires the `agent-tests/README.md` inventory row to change in the same seam.** That required file and obligation are absent.

13. **major — Bugatti restore step and Identified Risks; a final ordinary restore step does not execute after an earlier assertion aborts the suite.** The plan's claim that an explicit restore addresses mid-detour failure is false, so the backdated state or probe rows can remain after precisely the failure scenario listed.

14. **minor — `merge_strategy` and Dependencies; the authoritative seam-0006 SHA is `8b31f07d2`.** Front matter names `8b31f0d72`, while Discovery and Dependencies use the authoritative SHA, making the branch point internally inconsistent.

15. **minor — Identified Risks decision-level column; canonical values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`.** The cadence row uses the noncanonical value `agent choice` even though its binding deploy constraint is an instruction the agent must check.
