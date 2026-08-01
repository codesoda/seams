REQUEST_CHANGES — The plan violates locked FR-5/FR-6 behavior, omits required serving-path coverage and observability work, and specifies tests that cannot exercise the intended fallback.

1. **blocker** — **Design Decisions 1 and 3 / Proposed Code Changes; CH-004 requires a fixed 12-hour named constant with no configuration and resolves the boundary toward live serving:** the plan sets `SNAPSHOT_MAX_AGE_HOURS` to 24, adds the explicitly forbidden `TEMPO_SNAPSHOT_MAX_AGE_HOURS` override, and treats exactly 12 hours as fresh. The summary's “12+ hours” claim also contradicts those design decisions.

2. **blocker** — **Design Decision 2; FR-6 requires one caller-captured clock read shared by the serving decision and label:** separate `Utc::now()` calls inside `should_serve_local` and `selector_source` can straddle the threshold. Because each handler calls `selector_source` and then `should_serve_local`, the emitted label can disagree with the path actually served.

3. **blocker** — **Design Decision 5 / Proposed Code Changes; CH-004 locks the missing-row arm as byte-unchanged `None => !local_is_empty`:** the plan changes it to `None => false`, expanding the behavior change beyond the approved contract. It also anchors that arm at line 491 although the recorded line is 419.

4. **blocker** — **Proposed Code Changes “Call sites unchanged”; the settings decision site returns a cached result before reading snapshot state:** a locally sourced settings response can continue serving for up to the 20-minute cache TTL after the snapshot crosses 12 hours. This does not satisfy FR-5's read-time stop-serving requirement at the settings site.

5. **blocker** — **Production Deploy Safety; seam 0006's report requires production schedule activation and one completed 6-hour cycle to be verified and recorded before this seam merges:** stacked code ancestry and a shared image tag do not prove that the manually dispatched production deploy occurred or that Temporal applied and ran the new schedule. The plan incorrectly removes the binding merge gate.

6. **major** — **`selector_source` proposed match; the current `degraded` label covers non-completed snapshots and operations track it as expected-transient:** `Some(s) if s.status != failed => stale` mislabels running first-sync snapshots as stale and retires a live observability contract. This changes semantics unrelated to completed-snapshot age.

7. **major** — **Expected files / Proposed Code Changes; `selector_metrics.rs` accepts only `failed`, `degraded`, and `empty`:** the plan adds a `stale` reason without updating `TRACKED_FALLBACK_REASONS`, so both decision sites silently discard stale fallback metrics. `crates/api/src/observability/selector_metrics.rs` is also absent from `expected_files`.

8. **major** — **Integration Test Plan; FR-5 requires stale coverage at both decision sites:** the plan explicitly omits a settings stale test even though `settings_local_selector_integration_tests.rs` has no live-fallback test today. Shared helper tests cannot verify the settings route's cache-first behavior.

9. **major** — **Unit Test Plan / Discovery Summary; the existing `snapshot(status)` helper always sets `completed_at: None`:** under the proposed completed arm, both existing completed-status tests choose live rather than local. The claims that existing tests are unaffected and remain green unchanged are false.

10. **major** — **Unit Test Plan; the locked threshold ambiguity resolves exactly 12 hours toward live:** tests at 11 and 13 hours do not pin the exact 12-hour boundary. The stated expected outcome that boundary tests pin the threshold rule is unsupported.

11. **major** — **Bugatti seed probe; the local selector serves only `membership_source = 'user_orgs'`:** the proposed probe uses `membership_source = 'github'`, so its fresh-control row cannot appear. The detour therefore fails before proving stale fallback.

12. **major** — **Bugatti backdate step; the authoritative org slug is `tempohq-test`:** the query uses `tempohq-tset`, so it updates no target snapshot row. The stale assertion would not exercise stale state.

13. **major** — **Bugatti stale assertion; the live mock contains only `tempo-test-owner` and `tempo-test-maintainer`:** `tempo-test-contributor` is a local outside-collaborator seed and is not returned by the mocked live members endpoint. Requiring it to appear makes the asserted live-path outcome false.

14. **major** — **Discovery Summary / Slow-path; `manager-invites-collaborators.test.toml` never touches snapshot state or requires suggestions:** the plan falsely treats that suite as existing stale-fallback coverage. Running it cannot supply the claimed manager-surface regression evidence.

15. **major** — **Expected files / Bugatti plan; `docs/web/testing.md:66-70` requires the inventory row to change when a suite is materially expanded:** the plan materially adds a stale detour to `selected-member-invite-lifecycle.test.toml` but omits `agent-tests/README.md` from both the work and `expected_files`.

16. **major** — **Bugatti restore and Identified Risks; the restore occurs only after assertions that can abort the detour:** an explicit final restore step does not restore the backdated snapshot or probe rows when a preceding assertion fails. The risk table's “Addressed” claim is therefore false.

17. **major** — **Front matter `merge_strategy` and Dependencies “Branch to cut”; the exact seam-0006 commit is `8b31f07d2`:** both branch-point declarations use the nonexistent `8b31f0d72`, while other sections use the correct SHA. The submitted stack base is internally inconsistent and does not identify the recorded parent commit.

18. **minor** — **Identified Risks decision level for cadence ordering; canonical values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`:** `agent choice` is not a valid decision-level value.

19. **minor** — **Discovery Summary “CI green”; the context pack records seam 0006's commit, branch, PR, and deploy constraint but no CI result:** the process-state claim is `(unverified)`.
