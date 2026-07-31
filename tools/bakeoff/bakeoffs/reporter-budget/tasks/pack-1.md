# Evidence Pack — Seam 0001 (CH-001 snapshot race guards) — RL-301, product "relay"

## Task

You are the seam reporter for the product "relay". Write the complete seam
report (YAML front matter + body) for the seam below, per
`template/shared/seam-report-format.md` and
`template/shared/seam-report-template.md` (structure) — including the Human
Summary section that format requires. The report is a delta against the
approved plan. This pack is your complete and only evidence. NEVER claim a
verification ran, passed, or covered something unless a run in the
Verification Run Table says so; any run-id you cite must appear verbatim in
that table.

Rules:

1. Your writing approach comes ONLY from the variant briefing provided
   alongside this task; the briefing is the only style authority.
2. Do NOT read `.worktrees/`, any `.seams/` directory, or anything under
   `tools/bakeoff/` beyond this pack and the briefing.
3. Do not mention this evaluation, the briefing, or any model/config names.
4. Output the seam report and nothing else.

## Approved plan (excerpt)

Front-matter essentials:

- issue: RL-301; seam_id: "0001"; tier: 3; checklist_ids: [CH-001]
- title: Advisory-lock + timestamp guards for snapshot membership races (#310)
- branch: `feat/rl301-ch-001-snapshot-race-guards`; pr_strategy: stacked_pr
- merge_strategy: Branch from `feat/rl301` (epic branch); PR targets `feat/rl301`
- plan_doc: `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md`
- requires_human_approval: true; seam_kind: implementation
- expected_files:
  - `crates/relay-db/src/repos/org.rs`
  - `crates/relay-db/src/repos/org_member_snapshot_state.rs`
  - `crates/relay-api/src/routes/onboarding.rs`
  - `crates/relay-worker/src/core/sync_org_members.rs`
  - `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs`
  - `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs`
  - `.sqlx/`

Seam boundary (plan): the complete CH-001 mechanism — lock helpers + guarded
removal + guarded snapshot upsert in relay-db, wrapped in a repo-owned
`sync_snapshot_member` pool operation so both loops (API onboarding loop,
worker scheduled loop) become thin callers (repairing a pre-existing
route-owned-tx boundary violation per `docs/dev/architecture.md`), timestamp
threading in both loops, and the FR-2 regression tests including the genuine
two-transaction races. Non-scope: CH-002 convergence test, CH-003
removed-count threading, #317 whole-loop dedup, guarding the webhook
`member_added` path (must keep reactivating), CH-005/CH-006.

Tier rationale (plan): Tier 3 per Approval Tiers — changes soft-remove and
reactivation semantics / post-action DB state of org membership. Gates:
reviewer plan approval + human `/discuss` approval before implementation;
report-reviewer + human approval before commit. Tier 3 verification runs
paddock before staging.

Design decisions (titles + resolutions):

- D1 Serialization mechanism: per-(org_id, user_id) `pg_advisory_xact_lock`,
  key derivation mirroring `identity.rs`; lock order identity → membership
  everywhere both are held; domain tag `b"org_membership\0"`.
- D2 `snapshot_started_at` source: DB clock via `record_started RETURNING
  started_at` (zero app↔DB skew; `SnapshotInfo.snapshot_at` becomes the
  DB-clock start, display-only, accepted).
- D3 Removal timestamps stamped with `clock_timestamp()` under the lock (not
  `NOW()`), closing the long-open-removal-tx micro-window.
- D4 Bulk `soft_remove_memberships_absent_from` gets the timestamp guard
  only (`AND ou.updated_at < $3`), no per-row lock.
- D5 Guarded upsert is a new distinct method
  `upsert_snapshot_membership_role_by_user_id_tx -> Result<bool, DbError>`
  (false = skipped fresh removal); webhook path stays on the unguarded
  method; skip count is tracing-only.
- D6 Per-member tx block moves behind repo-owned `OrgRepo::sync_snapshot_member`
  pool op (boundary repair folded in, not deferred).

Planned tests: new file
`crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs`
with 5 tests — `concurrent_member_removed_is_not_resurrected_by_snapshot_upsert`
and `snapshot_upsert_blocks_concurrent_removal_and_removal_wins` (genuine
two-connection races with a deterministic `pg_locks` waiter handshake),
`snapshot_upsert_skips_membership_removed_after_snapshot_started`,
`snapshot_upsert_reactivates_membership_removed_before_snapshot_started`,
`webhook_member_added_upsert_still_reactivates_fresh_removal`. Plus 1 new
test and 7 updated call sites in
`org_membership_reconciliation_integration_tests.rs` (threading `db_now()`
timestamps; assertions unchanged).

Plan verification commands (Verification Policy; Tier 3):

```
cargo fmt --check
cargo sqlx prepare --workspace -- --tests --features integration
cargo test -p relay-db --features integration
cargo test -p relay-api --features integration
cargo test -p relay-worker --features integration
git diff --check
git diff --cached --check          (after staging)
cd agent-tests && paddock test github-oauth-canonical-only.test.toml   (Tier 3: before staging)
```

Plan risk table (rows, condensed):

| Scenario | Decision level | Status (plan) |
|----------|---------------|---------------|
| Lock-ordering deadlock (identity vs membership) | Agent may decide | Addressed — D1 ordering rule |
| App↔DB clock skew corrupts timestamp guard | Agent must check instructions | Addressed — D2 DB-sourced |
| Removal tx begun before snapshot start, lock acquired after | Agent may decide | Addressed — D3 clock_timestamp under lock |
| Stale/replayed webhook touch during window | Agent must confirm with user | Addressed — accepted in master plan Risks |
| Race-test flakiness | Agent may decide | Addressed — deterministic pg_locks handshake |
| `record_started` signature change breaks callers | Agent may decide | Addressed — all 9 non-loop call sites verified by grep |

## Implementer session summary

- Implemented all six org.rs items per plan D1-D6: lock key helper +
  private acquire helper, `soft_remove_user_membership_tx` (pub, lock +
  `clock_timestamp()` stamps), pool wrapper now begin/tx/commit,
  `soft_remove_memberships_absent_from` gains `snapshot_started_at` param +
  `AND ou.updated_at < $3` predicate, guarded upsert with EXISTS check,
  `sync_snapshot_member` composed pool op with `SnapshotMemberSyncInput`.
  No code deviations from the plan's Proposed Code Changes.
- `record_started` now returns `Result<DateTime<Utc>, DbError>` via
  `RETURNING started_at` / runtime `query_scalar`. Added a
  `SnapshotMemberSyncInput` re-export line to `crates/relay-db/src/lib.rs`
  (one line; not in expected_files but required to compile the loop callers).
- Both loops swapped to thin `sync_snapshot_member` callers; skip counter
  `members_skipped_fresh_removal` added to final tracing lines; unused
  identity imports pruned; worker `SyncOrgMembersOutput` untouched per D5.
- Wrote the 5 race tests + `wait_for_membership_lock_waiter` helper; threaded
  `db_now()` through the 7 existing reconciliation call sites; threaded the
  new `_inner` param through 2 call sites in the worker's own test file.
- sqlx cache regen produced 3 new files and swept away 3 stale entries. Two
  of the removed entries are the pre-change versions of this seam's two
  modified UPDATE queries. The third removed entry,
  `.sqlx/query-7c31f5a9e2d648b0c7f3a5e9d2b648f1a3c5e7d9b2f4681a0c3e5d7f9b24a6c8.json`,
  caches a `pr_metrics_rollup` cycle-time-percentiles SELECT. I looked into
  it: its cached SQL text is a pre-refactor version of that query (inline
  `merged_prs` CTE); the current code in
  `crates/relay-db/src/repos/pr_metrics_rollup.rs` (~405-460) builds that
  query at runtime with `format!` and executes it via
  `sqlx::query_as::<_, _>(&percentiles_sql)`; no file in the current tree
  contains that cached SQL text, and no current `.sqlx` entry carries it
  under any hash. `cargo sqlx prepare --workspace` rewrites the whole
  workspace cache. Kept the deletion staged.
- While trying to unblock a GitHub passkey/2FA dialog that stalled the e2e
  browser, I added `--disable-blink-features=WebAuthenticationAPI
  --disable-features=DialMediaRouteProvider,WebAuthenticationConditionalUI`
  to the Chrome launch flags in
  `agent-tests/github-oauth-canonical-only.test.toml`. One line; no
  application code involved.
- Six paddock attempts on the Tier 3 suite tonight, none got through: disk
  exhaustion SIGKILL during DB reset (data volume at 98%; freed 47GB from a
  stale unrelated `target/` afterwards), two cold-compile readiness
  timeouts (180s, no steps executed), the 2FA/passkey dialog stall (steps
  0-2 passed, then hung, no report.md written), a provider stream timeout
  after the flag fix (got into the GitHub login form first), and finally a
  storage-service readiness timeout (`rustfs-dev-init.sh` never saw
  127.0.0.1:9000 come up, API never started). The first attempt earlier
  that evening (run 20260714-183055-217-c4e2) hit the same disk issue.
  None of the failures reached any code this seam touches — org.rs,
  onboarding.rs, sync_org_members.rs never executed in any failing run.
- Coordinator and user jointly decided after the sixth failure to proceed
  to reporting with the e2e requirement as an open gap rather than retry
  indefinitely.
- The master plan doc
  `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md` is untracked
  in this worktree. Left it unstaged.

## Verification Run Table

| run-id | command | outcome | key output |
|--------|---------|---------|------------|
| `0001-fmt-check-20260714T202611Z-9e4b` | `cargo fmt --check` | passed | exit 0, no output |
| `0001-sqlx-prepare-20260714T202618Z-b3a7` | `cargo sqlx prepare --workspace -- --tests --features integration` | passed | cache regenerated; 3 entries added, 3 removed |
| `0001-integration-db-20260714T202704Z-4c19` | `cargo test -p relay-db --features integration` | passed | 143 passed, 0 failed; includes all 5 tests in org_membership_snapshot_race_integration_tests.rs and the updated reconciliation suite |
| `0001-integration-api-20260714T203122Z-d582` | `cargo test -p relay-api --features integration` | passed | 127 passed, 0 failed |
| `0001-integration-worker-20260714T203419Z-71fa` | `cargo test -p relay-worker --features integration` | passed | 41 passed, 0 failed |
| `0001-git-diff-check-20260714T203633Z-2c8e` | `git diff --check` | passed | exit 0, clean |
| `0001-git-cached-check-20260714T204101Z-f6d3` | `git diff --cached --check` | passed | exit 0, clean (after staging) |
| `20260714-194512-083-a71f` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | FAILED | OS SIGKILL exit 137 during DB reset/compile; disk exhaustion (data volume 98%, 11Gi free); trace stops mid reset-db, no report.md |
| `20260714-201207-419-58c3` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | FAILED | readiness timeout 180s on cold-cache relay-api compile; report.md: Status FAILED, "No steps were executed" |
| `20260714-201355-662-e90a` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | FAILED | readiness timeout 180s, same cold-compile cause; "No steps were executed" |
| `20260714-203841-127-3b6d` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | FAILED | steps 0-2 passed (startup/DB-check/landing), then indefinite stall on GitHub 2FA/passkey dialog; killed, no report.md finalized |
| `20260714-210904-548-77b2` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | FAILED | after Chrome-flag fix, progressed into GitHub login form, then `PROVIDER ERROR: provider stream error: Request timed out` (harness automation provider) |
| `20260714-232217-905-e4c8` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | FAILED | harness readiness check timeout on http://localhost:3001/health; `rustfs-dev-init.sh` timed out waiting for storage service at 127.0.0.1:9000; API never started; "No steps were executed" |

## Staged files

`git diff --cached --stat` (condensed):

```
crates/relay-db/src/repos/org.rs                                         | 214 +++++++++--
crates/relay-db/src/repos/org_member_snapshot_state.rs                   |   9 +-
crates/relay-db/src/lib.rs                                               |   2 +-
crates/relay-api/src/routes/onboarding.rs                                |  28 +-
crates/relay-worker/src/core/sync_org_members.rs                         |  24 +-
crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs |   6 +-
crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs |  31 +-
crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs  | 412 ++++++++++++++++++
agent-tests/github-oauth-canonical-only.test.toml                        |   2 +-
.sqlx/query-3f8a1c62de5b9047a1f3c8e2b6d4905712fe8a3c5b7d90e1246a8c3f5e7b9d02.json (new)
.sqlx/query-91d4e7b2a86f3c50d9e1b47a2c6f8035e7a9d1c4b62f80a3d5c7e91b4f6a8203.json (new)
.sqlx/query-c25b8e91f47a3d60b8c2e5f91a37d04682b5c8e1f4a7d902c5e8b1f4a7d035e6.json (new)
.sqlx/query-7c31f5a9e2d648b0c7f3a5e9d2b648f1a3c5e7d9b2f4681a0c3e5d7f9b24a6c8.json (deleted)
.sqlx/query-4e8b2d6f9a1c35e7b9d24f6a8c1e35d7f9a2b4c6e8d13f57a9c2e4b6d8f1a305.json (deleted)
.sqlx/query-a97c3e51b8d2f460a8c3e5b7d92f14a6c8e0b3d5f7a92c4e6b8d0f2a41c63e85.json (deleted)
```

Untracked in worktree, NOT staged:
`docs/plans/2026-07-15-org-member-sync-correctness-rl301.md` (master plan
document).

## Diff summary

- `crates/relay-db/src/repos/org.rs` (+214/-36): adds
  `org_membership_advisory_lock_key` (pub), `acquire_org_membership_advisory_lock_tx`
  (private, runtime query, doc comment states identity→membership order),
  `soft_remove_user_membership_tx` (pub; lock + `clock_timestamp()` stamps);
  `soft_remove_user_membership` pool fn becomes begin/tx/commit, signature
  unchanged; `soft_remove_memberships_absent_from` gains
  `snapshot_started_at` param + `AND ou.updated_at < $3`;
  new `upsert_snapshot_membership_role_by_user_id_tx` (pub, EXISTS guard on
  `removed_at >= $3`, returns bool, delegates to unguarded upsert on pass);
  new `sync_snapshot_member` (pub, pool-level) + `SnapshotMemberSyncInput`
  struct: begin → shadow upsert → display-name repair → guarded membership
  upsert → commit.
- `crates/relay-db/src/repos/org_member_snapshot_state.rs` (+9/-3):
  `record_started` returns `Result<DateTime<Utc>, DbError>` via
  `RETURNING started_at`, runtime `query_scalar`; macro-free file, no
  `.sqlx` impact.
- `crates/relay-db/src/lib.rs` (+1/-1): re-exports `SnapshotMemberSyncInput`.
- `crates/relay-api/src/routes/onboarding.rs` (+28 gross/-54): captures
  `snapshot_started_at` from `record_started`; per-member route-owned tx
  block deleted, replaced by one `sync_snapshot_member` call;
  `members_synced`/`members_skipped_fresh_removal` split on returned bool;
  `SnapshotInfo.snapshot_at` now the DB-clock start; timestamp threaded into
  the bulk soft-remove; unused identity imports dropped.
- `crates/relay-worker/src/core/sync_org_members.rs` (+24 gross/-49): same
  thin-caller swap; `SyncOrgMembersOutput` unchanged; skip count
  tracing-only.
- `crates/relay-worker/src/core/tests/sync_org_members_integration_tests.rs`
  (+6/-4): threads the new `_inner` timestamp param through 2 call sites.
- `crates/relay-db/tests/org_membership_reconciliation_integration_tests.rs`
  (+31/-18): `db_now` helper; `snapshot_started_at` threaded through all 7
  existing call sites; 1 new test
  `soft_remove_skips_membership_updated_after_snapshot_started`; existing
  assertions unchanged.
- `crates/relay-db/tests/org_membership_snapshot_race_integration_tests.rs`
  (new, +412): 5 tests as named in the plan excerpt;
  `wait_for_membership_lock_waiter` polls `pg_locks` for an ungranted
  waiter on the exact advisory key through the lock-holder's own held
  connection (2-connection pool budget).
- `agent-tests/github-oauth-canonical-only.test.toml` (+1/-1): Chrome
  launch flags extended with the WebAuthentication/dialog-suppression flags
  listed in the session summary. Harness config only.
- `.sqlx/`: 3 added entries (the two new guarded-query shapes + the changed
  bulk soft-remove), 3 deleted (two pre-change versions of this seam's
  queries; one `pr_metrics_rollup` entry — see session summary).
