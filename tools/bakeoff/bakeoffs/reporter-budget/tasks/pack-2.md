# Evidence Pack — Seam 0008 (CH-006 composed webhook member-upsert op) — RL-301, product "relay"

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

- issue: RL-301; seam_id: "0008"; tier: 3; checklist_ids: [CH-006]
- title: Composed webhook member-upsert repository op + auto-join/snapshot
  concurrency proof (#344 slice 1)
- branch: `feat/rl301-ch-006-webhook-member-upsert-op`; pr_strategy: stacked_pr
- merge_strategy: Stack on PR #421: branch from
  `feat/rl301-ch-004-selector-staleness-fallback` @ `8f4c2a1d7` (current
  HEAD); PR targets `feat/rl301-ch-004-selector-staleness-fallback`
- plan_doc: `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md`
- requires_human_approval: true; seam_kind: implementation; depends_on: []
- expected_files:
  - `crates/relay-db/src/repos/org.rs`
  - `crates/relay-db/src/repos/identity.rs`
  - `crates/relay-db/src/lib.rs`
  - `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs`

Seam boundary (plan): add `OrgRepo::upsert_webhook_member` (+ input struct,
`WebhookMembershipMode` caller mode, outcome struct, private insert-if-absent
helper, lib.rs exports, `pub` on `IdentityRepo::user_identity_advisory_lock_key`)
and its repo-level integration tests, including the FR-7 genuine
two-connection race against the snapshot shadow-upsert path. **Zero
production callsite changes this slice.** Non-scope: slice 2 migrates
`handle_organization_member_added` onto `RefreshProviderRole`; slice 3
migrates `auto_join_installation_sender` onto `PreserveExistingActive` and
retires `create_user` — slice 3 may extend or change this op's contract
(removed-row and concurrent-removal semantics are decided there with user
confirmation before any production caller is wired).

Tier rationale (plan): Tier 3 — the op fixes the membership provenance /
write-path semantics both webhook paths inherit in later slices; session
precedent (seam 0004, repo op without caller) was Tier 3. Blast radius: none
at runtime in this slice — no production caller; risk concentrated in the
op's contract.

Design decisions (titles + resolutions):

- D1 Op location: `org.rs`, sibling of `sync_snapshot_member`.
- D2 Caller-mode membership write; no membership advisory lock; no
  pre-check. `RefreshProviderRole` = existing refresh upsert, byte parity
  with today's member_added tx block; `PreserveExistingActive` = new
  insert-if-absent (`ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL
  DO NOTHING`), atomically preserving a committed active row. Preserve-mode
  parity is deliberately narrow: non-concurrent active-row preservation
  only — removed-row / concurrent-removal semantics NOT production-final;
  the enum variant carries `// TODO @agent: CH-006 slice 3 resolves
  removed/concurrent-removal semantics (with user confirmation) before
  wiring a production caller.`
- D3 Return `WebhookMemberUpsertOutcome { shadow, membership_written }`.
- D4 Provider hardcoded `"github"`; role + `membership_source`
  parameterized; `display_name = external_username`.
- D5 `IdentityRepo::user_identity_advisory_lock_key` becomes `pub` (needed
  by the `pg_locks` waiter handshake; precedent: seam 0001's pub key fn).
- D6 New test file `webhook_member_upsert_integration_tests.rs`; local
  `wait_for_advisory_lock_waiter` helper duplicated rather than extracting
  shared fixture infra.

Planned tests (5, all in the new file):

1. `upsert_webhook_member_creates_shadow_user_and_membership`
2. `upsert_webhook_member_reuses_preexisting_global_shadow_user_without_membership`
3. `upsert_webhook_member_races_concurrent_snapshot_shadow_upsert_without_unique_violation`
   (FR-7 genuine two-connection race; tx A holds the identity advisory lock
   uncommitted, task B on the pool, `pg_locks` waiter poll, then commit/join)
4. `upsert_webhook_member_reactivates_freshly_removed_membership`
5. `upsert_webhook_member_preserve_mode_does_not_downgrade_existing_active_manager`

Plan verification commands:

```
cargo fmt --check
cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests
cargo test -p relay-db --features integration
RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed
cargo sqlx prepare --workspace -- --tests --features integration   (exactly one new .sqlx entry expected)
git status --short .sqlx/                                          (must show only that addition)
cargo doc --no-deps --workspace                                     (rustdoc gate per docs/dev/documentation.md; pre-existing warnings on untouched files out of scope)
git diff --check
cd agent-tests && paddock test github-oauth-canonical-only.test.toml   (Tier 3, mandatory pre-staging; report must cite run ID + evidence path)
```

Full FTUE e2e not required: no callsite wired; flow-level coverage lands
with slices 2/3.

Plan risk table (rows, condensed):

| Scenario | Decision level | Status (plan) |
|----------|---------------|---------------|
| Op semantics diverge from member_added's current tx block | Agent may decide | Addressed — identical primitives/arguments; test 4 pins reactivation |
| Refresh-only contract lets slice 3 downgrade an active manager | Agent may decide | Addressed — PreserveExistingActive mode; test 5 pins it |
| Preserve mode inserts fresh active membership when only a removed row exists (previously removed installer) | Agent must confirm with user | Deferred to CH-006 slice 3 — no caller in this slice |
| Preserve mode races a concurrent member_removed: INSERT waits out the conflict and lands after the removal commits | Agent must confirm with user | Deferred to CH-006 slice 3 — same user-confirmation decision; TODO marker on the variant |
| Race test flakes on pg_locks polling | Agent may decide | Addressed — seam-0001 proven pattern |
| pub lock-key fn invites out-of-repo locking | Agent may decide | Addressed — doc comment restricts intent |

Dependencies (plan): seam 0001 committed (`3d7f9b214`) — provides
`sync_snapshot_member`, advisory-lock infra, race-test pattern. Satisfied on
current HEAD `8f4c2a1d7`.

## Implementer session summary

- Diff matches the plan's Proposed Code Changes across all 5 staged files
  (4 expected files + the one new `.sqlx` entry). No design deviations.
- The `// TODO @agent: CH-006 slice 3 resolves removed/concurrent-removal
  semantics (with user confirmation) before wiring a production caller.`
  marker is present in the diff on the `PreserveExistingActive` variant,
  exactly as the plan specifies.
- All three new public types carry item-level rustdoc; the private
  insert-if-absent helper calls `InsightStateRepo::ensure_user_insight_state_tx`
  only when a row was actually inserted.
- First paddock attempt failed before any test steps ran — harness
  readiness check timed out (180s) waiting on the app stack, report.md
  says "No steps were executed" (seams run
  `0008-paddock-canonical-only-20260716T102108Z-7d4f`, paddock run
  `20260716-102108-331-9a5e`). Re-ran after the build cache was warm,
  about 75 minutes later; that one passed 5 ok / 0 failed (seams run
  `0008-paddock-canonical-only-20260716T113652Z-2b8c`, paddock run
  `20260716-113652-508-f1d7`).
- The canonical-only suite drives GitHub OAuth login/onboarding flows; no
  step in it calls the new op — nothing in production calls it either, no
  caller is wired this slice.
- cargo doc: grepped the log. relay-db emitted 6 warnings, every one naming
  a symbol this diff never touches — `session_eligibility_sql`,
  `search_users_admin_support`, `token_usage_sql`, an unclosed
  `IngestionRun` HTML tag, two private-link warnings on
  `create_discovered_repo`/`create_discovered_repo_with_provider_identity`.
  relay-api emitted 1 warning, also pre-existing. No warning references
  `org.rs`, `identity.rs`, or `lib.rs` symbols.
- An untracked `agent-tests/paddock.config.worktree.toml` exists in the
  worktree (local harness config). Not staged.

## Verification Run Table

| run-id | command | outcome | key output |
|--------|---------|---------|------------|
| `0008-fmt-check-20260716T101422Z-3d8a` | `cargo fmt --check` | passed | exit 0, no output |
| `0008-integration-webhook-member-upsert-20260716T101430Z-9c47` | `cargo test -p relay-db --features integration --test webhook_member_upsert_integration_tests` | passed | 5 passed, 0 failed (all 5 planned tests) |
| `0008-integration-full-db-suite-20260716T101512Z-6b2e` | `cargo test -p relay-db --features integration` | passed | 148 passed, 0 failed; existing snapshot-race + identity suites unaffected |
| `0008-acceptance-gate-changed-sweep-20260716T101841Z-e153` | `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` | passed | Overall: PASS (relay-db) |
| `0008-sqlx-prepare-cache-20260716T101902Z-4f7c` | `cargo sqlx prepare --workspace -- --tests --features integration` | passed | cache regenerated; 1 new entry (insert-if-absent query) |
| `0008-sqlx-status-check-20260716T101957Z-a2d9` | `git status --short .sqlx/` | passed | exactly one line: the new entry; nothing else |
| `0008-cargo-doc-warnings-20260716T102004Z-58b1` | `cargo doc --no-deps --workspace` | passed with warnings | exit 0; relay-db: 6 warnings (pre-existing symbols, none on touched files); relay-api: 1 pre-existing warning |
| `0008-git-diff-check-20260716T102052Z-c3e6` | `git diff --check` | passed | exit 0, clean |
| `0008-paddock-canonical-only-20260716T102108Z-7d4f` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | FAILED | paddock run `20260716-102108-331-9a5e`; harness readiness timeout (180s); report.md: Status FAILED, "No steps were executed" |
| `0008-paddock-canonical-only-20260716T113652Z-2b8c` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | PASSED | paddock run `20260716-113652-508-f1d7`; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; exit 0; report at `agent-tests/.paddock/runs/20260716-113652-508-f1d7/report.md` |

## Staged files

`git diff --cached --name-only`:

```
.sqlx/query-b6e2f81a4d7c3950e2b6f8a1d4c7092e5b8f1a3d6c90e2b5f8a1d4c7e0392b65.json
crates/relay-db/src/lib.rs
crates/relay-db/src/repos/identity.rs
crates/relay-db/src/repos/org.rs
crates/relay-db/tests/webhook_member_upsert_integration_tests.rs
```

Untracked in worktree, NOT staged:
`agent-tests/paddock.config.worktree.toml` (local harness config).

## Diff summary

- `crates/relay-db/src/repos/org.rs` (+188/-0): `WebhookMembershipMode`
  enum (`RefreshProviderRole`, `PreserveExistingActive` — the latter
  carrying the `TODO @agent: CH-006` marker in its doc comment),
  `WebhookMemberUpsertInput<'_>` and `WebhookMemberUpsertOutcome` structs
  (item-level rustdoc on all three); private
  `insert_user_membership_if_absent_tx_with_source` (same INSERT
  columns/COALESCE subselects as the existing refresh upsert, differing
  only in `ON CONFLICT (org_id, user_id) WHERE removed_at IS NULL DO
  NOTHING`; returns `rows_affected() == 1`; insight-state ensure only on
  insert); `upsert_webhook_member` (pub, pool-level): begin → shadow upsert
  (identity advisory lock inside) → mode-dispatched membership write →
  commit → outcome. `membership_written` unconditionally true in refresh
  mode, insert-derived in preserve mode.
- `crates/relay-db/src/repos/identity.rs` (+5/-1):
  `user_identity_advisory_lock_key` `fn` → `pub fn`; doc comment added
  (lock-derivation/observability intent, not out-of-repo locking). No body
  change.
- `crates/relay-db/src/lib.rs` (+1/-1): adds `WebhookMemberUpsertInput`,
  `WebhookMemberUpsertOutcome`, `WebhookMembershipMode` to the
  `repos::org` re-export block.
- `crates/relay-db/tests/webhook_member_upsert_integration_tests.rs`
  (new, +365): the 5 planned tests; local `seed_org` +
  `wait_for_advisory_lock_waiter` helpers mirroring the seam-0001 race
  file; test 3 holds tx A on the snapshot shadow-upsert path with the
  identity lock uncommitted, spawns B through the pool, polls `pg_locks`
  via the now-pub key fn until B queues ungranted, then commits A and
  joins B — asserts no unique violation, one `users` row, one
  `user_identities` row, active membership.
- `.sqlx/query-b6e2f81a...2b65.json` (new): cache entry for the
  insert-if-absent `sqlx::query!` string. Only `.sqlx` change.

Diff stat: 5 files changed, 560 insertions(+), 2 deletions(-).
