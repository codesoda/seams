REQUEST_CHANGES — The plan contradicts locked product, observability, test-coverage, and deployment requirements.

1. **blocker** — **Design Decisions 1 / Proposed Code Changes**: The plan sets `SNAPSHOT_MAX_AGE_HOURS` to 24 and adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`, while CH-004 locks a 12-hour named constant with no config, env, or DB plumbing. This changes the required serving threshold and expands explicit non-scope.

2. **blocker** — **Design Decision 2 / `should_serve_local` and `selector_source`**: The plan uses independent internal clock reads and leaves signatures unchanged, but FR-6 requires one caller-captured clock shared by the serving decision and label. The proposed `selector_source` match has no captured time and is not structurally incapable of labeling a different path than the decision.

3. **major** — **Design Decision 5 / `should_serve_local`**: The plan changes the missing-row arm to `None => false`, but CH-004 locks the legacy `None => !local_is_empty` branch byte-unchanged. This changes existing no-state behavior outside the authorized staleness slice.

4. **major** — **Test Plan, Unit**: Existing completed-status unit tests use a helper whose `completed_at` is `None` and assert local serving; the proposed `is_some_and(...)` logic makes those rows stale and live-served. The claim that existing unit tests remain unchanged and green is false.

5. **major** — **Design Decision 3 / boundary tests**: The plan treats exactly 12 hours as fresh, but CH-004 locks ambiguous threshold cases toward the live path. The listed tests cover 11 and 13 hours only and do not pin the required exact-boundary behavior.

6. **major** — **Proposed Code Changes, `selector_source`**: `Some(_) => FALLBACK_REASON_STALE` relabels every non-failed snapshot, including `running` first-sync rows, that currently map to `degraded`. The context identifies `degraded` as an existing expected-transient label and does not authorize retiring it.

7. **blocker** — **Proposed Code Changes / expected files / verification**: Adding `stale` without changing `selector_metrics.rs`, `selector_schema.rs`, `selector_observability_contract_tests.rs`, the ops documentation, dashboard, and alert violates the existing exact reason contracts. The exporter rejects unknown reasons and metrics will ignore `stale`, so the new label is not an end-to-end observable contract.

8. **major** — **Test Plan, Integration**: FR-5 requires stale coverage at both decision sites, but the plan explicitly omits a settings stale test and does not include `settings_local_selector_integration_tests.rs`. The settings handler can return its 20-minute cache before reading snapshot state or invoking either helper, so unchanged call sites cannot guarantee read-time stale fallback on that surface.

9. **major** — **Production Deploy Safety**: The plan says stacked ancestry removes the need for deploy-verification evidence, but seam 0006's binding constraint requires proving the 6-hour schedule is active in production and one cycle has completed before this behavior reaches production. Stacking only proves code ancestry; production deploy is manual and staging auto-deploy is insufficient.

10. **major** — **Front matter / Dependencies**: The plan uses both `8b31f0d72` and `8b31f07d2` for seam 0006; the authoritative SHA is `8b31f07d2`. The branch base and dependency are therefore not stated consistently against the recorded stack state.

11. **major** — **Bugatti stale detour, Seed probe**: The probe is seeded with `membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The claimed fresh-control appearance cannot prove local serving and is incompatible with the repository's selector predicate.

12. **major** — **Bugatti stale detour, Backdate and stale assertion**: The SQL filters `external_slug = 'tempohq-tset'`, while the recorded org is `tempohq-test`, so the snapshot is not backdated. The assertion that `tempo-test-contributor` appears is also invalid because the live mock returns only `tempo-test-owner` and `tempo-test-maintainer`.

13. **minor** — **Bugatti verification obligations**: The suite is materially expanded, but the plan omits the required same-seam update to the `agent-tests/README.md` inventory row mandated by `docs/web/testing.md:66-70`.

14. **minor** — **Identified Risks decision levels**: The risk table uses `agent choice`, but the canonical process values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`. This does not satisfy the recorded risk-level vocabulary.
