REQUEST_CHANGES — The plan violates locked FR-5/FR-6 decisions, omits required selector surfaces and deploy evidence, and specifies tests that cannot prove the change.

1. **blocker — Design Decision 1, Proposed Code Changes, summary/key points (context: FR-5 locks a 12-hour named constant and explicitly forbids config or env plumbing):** The plan sets `SNAPSHOT_MAX_AGE_HOURS` to 24 and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`. This would ship the wrong default threshold and an explicitly out-of-scope override.

2. **blocker — Design Decision 2 and “Call sites unchanged” (context: FR-6 requires one caller-captured clock read shared by the served-path decision and label):** Separate `Utc::now()` calls inside `selector_source` and `should_serve_local` can straddle the threshold and produce a label that differs from the served path. The claimed absence of meaningful divergence does not satisfy the structural invariant.

3. **blocker — Design Decision 5 / `should_serve_local` proposal (context: FR-5 requires the missing-row `None => !local_is_empty` arm to stay byte-unchanged):** The plan changes that arm to `None => false`. This changes serving behavior for a nonempty local selector with no snapshot row contrary to a locked decision.

4. **blocker — Design Decision 3 and Unit Test Plan (context: threshold ambiguity must resolve toward the live path):** The plan defines an exactly-12-hour snapshot as fresh, but the locked fail-safe rule requires live fallback at that boundary. Its listed 11h/13h tests do not test exactly 12 hours despite claiming to pin the boundary.

5. **blocker — Production Deploy Safety, Dependencies, and cadence risk row (context: seam 0006 requires production schedule activation plus one completed 6h cycle, with evidence recorded before this seam merges):** Stacked ancestry and a shared image tag do not prove the manually dispatched production deploy activated the Temporal schedule or completed a cycle. The plan explicitly waives the binding evidence gate and incorrectly claims no external condition exists.

6. **blocker — Proposed Code Changes and settings Integration Test Plan (context: FR-5 covers both decision sites and requires stale coverage at each; settings returns a cached result before reading snapshot state):** Leaving the settings call site unchanged permits cached local suggestions to be served for up to 20 minutes after the snapshot crosses the threshold. Omitting `settings_local_selector_integration_tests.rs` also leaves the explicitly required second-site stale coverage absent.

7. **major — `selector_source` reason match (context: `degraded` identifies non-completed first-sync rows and is tracked operationally):** `Some(s) if s.status != SNAPSHOT_STATUS_FAILED => stale` relabels every running or otherwise non-failed, non-completed snapshot as stale and retires the required `degraded` reason. This breaks the documented reason semantics and existing dashboard/runbook distinction.

8. **major — `expected_files` and Proposed Code Changes (context: stale is absent from the complete metric, telemetry, contract-test, ops-doc, dashboard, and alert reason sets):** The plan omits `selector_metrics.rs`, so stale fallbacks are not counted, and omits `selector_schema.rs`, so stale events are dropped by the exporter. It also leaves `selector_observability_contract_tests.rs`, `docs/ops/member-sync-selector.md`, the dashboard, and the alert annotation inconsistent with the new public reason.

9. **major — Discovery Summary and Unit Test Plan (context: the unit `snapshot(status)` helper always sets `completed_at: None`):** The proposed policy treats completed rows with `completed_at = None` as stale, so the two existing completed-status tests cannot remain unchanged and green as claimed.

10. **major — Bugatti stale detour steps 1, 3, and 4 (context: local serving requires `membership_source='user_orgs'`, the org slug is `tempohq-test`, and the live mock returns only owner and maintainer):** The probe seeded with `membership_source='github'` cannot pass the fresh control, `tempohq-tset` backdates no target row, and `tempo-test-contributor` cannot appear after live fallback. These three assertions make the proposed end-to-end proof nonfunctional.

11. **major — Discovery Summary and Slow-path manager suite claim (context: `manager-invites-collaborators.test.toml` never touches snapshot state and has no stale assertion):** The plan falsely treats that suite as existing manager-surface stale coverage. Running it cannot supply the claimed regression evidence.

12. **major — `expected_files` and Bugatti section (context: materially expanding a Bugatti suite requires updating its `agent-tests/README.md` inventory row):** The required README update is absent from both the boundary and proposed changes.

13. **major — `merge_strategy` and final branch-cut dependency (context: seam 0006 HEAD is `8b31f07d2`):** Both fields name `8b31f0d72`, while the plan’s own Discovery Summary and first Dependencies bullet use the authoritative SHA. The submitted base revision is internally inconsistent and does not identify the recorded seam-0006 commit.

14. **minor — Design Decision 5 source anchor (context: the missing-row arm is at `self_onboarding.rs:419`):** The plan cites line 491, so its review anchor does not point to the recorded code location.

15. **minor — cadence risk row decision level (context: the canonical values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`):** `agent choice` is not a valid decision-level value.
