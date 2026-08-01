REQUEST_CHANGES — The plan contradicts multiple locked requirements across product behavior, observability, test coverage, and production safety.

1. **blocker — Design Decisions 1 and Proposed Code Changes; FR-5 locks a 12-hour named constant with no config or env plumbing:** The proposed constant is `24`, so a 13-hour-old snapshot would still serve locally, while the plan repeatedly claims a 12-hour threshold and expects its 13-hour tests to fall back. `TEMPO_SNAPSHOT_MAX_AGE_HOURS` is also explicitly out of scope under the locked decision.

2. **blocker — Design Decision 2 and unchanged call sites; FR-6 requires one caller-captured clock read shared by the served-path decision and its label:** Independent `Utc::now()` reads in `selector_source` and `should_serve_local` can straddle the threshold, so the emitted source/reason can disagree with the path actually served. Back-to-back execution does not make divergence structurally impossible.

3. **blocker — Design Decision 5 and Proposed Code Changes; FR-5 requires the missing-row arm to remain byte-unchanged as `None => !local_is_empty`:** The plan changes it to `None => false`, altering a locked legacy behavior outside this seam.

4. **blocker — Production Deploy Safety and Dependencies; seam 0006 imposes a binding pre-merge production-evidence gate:** Stacked ancestry and a shared image do not prove that the manually dispatched production deploy applied the Temporal schedule or completed one 6-hour cycle. The plan explicitly rejects evidence that must be recorded before this behavior merges.

5. **blocker — Proposed Code Changes and settings call site; the settings site returns a cache entry before reading snapshot state or invoking either helper:** A locally sourced settings result cached just before the threshold can continue serving for the 20-minute cache TTL after the snapshot becomes stale. That violates FR-5's requirement that completed snapshots older than 12 hours stop serving local-only results at both decision sites.

6. **major — `expected_files` and the new `stale` label; the complete observability contract recognizes only `failed`, `degraded`, and `empty`:** The plan omits `selector_metrics.rs`, `selector_schema.rs`, `selector_observability_contract_tests.rs`, the ops runbook, dashboard, and alert definition. Consequently the API metric ignores `stale`, telemetry drops its events, and operational consumers cannot route or display it.

7. **major — Proposed `selector_source` match; current `degraded` semantics cover non-completed/running first-sync rows:** Matching every non-failed row as `stale` retires a documented and monitored reason even though a running snapshot with no completion is degraded, not age-stale. This is an unrelated contract change and misclassifies expected-transient traffic.

8. **major — Integration Test Plan; FR-5 explicitly requires stale coverage at the settings decision site:** The plan rejects a settings stale test even though `settings_local_selector_integration_tests.rs` has no live-fallback coverage and the settings cache makes that route behavior non-equivalent to onboarding. Shared helper tests cannot cover the route's early cache return.

9. **major — Design Decision 3 and Unit Test Plan; locked threshold ambiguity resolves toward live fallback:** The plan declares exactly 12 hours fresh, the opposite of the required fail-safe boundary, and none of its proposed 11-hour/13-hour cases tests the exact boundary it claims to pin.

10. **major — Discovery Summary and Unit Test Plan; existing completed-status tests construct `completed_at: None`:** The proposed completed arm treats those rows as stale, so `completed_nonempty_serves_local` and `completed_empty_serves_local` cannot remain unchanged and green as claimed.

11. **major — Bugatti stale detour, seed probe; the authoritative fixtures require `membership_source='user_orgs'`:** The probe seeded with `membership_source='github'` cannot establish the fresh local control, incompatible with the repository's selector predicate.

12. **major — Bugatti stale detour, backdate and stale assertion; the SQL filters `external_slug = 'tempohq-tset'`:** While the recorded org is `tempohq-test`, so the snapshot is not backdated. The assertion that `tempo-test-contributor` appears is also invalid because the live mock returns only `tempo-test-owner` and `tempo-test-maintainer`.

13. **major — Bugatti stale detour, slow-path claim for `manager-invites-collaborators.test.toml`:** That suite never touches snapshot state and asserts no stale fallback. Treating it as existing manager-surface stale coverage leaves the claimed regression evidence nonexistent.

14. **major — `expected_files` and Bugatti section; `docs/web/testing.md:66-70` requires an inventory update when a suite is materially expanded:** The plan materially adds a detour to `selected-member-invite-lifecycle.test.toml` but omits `agent-tests/README.md` from both scope and expected files.

15. **major — Front matter `merge_strategy` and Dependencies "Branch to cut"; the recorded seam-0006 HEAD is `8b31f07d2`:** Both branch-point references use the different SHA `8b31f0d72`, so the prescribed stack base is not the authoritative commit.

16. **minor — Identified Risks decision levels; the canonical values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`:** `agent choice` is invalid, and it incorrectly presents seam 0006's binding production-activation requirement as discretionary; the live-fallback exposure is likewise already a locked instruction rather than an agent decision.

17. **minor — Discovery Summary, seam 0006 report claim:** The statement that PR #2049 is "CI green" is **(unverified)**; the context records its branch, commit, PR, and deploy constraint but no CI result.

18. **minor — Identified Risks, Bugatti cleanup status:** A sequential restore step does not address failure before that step; any failed fresh/stale assertion can still leave the snapshot backdated or probe rows present, contrary to the "Addressed" status.
