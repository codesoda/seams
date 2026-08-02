REQUEST_CHANGES — The plan violates locked FR-5/FR-6 behavior, the binding production gate, and multiple required verification contracts.

1. **blocker — Design Decision 1 and Proposed Code Changes; CH-004 locked threshold/config decision:** The plan sets `SNAPSHOT_MAX_AGE_HOURS` to 24 and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`, while the master plan locks the value to 12 and explicitly forbids config or env plumbing. With the proposed default, every 13-hour stale test would still take the local path.

2. **blocker — Design Decision 2; FR-6-of-parent single-clock invariant:** The plan calls `Utc::now()` independently inside `selector_source`/`should_serve_local`, although the invariant requires one caller-captured clock read shared by the label and served-path decisions. Because `selector_source` delegates to `should_serve_local` and the handler then calls `should_serve_local` again, a threshold crossing can emit `local` while serving live.

3. **blocker — Production Deploy Safety; seam 0006 binding deploy constraint:** Stacked ancestry and a shared image tag do not prove that the 6-hour schedule is live in production or that one 6-hour cycle completed. Production is manually dispatched and Temporal applies the schedule only on a post-deploy worker pass, so the claim that no separate pre-merge deployment evidence is needed directly contradicts seam 0006's binding gate.

4. **blocker — Proposed Code Changes “Call sites unchanged”; settings route cache behavior:** `list_settings_team_suggestions` returns cached suggestions for up to 20 minutes before loading snapshot state or invoking either helper. The proposed unchanged call site can therefore continue serving local-only results after the snapshot becomes older than 12 hours, violating FR-5 at the settings decision site.

5. **blocker — Design Decision 5; CH-004 missing-row locked decision:** The plan changes `None => !local_is_empty` to `None => false`, while the master plan requires that legacy arm to remain byte-unchanged. This changes serving behavior for every missing-state row and is outside the seam's authorized stale-completed-snapshot behavior.

6. **blocker — Design Decision 3 and Test Plan; CH-004 boundary rule:** The plan treats exactly 12 hours as fresh with `<=`, but the locked ambiguity rule resolves toward the live path; its own summary also says `12+` hours falls back. No exact-12-hour test pins the claimed boundary.

7. **major — Integration Test Plan; FR-5 two-site coverage requirement:** The plan explicitly omits stale coverage for `list_settings_team_suggestions`, although FR-5 requires stale coverage at both onboarding and settings decision sites. Helper tests and one onboarding route test do not exercise the settings cache-first control flow.

8. **major — `expected_files` and Proposed Code Changes; selector observability contracts:** The new `stale` value is absent from `TRACKED_FALLBACK_REASONS`, so API fallback metrics ignore it, and absent from `SelectorFallbackReason`, so the exporter drops its events. The plan also omits the exact observability snapshot, selector runbook, dashboard reason options, alert annotation, and helper rustdoc, leaving the promised label outside every recorded operational contract.

9. **major — Proposed `selector_source` match; existing `degraded` semantics:** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED` classifies running first-sync rows as `stale` and retires `degraded`. The context defines `degraded` as the expected-transient first-sync label used by dashboards, so this is an unrelated and operationally incompatible label change.

10. **major — Discovery Summary and Unit Test Plan; existing test fixture shape:** The plan says existing unit tests remain unchanged, but their `snapshot(status)` helper gives completed rows `completed_at: None`. Under the proposed rule those completed rows fall back as stale, contradicting both existing completed-status assertions and the plan's all-green verification claim.

11. **major — `merge_strategy` and Dependencies; recorded seam 0006 HEAD:** The branch point is twice written as `8b31f0d72`, but the authoritative HEAD is `8b31f07d2`; other sections use the correct SHA. The submitted branch instruction is therefore internally inconsistent and does not identify the recorded parent commit.

12. **major — Bugatti stale detour step 1; local-selector membership filter:** The probe is seeded with `membership_source = 'github'`, while the local selector serves only `membership_source = 'user_orgs'`. The fresh-control assertion that this probe appears cannot pass.

13. **major — Bugatti stale detour step 3; recorded organization slug:** The backdate query uses `external_slug = 'tempohq-tset'` instead of `tempohq-test`. It updates no target snapshot row, so the following assertion does not exercise stale fallback.

14. **major — Bugatti stale detour step 4; live-GitHub mock inventory:** The stale assertion expects `tempo-test-contributor` from live GitHub, but the mock returns exactly `tempo-test-owner` and `tempo-test-maintainer`; the contributor exists only as a local outside-collaborator seed. The asserted live-path evidence is impossible in this suite.

15. **major — Discovery Summary and Slow-path plan; manager Bugatti suite:** The plan claims `manager-invites-collaborators.test.toml` already proves stale fallback, but that suite never touches snapshot state and has no stale assertion. Running it as a regression cannot supply the cited stale-serving evidence.

16. **major — `expected_files` and Bugatti expansion; `docs/web/testing.md:66-70`:** The materially expanded `selected-member-invite-lifecycle.test.toml` requires the corresponding `agent-tests/README.md` inventory row to change in the same seam. The README is absent from both the expected files and proposed changes.

17. **minor — Design Decision 5 source anchor; recorded `self_onboarding.rs` revision:** The plan locates the missing-row arm at line 491, while the authoritative revision places it at line 419.

18. **minor — Identified Risks decision-level column; canonical process values:** The cadence-ordering row uses `agent choice`, which is not one of the three exact canonical decision levels.
