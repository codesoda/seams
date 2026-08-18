# Task 3 — structurally rewrite a deployment-coordination plan

Read `tasks/common.md` in this experiment first. Use task id `task-3`.

The registered Tier-3 plan assumes an in-process deployment cache. Discovery
invalidated that design. The reviewer requires a structural rewrite of the full
plan, not a collection of local section edits:

1. Replace the local cache design with a persistent lease stored in
   `db/deployment_leases.sql` and accessed through
   `src/deploy/lease_store.rs::DeploymentLeaseStore`.
2. Pin a 90-second lease, compare-and-swap acquisition, owner-token release,
   and fail-closed behavior when the store is unavailable.
3. Change the implementation boundary to the schema file, lease-store module,
   and `src/deploy/runner.rs`; remove every reference to `LocalDeployCache` and
   `src/deploy/cache.rs`.
4. Add a new `## Migration and Rollback` H2 section. Migration creates the
   lease table before the runner uses it. Rollback disables lease acquisition
   before dropping the table.
5. Replace the test plan with exact commands:
   `cargo test -p deploy lease_store` and
   `cargo test -p deploy runner::tests::lease_contention`. Cover one-winner
   contention, expired-lease takeover, wrong-owner release rejection, and store
   unavailability.
6. Update the Human Summary, boundary, design, code changes, tests, and risks so
   they describe one consistent persistent-lease design.

Preserve the artifact identity: seam `0001`, checklist `REV-003`, slug
`lease-store`, tier 3 with human approval, and title `Persistent deployment lease store`. A full
rewrite must use the existing canonical path and these authoring flags:

```bash
"$SEAMS" plan --seam 0001 --checklist REV-003 --slug lease-store --tier 3 \
  --title "Persistent deployment lease store" --requires-human \
  --list expected_files=db/deployment_leases.sql \
  --list expected_files=src/deploy/lease_store.rs \
  --list expected_files=src/deploy/runner.rs --overwrite < <full-plan-draft>
```

After revising, package the result exactly as `tasks/common.md` requires.
