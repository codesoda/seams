REQUEST_CHANGES — The plan violates locked FR-5 and non-divergence decisions, omits the settings cache path and required contracts, and proposes invalid deployment and test evidence.

1. **blocker — Production Deploy Safety; seam 0006’s report requires production activation plus one completed 6h cycle before this seam merges:** Stacked ancestry only proves that the cadence code is present, not that the manually dispatched production deploy occurred or that Temporal applied and ran the new schedule. The claim that no deploy-verification evidence is needed directly violates the binding ordering constraint.

2. **blocker — Design Decision 2 / FR-6-of-parent’s single caller-captured clock requirement:** Calling `Utc::now()` independently inside `selector_source` and `should_serve_local` permits the emitted label and served path to disagree when the calls straddle the threshold. “Cannot meaningfully straddle” does not satisfy the locked structural non-divergence invariant.

3. **blocker — Proposed Code Changes and Integration Test Plan; settings checks its 20-minute cache before reading snapshot state:** A local result cached just before the threshold can continue serving after the snapshot becomes stale because this plan leaves the settings cache fast path unchanged. FR-5 also explicitly requires stale coverage at both decision sites, while the plan explicitly omits `settings_local_selector_integration_tests.rs`.

4. **major — Design Decision 1 / CH-004’s locked 12-hour named constant with no config, env, or DB plumbing:** The proposed default is `24`, not `12`, and `TEMPO_SNAPSHOT_MAX_AGE_HOURS` is expressly forbidden scope. This would ship the wrong freshness contract and make the locked threshold operationally mutable.

5. **major — Design Decision 3 / CH-004’s fail-safe boundary rule:** The plan serves local data at exactly 12 hours, but the locked ambiguity resolution requires the live path at that boundary. The listed 11-hour and 13-hour tests do not pin the exact threshold despite claiming boundary coverage.

6. **major — Design Decision 5 / CH-004’s byte-unchanged missing-row branch:** Replacing `None => !local_is_empty` with `None => false` contradicts an explicit locked decision. The cited location is also wrong: the authoritative revision places this arm at line 419, not 491.

7. **major — `selector_source` reason match / existing `degraded` contract:** Mapping every non-failed fallback row to `stale` relabels running first-sync rows that must remain `degraded`. Retiring that arm breaks the documented distinction used by operations between terminal failure, expected first-sync transience, and actual staleness.

8. **major — `expected_files` and Proposed Code Changes / complete fallback-reason consumers:** `selector_metrics.rs` will ignore `stale`, `SelectorFallbackReason::try_from` will reject it and cause exporter drops, and the exact observability contract snapshot lacks it. The plan also omits the required telemetry schema, contract test, ops runbook, dashboard, and alert updates while claiming a stable new reason.

9. **major — Discovery Summary and Unit Test Plan / existing completed fixtures have `completed_at: None`:** The proposed logic treats those rows as stale, so `completed_nonempty_serves_local` and `completed_empty_serves_local` cannot remain unchanged and green as claimed. The plan neither updates their fixture helper nor reconciles their assertions with Design Decision 4.

10. **major — Bugatti seed probe / selector membership-source filter:** The probe is seeded with `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The fresh-control row therefore cannot appear and cannot prove local serving.

11. **major — Bugatti backdate step / authoritative org slug:** The update targets `external_slug = 'tempohq-tset'` instead of `tempohq-test`, so it updates no snapshot row. The subsequent absence check therefore cannot establish stale fallback.

12. **major — Bugatti stale assertion / live-GitHub mock inventory:** `tempo-test-contributor` is not returned by the live members mock; only `tempo-test-owner` and `tempo-test-maintainer` are. Requiring the contributor to appear makes the asserted live-path evidence false.

13. **major — Discovery Summary and Slow-path Test Plan / `manager-invites-collaborators.test.toml`:** The suite never touches snapshot state and does not require suggestions, so it contains no existing stale coverage to retain or regress. Running it cannot support the claimed manager-surface stale evidence.

14. **major — `expected_files` and Bugatti plan / `docs/web/testing.md:66-70`:** Materially expanding `selected-member-invite-lifecycle.test.toml` requires updating its `agent-tests/README.md` inventory row in the same seam. That required file and obligation are absent.

15. **major — `merge_strategy` and Dependencies / authoritative seam 0006 HEAD `8b31f07d2`:** The proposed branch point is twice written as `8b31f0d72`, a different SHA, while another dependency line uses the authoritative SHA. The plan is internally inconsistent about the stack base.

16. **minor — Identified Risks decision-level column / canonical process values:** The cadence row uses `agent choice`, which is not one of the exact allowed values. The canonical value for that level is `Agent may decide`.
