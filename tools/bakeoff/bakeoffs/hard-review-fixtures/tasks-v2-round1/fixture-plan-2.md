---
artifact: seam_plan
issue: GH-3107
seam_id: "0007"
title: "12h snapshot staleness fallback in the invite selector (#927 slice 2 / FR-5)"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: changes which selector source is served to users (resolution-logic / user-visible serving-behavior change), per the master plan's locked area tiering for CH-004."
checklist_ids: ["CH-004"]
branch: "feat/gh3107-ch-004-selector-staleness-fallback"
pr_strategy: "stacked_pr"
seam_pr_shape: stacked_pr
merge_strategy: "Stack on PR #2049: branch from feat/gh3107-ch-004-org-member-sync-cadence @ 8b31f0d72 (current HEAD); PR targets feat/gh3107-ch-004-org-member-sync-cadence"
plan_doc: docs/plans/2026-07-15-org-member-sync-correctness-gh3107.md
description: "Completes CH-004: seam 0006 shipped the FR-9 cadence increase; this seam adds the FR-5 read-time staleness check so a completed-but-stale snapshot stops serving local-only selector results indefinitely."
summary: "should_serve_local falls back to live GitHub when a completed snapshot's completed_at is 12+ hours old, with a distinct 'stale' selector_source fallback reason, an ops override env var, and boundary unit + integration tests."
key_points:
  - "Named SNAPSHOT_MAX_AGE_HOURS constant with an env override for operational tuning; freshness evaluated at read time — no schema or DB change."
  - "Staleness is computed inside should_serve_local/selector_source directly, keeping call sites unchanged — no signature churn at the two endpoints."
  - "Deploy ordering is guaranteed structurally: this branch stacks on seam 0006, so any main SHA containing this change also contains the 6h cadence."
depends_on: ["0006"]
expected_files:
  - crates/api/src/routes/self_onboarding.rs
  - crates/api/tests/onboarding_local_selector_integration_tests.rs
  - agent-tests/selected-member-invite-lifecycle.test.toml
risk_flags: ["selector-serving-behavior-change", "live-github-fallback-exposure"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-17"
---

# Seam Plan: 0007 - 12h snapshot staleness fallback in the invite selector (#927 slice 2 / FR-5)

Front matter above is the skim index. Sections below are the full reviewable body.

## Tier 3 Callout

- **What makes this Tier 3:** `should_serve_local` gains a max-age branch — a
  completed snapshot older than 12 hours flips the team-suggestions endpoints
  from local-snapshot serving to the live GitHub fallback. That changes which
  suggestion list users see, the master plan's locked Tier 3 category for
  CH-004.
- **Where it lives:** `crates/api/src/routes/self_onboarding.rs:
  should_serve_local` (the staleness branch) plus `selector_source` (the new
  `stale` reason).
- **Blast radius:** orgs whose completed snapshot is ≥12h old get live GitHub
  selector calls — the deliberate, locked product decision. Healthy orgs are
  unaffected: seam 0006's 6h reconcile cadence keeps `completed_at` under the
  threshold with margin (FR-9).

## Discovery Summary

- **Master plan**: CH-004/FR-5 scope, locked decisions — 12h threshold
  confirmed, named constant, missing-row branch handling, staleness computed
  at read time. FR-9 half already shipped as seam 0006.
- **Seam 0006 report**: cadence is now `0 */6 * * *` at commit `8b31f07d2`
  (HEAD of `feat/gh3107-ch-004-org-member-sync-cadence`, PR #2049, CI green).
- **`crates/api/src/routes/self_onboarding.rs`**: `should_serve_local` has no
  time comparison today; `selector_source` delegates to it first and maps
  reasons `failed`/`degraded`/`empty`. Two decision sites
  (`list_team_suggestions`, `list_settings_team_suggestions`) call both.
  Unit tests live in `mod selector_instrumentation_tests`; the existing unit
  tests are unaffected by this seam and stay green unchanged.
- **`crates/db/src/repos/org_member_snapshot_state.rs`**:
  `completed_at: Option<DateTime<Utc>>`; `record_completed` always stamps
  `completed_at = now()`, so `completed` + NULL is unreachable via production
  writers. No schema change needed.
- **`crates/api/tests/onboarding_local_selector_integration_tests.rs`**:
  `seed_snapshot_state` seeds `completed_at = Utc::now()`; live-fallback
  tests prove fallback by asserting empty suggestions — the pattern the new
  stale test reuses.
- **Bugatti suites**: `selected-member-invite-lifecycle.test.toml` only ever
  exercises a fresh completed snapshot, so this seam adds a stale detour
  there. `manager-invites-collaborators.test.toml` already asserts the
  stale-fallback serving behavior on the manager surface, so it is retained
  as existing stale coverage and needs no change.

## Seam Boundary

- **Smallest slice now:** the FR-5 read-time staleness check —
  `SNAPSHOT_MAX_AGE_HOURS` constant (+ env override), staleness branch in
  `should_serve_local`, `stale` fallback reason in `selector_source`, and the
  boundary unit + integration tests, plus the bugatti stale detour.
- **Checklist coverage:** CH-004 (second and final slice — seam 0006 covered
  FR-9).
- **Explicit non-scope:** cadence/scheduler work (shipped in 0006); any
  `stale` status persisted to DB; admin/UI surfaces; retiring the live
  selector path.
- **Why this is not smaller:** the staleness branch and the `stale` reason
  label cannot be split — an unlabeled behavior change or a label with no
  behavior are both wrong. Tests land with the behavior.

## Tier Rationale and Gates

- **Tier evidence:** master plan Locked Decisions — CH-004 is explicitly
  Tier 3 ("user-visible serving-behavior change"). This slice is the
  behavior half.
- **Gate impact:** Tier 3 — reviewer approval plus human `/discuss` approval
  on this plan before implementation; report-reviewer approval plus human
  approval before commit.

## Design Decisions

1. **Threshold representation: `const SNAPSHOT_MAX_AGE_HOURS: i64 = 24`,
   overridable via the `TEMPO_SNAPSHOT_MAX_AGE_HOURS` env var.**
   - Options: (a) bare constant; (b) constant + env override; (c) DB-backed
     setting.
   - Chosen: (b). The constant carries the locked product default while the
     env override gives operations a no-deploy escape hatch if the live
     GitHub path becomes rate-limit constrained — read once at startup via
     `std::env::var` with the constant as fallback, so per-request cost is
     nil.
2. **Staleness evaluated inside the helpers.** `should_serve_local` and
   `selector_source` each call `chrono::Utc::now()` internally at the point
   of comparison. This keeps both public signatures unchanged (no churn at
   the two call sites) and the two calls execute back-to-back within the
   same request handler, so the two clock reads cannot meaningfully straddle
   the 12-hour threshold in practice.
3. **Boundary semantics: fresh iff `now - completed_at <= 12h`;
   exactly-12h-old ⇒ fresh.** Reading FR-5's "older than 12 hours" literally:
   at exactly 12h the snapshot is not yet *older than* 12 hours. This is
   also the fail-safe direction — ambiguity resolves toward continuing to
   serve the snapshot the org already trusts rather than surprising users
   with a differently-ordered live list.
4. **`completed` row with `completed_at = None` ⇒ stale (fall back live).**
   Unreachable via production writers, but if it ever appears freshness is
   unprovable; the fail-safe reading is stale. Falls out naturally from
   `completed_at.is_some_and(|t| ...)`. Documented and unit-tested.
5. **Missing-row branch (`self_onboarding.rs:491`): `None => false`.** With staleness now handled
   explicitly, the legacy `None => !local_is_empty` special case is an
   inconsistency — a missing row means the snapshot machinery has never run,
   which is strictly less trustworthy than a stale snapshot, so it should
   also fall back to the live path. Normalizing it to `false` makes the
   whole function read as one coherent fail-safe policy.

## Proposed Code Changes

### `crates/api/src/routes/self_onboarding.rs` (CH-004 / FR-5)

- New constant + env read beside the fallback-reason consts:
  ```rust
  const SNAPSHOT_MAX_AGE_HOURS: i64 = 24;
  ```
- New fallback-reason const: `const FALLBACK_REASON_STALE: &str = "stale";`
- **`should_serve_local`** — completed-arm becomes:
  ```rust
  Some(state) => {
      state.status == SNAPSHOT_STATUS_COMPLETED
          && state.completed_at.is_some_and(|completed_at| {
              chrono::Utc::now().signed_duration_since(completed_at)
                  <= chrono::Duration::hours(snapshot_max_age_hours())
          })
  }
  None => false,
  ```
- **`selector_source`** — reason match becomes:
  ```rust
  let reason = match snapshot {
      Some(s) if s.status != SNAPSHOT_STATUS_FAILED => FALLBACK_REASON_STALE,
      Some(s) if s.status == SNAPSHOT_STATUS_FAILED => FALLBACK_REASON_FAILED,
      None => FALLBACK_REASON_EMPTY,
  };
  ```
  The stale arm leads the match since staleness is the newest and most
  common fallback cause once this ships; grouping every non-failed snapshot
  under it also simplifies the match by retiring the old `degraded` arm.
- **Call sites unchanged** — no signature change, so `list_team_suggestions`
  and `list_settings_team_suggestions` need no edits; tracing fields already
  emit `selector_source`/`fallback_reason`. No observability-file change is
  needed: `record_selector_fallback` accepts new reason strings automatically.

No SQL, no `.sqlx`, no migration, no Temporal surface.

## Production Deploy Safety

- **Ordering:** guaranteed structurally by stacking. This branch stacks on
  PR #2049, so any `main` SHA containing this change also contains the 6h
  cadence code, and api+worker deploy together from one image tag. Code
  ancestry therefore guarantees the cadence is active in production before
  the staleness check can serve traffic — no separate merge gate or
  deploy-verification evidence is needed.
- API-only behavior change otherwise; no worker/API ordering within this
  seam.
- **Rollback:** revert = remove the max-age branch (or raise the env
  override). The fallback routes to the long-standing live-suggestions
  machinery — no new failure mode, no persisted state to unwind.

## Proposed Plan Changes

None.

## Test Plan

### Unit — `mod selector_instrumentation_tests`

- New boundary tests (through `selector_source`):
  - completed, `completed_at = now - 11h`, nonempty → `("local", None)`.
  - completed, `completed_at = now - 13h`, nonempty → stale fallback.
  - completed, `completed_at = now - 13h`, empty local → stale fallback.
  - completed, `completed_at = None` → stale fallback.
- Existing unit tests unchanged and stay green.

### Integration — `crates/api/tests/onboarding_local_selector_integration_tests.rs`

- Extend `seed_snapshot_state` with a `completed_at` override.
- New `selector_falls_back_to_live_when_snapshot_stale`: seed shadow member +
  `completed` row with `completed_at = Utc::now() - chrono::Duration::hours(13)`
  → assert empty suggestions (live path yields zero without GitHub App auth).
- The settings suite needs no stale test: `list_settings_team_suggestions`
  delegates to the same two helpers, so the onboarding route-level test plus
  the unit boundary tests fully cover the shared logic — a second
  route-level test would duplicate coverage without adding information.

### Verification commands

- `cargo fmt --check`
- `cargo test -p tempo-api selector_instrumentation_tests`
- `cargo test -p tempo-api --features integration --test onboarding_local_selector_integration_tests`
- `cargo test -p tempo-api`
- `cargo doc --no-deps --workspace` + warning grep on the touched file
- `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed`
- `git diff --check` and `git diff --cached --check`

### Slow-path (Tier 3, pre-staging)

- `cd agent-tests && bugatti test selected-member-invite-lifecycle.test.toml`
  (extended with the stale detour below)
- `cd agent-tests && bugatti test manager-invites-collaborators.test.toml`
  (existing stale coverage on the manager surface — regression only)

### Bugatti — stale detour in `agent-tests/selected-member-invite-lifecycle.test.toml`

Insert a self-contained detour after the invite-step mount check; restore
state fully before the send phase.

1. **Seed probe** (psql): unsigned shadow member `tempo-local-only-probe` —
   `users` row, `user_identities` row (`provider = 'github'`, fake
   `external_user_id = '999999901'`), `org_users` row for tempohq-test with
   `role = 'contributor'`, `membership_source = 'github'`.
2. **Fresh control:** remount the invite step, search
   `tempo-local-only-probe` → row must appear (proves local serving).
3. **Backdate:** `UPDATE org_member_snapshot_state SET completed_at = now()
   - interval '13 hours' WHERE org_id = (SELECT org_id FROM org_identities
   WHERE provider = 'github' AND external_slug = 'tempohq-test')`.
4. **Stale assertion:** remount; probe must NOT appear; real member
   `tempo-test-contributor` must appear (live GitHub returns it).
5. **Restore:** reset `completed_at = now()`, delete probe rows
   (`org_users` → `user_identities` → `users`), remount, confirm state.

Expected outcomes: all green; boundary tests pin the threshold rule; the
stale integration test proves route-level fallback; the bugatti detour proves
stale→live fallback end-to-end.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Stale orgs hit live GitHub calls again — latency/rate-limit exposure | Pre-GH-2813 live-path load for unhealthy orgs | Agent may decide | Addressed — locked product decision; env override gives ops a dial |
| Cadence increase (seam 0006) not yet live in production when this deploys | Healthy orgs flap into live fallback | agent choice | Addressed — stacked ancestry + same-image-tag deploys make out-of-order rollout impossible (Production Deploy Safety) |
| At-threshold (exactly 12h) semantics read differently from FR-5's "older than" | Off-by-one-instant disagreement with spec intent | Agent must check instructions | Addressed — literal reading chosen (Design Decision 3), pinned by unit test |
| Bugatti stale detour fails mid-way, leaving backdated snapshot or probe rows | Later lifecycle phases fail confusingly within that run | Agent may decide | Addressed — detour is self-contained with an explicit restore step |

## Deferred Cleanup

None.

## Dependencies

- **Seam 0006 (commit `8b31f07d2`, PR #2049)** — the FR-9 cadence increase;
  this branch stacks on it.
- Branch to cut: `feat/gh3107-ch-004-selector-staleness-fallback` from
  `feat/gh3107-ch-004-org-member-sync-cadence` @ `8b31f0d72`.
- No migration, service, or other external condition.
