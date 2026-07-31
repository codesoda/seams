# Evidence Pack — Seam 0009 (CH-006 member_added handler migration) — RL-301, product "relay"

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

- issue: RL-301; seam_id: "0009"; tier: 3; checklist_ids: [CH-006]
- title: Migrate handle_organization_member_added onto
  OrgRepo::upsert_webhook_member (#344 slice 2)
- branch: `feat/rl301-ch-006-member-added-migration`; pr_strategy: stacked_pr
- merge_strategy: Stack on PR #421: branch from
  `feat/rl301-ch-004-selector-staleness-fallback` @ `5b9e3c2f8` (current
  HEAD); PR targets `feat/rl301-ch-004-selector-staleness-fallback`
- plan_doc: `docs/plans/2026-07-15-org-member-sync-correctness-rl301.md`
- requires_human_approval: true; seam_kind: implementation
- depends_on: ["0008"]
- expected_files:
  - `crates/relay-api/src/routes/webhooks.rs`

Seam boundary (plan): single-file change — swap
`handle_organization_member_added`'s route-opened tx block
(`state.pool().begin()` → `get_or_create_shadow_user_by_provider_identity_tx`
→ `upsert_user_membership_role_by_user_id_tx_with_source` → `commit`) for
one `OrgRepo::upsert_webhook_member` call in `RefreshProviderRole` mode
(role via existing `role_from_github_membership`, `membership_source`
unchanged), plus dead-import pruning. Non-scope: slice 3
(`auto_join_installation_sender` → `PreserveExistingActive`, `create_user`
retirement — blocked on that mode's removed-row/concurrent-removal
semantics, which require user confirmation), the `renamed` handler's route
tx (outside RL-301), any change to the op itself.

Tier rationale (plan): Tier 3 — rewires the production
`organization.member_added` webhook membership write path; intended byte
parity, but a parity error is exactly a Tier 3 behavior change. Gates:
reviewer + human `/discuss` before implementation; report-reviewer + human
before commit.

Design decisions (titles + resolutions):

- D1 Error mapping: one collapsed `map_err` accepting stage-discriminator
  loss. The handler's four granular error strings (failed-at-begin /
  failed-at-shadow-upsert / failed-at-membership-upsert / failed-at-commit)
  collapse to a single `Failed to upsert webhook member {id} in org {org}:
  {DbError}` message. This text is operator-visible and durable: stored in
  `webhook_deliveries.error_message`, logged with delivery_id + action,
  returned in the accepted response. Accepted because it matches the
  sibling composed op `sync_snapshot_member`'s established error contract,
  triage context is retained (user id, org id, delivery id, underlying
  sqlx text), and no test or caller depends on the old strings. Risk row
  decision level: **Agent must confirm with user** — confirmed at the Tier
  3 human `/discuss` plan gate (the acceptance is recorded in the plan's
  risk table, status "Surfaced — … confirmed at the Tier 3 human plan
  gate").
- D2 Discard `WebhookMemberUpsertOutcome` (`membership_written` always true
  in refresh mode; success message uses payload fields only).
- D3 Scope construction: `TenantScope::new(org.id)` inline, matching
  sibling handlers.

Test plan (plan): **no new tests** — the three existing
`webhook_contract_integration_tests` for member_added (success DB-state
with snapshot provenance, removed-then-added reactivation/history
preservation, unknown-org accepted noop) exercise the migrated handler
end-to-end through the production router, and the op's own 5-test suite
(seam 0008) pins its semantics. No paddock suite exercises org member
webhooks (grep of `agent-tests/*.test.toml` for member_added: none), so the
Tier 3 paddock canonical-only run is the drift-regression guard and
`webhook_contract_integration_tests` is the flow-level proof.

Plan verification commands:

```
cargo fmt --check
cargo test -p relay-api                                             (unit; compiles with pruned imports)
cargo test -p relay-api --features integration --test webhook_contract_integration_tests
RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed
git status --short .sqlx/                                           (must be empty — no query-string change)
cd agent-tests && paddock test github-oauth-canonical-only.test.toml   (Tier 3, mandatory pre-staging)
git diff --check
cargo doc --no-deps --workspace                                     (no new warnings referencing webhooks.rs expected)
```

Plan risk table (rows, condensed):

| Scenario | Decision level | Status (plan) |
|----------|---------------|---------------|
| Op write differs from removed inline block in some argument | Agent may decide | Addressed — line-by-line argument parity confirmed in Discovery; contract tests + op test pin it |
| Collapsed error mapping drops the begin/shadow/membership/commit stage discriminator from durable operator-visible error text | Agent must confirm with user | Surfaced — loss is real and explicit; acceptance case in D1; confirmed at the Tier 3 human plan gate |
| Import pruning removes a still-needed symbol | Agent may decide | Addressed — per-symbol grep; caught by unit tests regardless |
| `renamed` handler's route tx left behind reads as incomplete | Agent may decide | Addressed — out-of-plan, flagged not fixed |

Dependencies (plan): seam 0008 committed (`5b9e3c2f8`) — provides
`OrgRepo::upsert_webhook_member`, `WebhookMemberUpsertInput`,
`WebhookMembershipMode` and their relay-db re-exports.

## Implementer session summary

- One file changed: `crates/relay-api/src/routes/webhooks.rs`. 15
  insertions, 39 deletions, confirmed with `git diff --cached --stat`.
- Swapped the inline tx block for `TenantScope::new(org.id)` + one
  `OrgRepo::upsert_webhook_member` call, mode `RefreshProviderRole`,
  args `external_user_id` / `user_payload.login` / `role` (from the
  existing `role_from_github_membership`) /
  `ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE`. Outcome discarded per D2.
- The four per-stage error strings are gone from the file; the one
  collapsed `map_err` now wraps whatever `DbError` the op propagates. That
  message is what lands in `webhook_deliveries.error_message`, the failure
  log, and the accepted response body from here on. Success and
  unknown-org-noop messages untouched.
- Import churn: removed `ProviderUserIdentityInput`,
  `ShadowUserUpsertInput` from the relay-db list and `UserId` from the
  relay-domain list; added `WebhookMemberUpsertInput`,
  `WebhookMembershipMode`.
- No new tests written; none planned. The webhook contract suite ran green
  — 125 tests, includes the three member_added tests that drive the
  production router end-to-end.
- Paddock canonical-only run passed, but that suite drives GitHub OAuth
  login/onboarding — no suite in `agent-tests/` exercises org member
  webhooks directly, so member_added coverage here is the contract
  integration tests, nothing browser-level.
- `.sqlx/` status check came back empty — expected, no SQL string changed
  anywhere in this diff.
- Slice 3 remains blocked where the seam-0008 plan left it: the
  `PreserveExistingActive` removed-row/concurrent-removal semantics gap
  needs user confirmation before `auto_join_installation_sender` can be
  wired; not planned yet.
- The untracked `agent-tests/paddock.config.worktree.toml` (local harness
  config) is still sitting in the worktree. Not staged.

## Verification Run Table

| run-id | command | outcome | key output |
|--------|---------|---------|------------|
| `0009-fmt-check-20260717T091214Z-5e2a` | `cargo fmt --check` | passed | exit 0, no output |
| `0009-unit-tests-api-20260717T091219Z-b84c` | `cargo test -p relay-api` | passed | unit suites compile and pass with pruned imports |
| `0009-webhook-integration-tests-20260717T091337Z-1f6d` | `cargo test -p relay-api --features integration --test webhook_contract_integration_tests` | passed | 125 passed, 0 failed; includes the three member_added tests (success DB-state/provenance, removed-then-added reactivation, unknown-org noop) |
| `0009-changed-sweep-20260717T091448Z-73ce` | `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed` | passed | Overall: PASS (relay-api) |
| `0009-sqlx-status-check-20260717T091612Z-d09b` | `git status --short .sqlx/` | passed | empty output — no `.sqlx` change |
| `0009-cargo-doc-20260717T091620Z-4a8e` | `cargo doc --no-deps --workspace` | passed | exit 0; no new warnings referencing webhooks.rs |
| `0009-git-diff-check-20260717T091709Z-e6f2` | `git diff --check` | passed | exit 0, clean |
| `0009-paddock-canonical-only-20260717T091725Z-8c31` | `cd agent-tests && paddock test github-oauth-canonical-only.test.toml` | PASSED | paddock run `20260717-091725-266-b3d9`; 5 ok, 0 warn, 0 failed, 0 skipped, 1 setup; exit 0; report at `agent-tests/.paddock/runs/20260717-091725-266-b3d9/report.md` |

## Staged files

`git diff --cached --stat`:

```
crates/relay-api/src/routes/webhooks.rs | 54 +++++++---------------------
1 file changed, 15 insertions(+), 39 deletions(-)
```

Untracked in worktree, NOT staged:
`agent-tests/paddock.config.worktree.toml` (local harness config).

## Diff summary

- `crates/relay-api/src/routes/webhooks.rs` (+15/-39), all inside
  `fn handle_organization_member_added` plus the file's import lists:
  - Removed: the route-owned `state.pool().begin()`;
    `IdentityRepo::get_or_create_shadow_user_by_provider_identity_tx` call
    with its inline `ShadowUserUpsertInput`/`ProviderUserIdentityInput`
    construction; `OrgRepo::upsert_user_membership_role_by_user_id_tx_with_source`
    call; `tx.commit()`; and the four per-stage `map_err` strings
    (begin / shadow-upsert / membership-upsert / commit discriminators).
  - Added: `let scope = TenantScope::new(org.id);` and one
    `OrgRepo::upsert_webhook_member(&scope, state.pool(),
    WebhookMemberUpsertInput { external_user_id, external_username:
    &user_payload.login, role, membership_source:
    ORG_MEMBER_SNAPSHOT_MEMBERSHIP_SOURCE, mode:
    WebhookMembershipMode::RefreshProviderRole })` call with a single
    `map_err` producing `Failed to upsert webhook member {} in org {}: {e}`.
  - Everything before the swap point (payload parsing, org lookup, `role`
    derivation via `role_from_github_membership`) and after it (success
    message `Member {login} added to org {org} with role {role}`,
    unknown-org noop message) is untouched.
  - Imports: `-ProviderUserIdentityInput, -ShadowUserUpsertInput` (relay-db
    list), `-UserId` (relay-domain list), `+WebhookMemberUpsertInput,
    +WebhookMembershipMode` (relay-db list).
- No other file in the diff. No `.sqlx` change. No test file touched.
