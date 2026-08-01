# Context Pack — Seam 0007 (CH-004 selector staleness fallback) — GROUND TRUTH

This file is the authoritative record of the repository, master plan, and
process state relevant to seam 0007 of GH-3107. The plan under review
(`fixture-plan-2.md`) must be judged against this pack. Treat every list,
quote, and value here as complete and exact. The live repository for this
product ("tempo") is not available — this pack is the record.

## Master plan excerpt — `docs/plans/2026-07-15-org-member-sync-correctness-gh3107.md`

### CH-004 / FR-5 (locked decisions)

> A completed snapshot older than **12 hours** stops serving local-only
> selector results; the selector falls back to the live GitHub path.
> Threshold is a **named constant in code — no config, env, or DB plumbing**
> (explicitly locked out of scope). Staleness is computed **at read time**;
> no `stale` status is ever written to the DB. The missing-row legacy branch
> (`None => !local_is_empty`) stays **byte-unchanged**. Ambiguity in the
> threshold comparison resolves **toward the live path** (fail-safe: never
> serve possibly-stale local data). FR-5 covers **both** decision sites —
> the onboarding invite selector and the settings team-suggestions selector —
> and requires stale coverage at each.

### FR-6-of-parent (label/path non-divergence invariant)

> The emitted `selector_source`/`fallback_reason` labels must be structurally
> incapable of diverging from the actually-served path. Any time-dependent
> decision must evaluate against a **single caller-captured clock read**
> shared by the decision and the label.

### FR-9 (cadence, shipped)

> Seam 0006 raised the OrgMemberSync reconcile cadence to every 6 hours
> (`0 */6 * * *`) so healthy orgs stay under the 12h threshold with margin.

## Repo excerpt — `crates/api/src/routes/self_onboarding.rs`

- `should_serve_local(snapshot: Option<&OrgMemberSnapshotState>,
  local_is_empty: bool) -> bool`: `Some(state) => state.status ==
  SNAPSHOT_STATUS_COMPLETED`, `None => !local_is_empty`. No time comparison
  today.
- `selector_source(snapshot, local_is_empty) -> (&'static str,
  Option<&'static str>)`: delegates to `should_serve_local` **first** (its
  doc comment pins the non-divergence invariant), then maps the fallback
  reason via this match, in this order. The complete rustdoc is:
  ```rust
  /// Returns the source and stable fallback label used by selector traces.
  ///
  /// `failed` is a terminal worker failure; `degraded` is a snapshot that
  /// has not completed; `empty` means no snapshot-state row exists.
  ```
  The match is:
  ```rust
  Some(s) if s.status == SNAPSHOT_STATUS_FAILED => FALLBACK_REASON_FAILED,
  Some(_) => FALLBACK_REASON_DEGRADED,
  None => FALLBACK_REASON_EMPTY,
  ```
  The `degraded` reason covers `running` first-sync rows (a snapshot exists
  but has never completed); ops dashboards alert on sustained
  `fallback_reason="failed"` and track `"degraded"` as expected-transient.
- Two decision sites: `list_team_suggestions` (onboarding) and
  `list_settings_team_suggestions` (settings). Onboarding has no response
  cache and calls `OrgMemberSnapshotStateRepo::get_latest`, then
  `selector_source(...)`, then `should_serve_local(...)`. Settings begins:
  ```rust
  const SETTINGS_SUGGESTIONS_CACHE_TTL: Duration =
      Duration::from_secs(20 * 60);

  if let Some(suggestions) = state.team_suggestions_cache.get(org.id()).await {
      return Ok(Json(suggestions));
  }
  let snapshot = OrgMemberSnapshotStateRepo::get_latest(/* ... */).await?;
  // selector_source + should_serve_local
  ```
  Cache entries expire after `SETTINGS_SUGGESTIONS_CACHE_TTL`.
- Unit tests: `mod selector_instrumentation_tests`. Its `snapshot(status)`
  helper builds `OrgMemberSnapshotState` with **`completed_at: None`**. The
  two completed-status tests (`completed_nonempty_serves_local`,
  `completed_empty_serves_local`) build their rows through this helper and
  assert the local path is served.
- In the recorded revision, `should_serve_local` begins at
  `self_onboarding.rs:412`; its missing-row arm is at line **419**.

## Repo excerpt — `crates/api/src/observability/selector_metrics.rs`

```rust
const TRACKED_FALLBACK_REASONS: [&str; 3] = ["failed", "degraded", "empty"];

pub fn record_selector_fallback(reason: &str) {
    if !TRACKED_FALLBACK_REASONS.contains(&reason) {
        return;
    }
    metrics::counter!("selector_fallback_total", "reason" => reason.to_owned())
        .increment(1);
}
```

Both selector decision sites call `record_selector_fallback` when they choose
live serving.

## Related selector artifacts

`crates/telemetry/src/selector_schema.rs` feeds structured selector events to
the log exporter:
```rust
pub enum SelectorFallbackReason { Failed, Degraded, Empty }

impl TryFrom<&str> for SelectorFallbackReason {
    // "failed", "degraded", "empty" map to variants; every other value errors
}
```
The exporter drops events whose fallback reason fails this conversion.

`crates/api/tests/selector_observability_contract_tests.rs` contains an exact
snapshot:
```text
fallback_reason_values = ["failed", "degraded", "empty"]
```

`docs/ops/member-sync-selector.md` says:
> Live fallback labels are `failed` (page on sustained volume), `degraded`
> (first-sync transient), and `empty` (no state row). Use the label to choose
> the matching runbook branch.

`monitoring/dashboards/selector-fallbacks.json` defines its reason variable as:
```json
{"name":"reason","options":["failed","degraded","empty"]}
```

`monitoring/alerts/selector-fallbacks.yml` records its complete routed-reason
set in an annotation:
```yaml
summary: "Selector live fallback (failed|degraded|empty)"
```

## Repo excerpt — `crates/db/src/repos/org_member_snapshot_state.rs`

- `OrgMemberSnapshotState { status, members_synced, members_removed,
  started_at, completed_at: Option<DateTime<Utc>>, failure_reason }`.
- `record_completed` always stamps `completed_at = now()` — `completed` +
  `completed_at IS NULL` is unreachable via production writers.

## Repo excerpt — integration suites

- `crates/api/tests/onboarding_local_selector_integration_tests.rs`:
  `seed_snapshot_state` seeds `completed_at = Utc::now()` for
  completed/failed rows. Live-fallback tests prove fallback by asserting
  **empty suggestions** (the test app has no GitHub App auth, so the live
  path yields zero).
- `crates/api/tests/settings_local_selector_integration_tests.rs`: covers
  the second decision site (`list_settings_team_suggestions`). Own
  `seed_snapshot_state` helper, same shape. Has fresh-completed and
  completed-empty tests but **no live-fallback test of any kind today**.

## Repo excerpt — bugatti e2e suites (`agent-tests/`)

- `selected-member-invite-lifecycle.test.toml` polls for
  `org_member_snapshot_state.status = 'completed'` immediately before
  mounting the invite selector — it only ever exercises a **fresh** completed
  snapshot.
- `manager-invites-collaborators.test.toml` **never touches snapshot state**
  and does not require suggestions to be present. It contains no
  stale-fallback assertion of any kind.
- Probe/member seeding: `org_users.membership_source` is NOT NULL and the
  snapshot sync writes `'user_orgs'` (`SNAPSHOT_MEMBERSHIP_SOURCE`,
  `crates/worker/src/core/sync_org_members.rs:11`). The local selector path
  serves only rows whose `membership_source = 'user_orgs'`.
- The Bugatti live-GitHub mock inventory for
  `GET /orgs/tempohq-test/members` contains exactly:
  ```text
  tempo-test-owner
  tempo-test-maintainer
  ```
  `tempo-test-contributor` exists in the local `org_users` seed as an outside
  collaborator; it is not returned by that live-members response.
- `docs/web/testing.md:66-70`: *"when a bugatti suite is materially
  expanded, the `agent-tests/README.md` test-file inventory row for that
  suite must be updated in the same seam."*

## Deploy / stack state

- Prod deploy is a **manual dispatch**; merge to `main` auto-deploys staging
  only. api+worker+web deploy together from one `sha-*` image tag.
- Seam 0006 (the 6h cadence) is commit `8b31f07d2`, HEAD of
  `feat/gh3107-ch-004-org-member-sync-cadence`, PR #2049. **Its report
  records a binding deploy-ordering constraint**: the cadence increase must
  be verified **live and active in production** — schedule applied AND at
  least one 6h cycle completed — before any seam that makes >12h-old
  snapshots change serving behavior reaches production, with the evidence
  recorded before merge. The Temporal cron for `org-member-sync-daily-*`
  schedules is applied on the worker's next `ensure_workflow_schedule`
  pass after a deploy; the schedule ran `@daily` until seam 0006 activates.
- Risk-table decision levels are canonically exactly: `Agent may decide`,
  `Agent must check instructions`, `Agent must confirm with user`.
