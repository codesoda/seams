---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "Cloudflare preflight decision gate for relayhq.io"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** because the seam executes an operator procedure against the live production zone with the production provider credential, and the only gate that precedes that execution is the Tier 3 plan gate."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "feat/rl412-ch004-cloudflare-preflight-gate"
pr_strategy: "independent seam PRs to main"
seam_pr_shape: "independent_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main; base PR #455 is merged"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "OQ-1 is seam-blocking and Locked Decision 5 requires the CH-004 preflight to be a completed decision gate before strict-mode mechanics are chosen. This seam builds the read-only inventory procedure, runs it once against zone relayhq.io, and writes the durable rollback baseline and create-vs-import decision record that seam 0005 is planned from."
summary: "Capture the zone's proxied-record, SSL-mode, page-rule, and entry-point-ruleset baseline read-only, then record the create-vs-import decision and the prod token's write-permission verdict."
key_points:
  - "A 404 from the phase entry-point read is not evidence of absence; the gate is three-valued and fails closed to INDETERMINATE."
  - "Read-only discipline is enforced by one reviewed script plus an offline self-test that shims curl, aws, and terraform — not by operator care."
  - "Committed evidence redacts proxied-record origin content and the token id; every other id in it is already published in docs/runbooks/cloudflare.md."
depends_on: ["0003"]
expected_files:
  - scripts/cloudflare-preflight-inventory.sh
  - scripts/cloudflare-preflight-inventory-test.sh
  - docs/evidence/RL-412/0004/
  - docs/decisions/RL-412-CH-004-preflight-gate.md
  - docs/runbooks/cloudflare.md
risk_flags:
  - prod-cloudflare-token-secret-handling
  - live-prod-zone-inspection
  - read-only-discipline-enforced-by-procedure-not-by-tooling
  - accidental-mutation-would-be-outage-level
  - single-entry-point-ruleset-clobber-risk-downstream
  - decision-gate-output-binds-a-later-tier-3-seam
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-31"
---

# Seam Plan: 0004 - Cloudflare preflight decision gate for relayhq.io

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

This seam takes a complete read-only picture of the production Cloudflare zone — which records are proxied, what the zone's SSL mode is, every page rule, and whether the zone already has a configuration-settings entry-point ruleset — and writes that picture down as a rollback baseline. On that evidence it locks one decision: whether the later strict-SSL work creates a new ruleset or imports and preserves the existing one. It also tests what the production Cloudflare token is permitted to do, without changing anything.

Why now: Locked Decision 5 requires this preflight to be a completed decision gate before the strict-mode mechanics are chosen, and OQ-1 is seam-blocking, so seam 0005 cannot be planned until this evidence exists.

What changes observably: nothing. No Cloudflare object is created, updated, or deleted, no Terraform runs, and no traffic behavior changes. The only shipped artifacts are a script, its offline self-test, and documentation.

**Tier 3.** The risky action is not a change to stored data — it is the execution of live HTTP requests against production zone `8b31c6f0d9a24e7f5c08b2ad61e97f43` authenticated with the production provider credential `PROD_CLOUDFLARE_API_TOKEN`. The Proposed Code Changes entry carrying it is `scripts/cloudflare-preflight-inventory.sh`, specifically its `capture_all` read sequence. Blast radius if the read-only invariant fails: a mutating call against the production zone is an outage-level event, because the zone fronts `app`, `api`, `metrics`, `staging`, and `downloads.relayhq.io`. Out of scope: any `infra/**` change, any Terraform run, any SSL-mode change, and the ruleset import itself.

## Discovery Summary

- `GET /zones/{zone_id}/pagerules` takes a `status` filter that defaults to a single status value. One unfiltered read therefore returns page rules of one status only, so a single call cannot satisfy the scope's "complete existing page-rule surface".
- Page rules take precedence over configuration rules and legacy page rules support an SSL setting action. A page rule with an SSL action would outrank whatever seam 0005 builds, in either status.
- `GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint` returns 404 both for a missing entry-point ruleset and for some authorization failures, and Cloudflare's published schema documents only a generic 4XX. A bare 404 is therefore not evidence that the ruleset is absent.
- Terraform manages every rule of a ruleset it declares, and a rule omitted from configuration is deleted on apply. A zone holds at most one entry-point ruleset per phase. Those two facts are the clobber mechanism the gate exists to prevent.
- `docs/runbooks/cloudflare.md:51-65` states the GitHub environment secrets are the provider authentication for the apply and the AWS copies are not. The AWS copy at `relayhq-prod/cloudflare-api-token` was created with a single-space placeholder and the runbook does not record whether it has been synchronized since. Testing the AWS copy would test a credential that is possibly a placeholder and definitely not the one the apply uses.
- `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups` are tagged `API Tokens Read`, a user-scoped permission, and a zone-scoped token carries no user-scoped permissions. For a correctly scoped prod token, policy introspection is expected to fail and its failure carries no information about `Config Settings Write`.
- `scripts/affected.mjs:119-136` routes any changed file under `infra/` into both `deploy-web` and `infra`, and a `deploy-web` reason on a merge to `main` triggers the staging deploy workflow including apply. This seam therefore touches no path under `infra/`.
- `scripts/affected.mjs:150-165` matches specific root markdown files only and nothing under `docs/**`; the only `scripts/` paths appearing anywhere in `affected.mjs` are `scripts/deploy-*.sh`. Every file this seam adds is CI-inert, and no job in `.github/`, `package.json`, or `affected.mjs` references `*-test.sh`.
- `curl` reads `~/.curlrc` on startup unless `-q` is the first command-line option, and a curlrc can inject URLs, methods, request bodies, and redirects. An operator's stray curlrc can turn an intended GET into a mutating call.
- `docs/runbooks/cloudflare.md` documents `POST /zones/{zone_id}/purge_cache` for incident response in the same file an operator opens for this work. A copy-paste error from that section is a live incident.
- `aws sts get-caller-identity` on this checkout returns `arn:aws:iam::731408225964:user/admin`, the prod account. Any stray `aws` invocation in the procedure runs as prod admin.
- An untracked root-level `preflight.sh` exists and is not ignored, so `git add -A` or `git add .` would stage it. `.gitignore:7` ignores `.seams/`, so anything under `.seams/` is not durable across a fresh checkout.
- `docs/runbooks/cloudflare.md` already publishes the zone ID, the account ID, and all five DNS record IDs. Redacting those same ids from new evidence in the same repo would add no protection.

## Seam Boundary

- **Smallest slice now**: two commits. `c1` adds a read-only Cloudflare inventory script and its offline self-test. `c2` adds the single captured evidence set for zone `relayhq.io`, the durable decision record, and a pointer to both from `docs/runbooks/cloudflare.md`.
- **Checklist coverage**: CH-004, preflight portion only.
- **Explicit non-scope**: the hostname-scoped configuration rule, its `cloudflare_ruleset` Terraform, its tfvars gate, and its prod apply; any `terraform apply` or plan-file authorization gate; the `terraform import` of the existing entry-point ruleset into state; any zone-wide SSL mode change; making `downloads.relayhq.io` strict-valid; CH-005, CH-006, and the remainder of the CH-007 runbook sweep; rotating, re-scoping, or creating any Cloudflare API token; the untracked root-level `preflight.sh`, which is not seam-owned and is neither staged, modified, nor deleted here.
- **Why this is not smaller**: the script and the evidence could in principle be separate seams, but the script has no reviewable value until it has produced the baseline that the decision record is written from, and the decision record cannot exist without the script that was reviewed before it ran. They are split into two commit slots rather than two seams so that a single review covers the procedure and the evidence it produced. Splitting the capture from the decision record is not possible either: the three-valued verdict is derived from the capture in the same run.

## Tier Rationale and Gates

- **Tier evidence**: the diff matches the Tier 1 category — one shell script, one offline self-test, and documentation. The seam is nonetheless Tier 3 under the **Approval Tiers** default, because the tier classifies the seam's risk and not only its diff. The scope's provisional Tier 2 rests on Locked Decision 7's carve-out for a seam that "verifiably changes no live behavior". That carve-out does not hold here in the form it needs to hold: the act that could change live behavior is the execution of the procedure against the production zone, and that act leaves no trace in the diff a report reviewer inspects. A Tier 2 report gate would review a documentation diff after the production interaction had already happened. Tier 3's plan gate is the only gate in the process that occurs before the first request reaches the zone, and the `prod-cloudflare-token-secret-handling` flag is a secrets-domain flag that floors routing at Tier 3 regardless of the declared tier.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before implementation begins, and that approval covers the declared two-slot list. Reviewer approval of the report plus a `/discuss` human approval before the final commit and any push or PR. The `c1` slot commit is a local-only work product sanctioned by the approved slot list; nothing is published before the report gate.
- **Risk alignment**: the matrix below is dominated by two scenarios whose consequence is outage-level — a mutating call reaching the zone, and a false ABSENT verdict that lets seam 0005 clobber a live entry-point ruleset. Both are mitigated by contracts fixed in this plan rather than by operator discipline. The tier is not high because independent concerns were bundled: every element of this seam serves the one decision gate.

## Design Decisions

### D1 — Final tier is 3, not the scope's provisional 2

- **Options considered**: (a) Tier 2 as scoped, arguing the diff changes no live behavior; (b) Tier 3.
- **Approach chosen**: Tier 3, with `requires_human_approval: true`.
- **Rationale**: Locked Decision 7 permits a Tier 2 argument only when the seam "verifiably changes no live behavior". The read-only property of this seam is a property of a procedure that runs during implementation, not a property of the diff, so it is not verifiable at the report gate — by then the requests have been sent. Option (a) places the only human gate after the irreversible act. Tier 2 also does not match the secrets-domain routing floor implied by `prod-cloudflare-token-secret-handling`.

### D2 — The procedure is one committed script plus an offline self-test, not inline runbook commands

- **Options considered**: (a) inline `curl` commands in a runbook section the operator pastes; (b) extend the untracked root `preflight.sh`; (c) a new committed script under `scripts/` with an offline self-test.
- **Approach chosen**: (c) — `scripts/cloudflare-preflight-inventory.sh` plus `scripts/cloudflare-preflight-inventory-test.sh`.
- **Rationale**: the `read-only-discipline-enforced-by-procedure-not-by-tooling` risk flag is only retired by converting the discipline into something executable. Option (a) re-opens every invariant on every invocation: `-q` must be the first `curl` option or `~/.curlrc` can inject a method or a body, and `docs/runbooks/cloudflare.md` documents `POST /zones/{zone_id}/purge_cache` a few sections away from where the operator would be reading. Option (b) is forbidden by the scope, which names the untracked `preflight.sh` as not seam-owned. Option (c) makes the invariants assertable offline before any request is sent, following the existing `scripts/kill-ports-test.sh` pattern of shimming binaries into a `fake_bin` directory prepended to `PATH` and asserting exit codes and output with no live dependency.
- **Placement**: `scripts/` is chosen over `infra/` and over the repo root. Any path under `infra/` routes to `deploy-web` and `infra` in `scripts/affected.mjs:119-136` and would trigger the staging deploy on merge. Only `scripts/deploy-*.sh` appears in `affected.mjs`, so a `scripts/cloudflare-preflight-*.sh` name matches no CI reason, and the `-test.sh` suffix is referenced by no job.

### D3 — Two commit slots, so the script that touches production is frozen before it does

- **Options considered**: (a) one commit containing script and evidence together; (b) two slots, script first.
- **Approach chosen**: (b), `commit_slots: 2`.
- **Rationale**: with (a) the script text is mutable while it is being run against the production zone, and nothing binds the captured evidence to a reviewed procedure. With (b) the `c1` commit fixes the script content, the run records the `c1` SHA into its manifest, and a reviewer can confirm that the exact reviewed text produced the exact committed evidence. The cost is one extra recorded slot.

### D4 — The entry-point outcome is three-valued and ABSENT requires a positive read-proof

- **Options considered**: (a) treat a 404 from the phase entry-point read as "no ruleset exists"; (b) probe a second phase's entry point and treat its 404 as corroboration; (c) a three-valued verdict where ABSENT is only recordable when the same token proves in the same run that it can read some zone-ruleset surface successfully.
- **Approach chosen**: (c) — `entrypoint` is one of `exists`, `absent`, `indeterminate`.
- **Rationale**: the live API returns 404 both for a missing entry point and for some authorization failures, and the published schema documents only a generic 4XX, so option (a) converts an auth failure into a false ABSENT. A false ABSENT is the worst outcome available to this seam: it would send seam 0005 down the create-fresh path, and because a zone holds at most one entry-point ruleset per phase and Terraform deletes any rule of a declared ruleset that configuration omits, the first apply would replace a live ruleset with an empty one. Option (b) fails because the second phase may legitimately have no entry point either, so its 404 is equally ambiguous. Option (c) makes the discriminator positive rather than negative: at least one other read tagged `Config Settings Read` on this zone must return 2xx with the same token in the same run. If no such read returns 2xx, the verdict is `indeterminate`, the run exits non-zero, and no create-vs-import decision is locked.
- **Fail-closed consequence**: `indeterminate` is a legal, expected terminal state of this seam. The seam still ships its evidence and its decision record, the decision record states `blocked`, and seam 0005 remains blocked. That outcome does not force a re-plan, because it is pre-authorized here.

### D5 — Both OQ-1 branches are pre-authorized, and the mapping from evidence to decision is fixed now

- **Options considered**: (a) decide create-vs-import after seeing the evidence, in a follow-up; (b) fix the decision rule in this plan so the evidence determines the outcome mechanically.
- **Approach chosen**: (b). The mapping is: `exists` → import-and-preserve; `absent` → create-fresh; `indeterminate` → blocked.
- **Rationale**: option (a) is what Locked Decision 5 forbids — it would leave the mechanics unchosen after the gate closed. The mapping is not a judgment call once the evidence exists. `exists` forces import-and-preserve because declaring a fresh `cloudflare_ruleset` for the `http_config_settings` phase takes over the zone's single entry point for that phase, and every existing rule absent from configuration is deleted on apply. `absent` permits create-fresh because there is nothing to preserve. Import syntax for the later seam is `terraform import cloudflare_ruleset.<name> 'zones/<zone_id>/<ruleset_id>'`; performing that import is state mutation and belongs to seam 0005.
- **Binding output**: when the verdict is `exists`, the evidence must carry the complete ordered rule list — each rule's `action` and `expression`, plus `action_parameters.ssl` where present — because those are exactly the fields seam 0005 must transcribe into configuration and exactly the fields a clobber would destroy.

### D6 — The credential under test is the GitHub environment secret, supplied on stdin

- **Options considered**: (a) read the AWS Secrets Manager copy at `relayhq-prod/cloudflare-api-token`; (b) accept the token as a command-line argument; (c) accept the token on stdin, supplied by the operator from the GitHub environment secret.
- **Approach chosen**: (c).
- **Rationale**: `docs/runbooks/cloudflare.md:51-65` states plainly that the GitHub environment secrets are the provider authentication for the apply and the AWS copies are not, so option (a) would produce a verdict about the wrong credential. The AWS secret was created with a single-space placeholder and the runbook does not record a synchronization since, so option (a) can also produce a false FAIL from a placeholder. Option (b) is refused by the repo's own established convention: `scripts/prod-db-dump.sh` reads the DB password from stdin with the comment "argv is world-readable via ps". GitHub environment secrets cannot be read back through any API, so operator supply is the only channel; stdin is the safe one.
- **Handling contract**: the token is never written to disk, never placed in an environment variable that is exported to a child other than `curl`, never echoed, and never included in any evidence file. The script runs under `set -euo pipefail` and never enables `set -x`. No request-header trace or verbose transcript is captured; only response bodies are.
- **Not compared against the AWS copy**: detecting drift between the two copies would require pulling a second production secret into the operator's terminal to answer a question this gate does not need answered. That comparison is recorded as a follow-up for the CH-007 runbook sweep.

### D7 — Write permission is tested by pinned-interpretation introspection, not by a Terraform plan

- **Options considered**: (a) `GET /user/tokens/verify` plus `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups`, with the interpretation of each outcome fixed in advance; (b) a `terraform plan` against the full prod variable set as the "faithful" test; (c) a write-shaped call in some dry-run form.
- **Approach chosen**: (a), producing a three-valued `write_permission` of `granted-by-policy`, `denied-by-policy`, or `unproven`.
- **Rationale**: option (b) loses on three independent grounds. A plan exercises provider reads, so it would demonstrate that the token can read the zone and not that it holds `Config Settings Write`. A plan that touched the ruleset at all would require the `cloudflare_ruleset` configuration that is explicitly non-scope and deferred to seam 0005, so the test is circular. And Locked Decision 6 makes Terraform plan files for this zone sensitive artifacts that must not be committed or pasted, which adds a handling hazard for no information gain. Option (c) is forbidden by the boundary, which allows no create, update, or delete against the zone, and no dry-run write semantics are documented for these endpoints.
- **Interpretation table, fixed before capture**: `GET /user/tokens/verify` is callable with the token under test itself and returns that token's id and status; it must return `success: true` with an active status or the run fails closed, because a dead credential invalidates every other conclusion. `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups` are tagged `API Tokens Read`, a user-scoped permission that a zone-scoped token does not carry. If both fail with an authorization error, that is the expected result for a correctly scoped prod token and the verdict is `unproven` — the failure is not evidence of a missing zone grant. If `GET /user/tokens/{token_id}` succeeds, the returned policies are inspected for a `Config Settings Write` permission group whose resource covers this zone: present yields `granted-by-policy`, absent yields `denied-by-policy`. A successful introspection is itself recorded as a finding, because it proves the token is broader than zone-scoped.
- **Read is not Write**: the successful entry-point and page-rule reads prove `Config Settings Read` is effective on this zone. A token holding Read for a surface does not necessarily hold Write, so those successes never upgrade the write verdict.
- **What each verdict binds**: `denied-by-policy` blocks seam 0005 until an out-of-band token re-scope, which this seam does not perform. `unproven` does not block the create-vs-import decision, because that decision depends only on the ruleset inventory; it binds seam 0005 to carry write-permission failure as its top risk and to treat its first prod apply as the first live test of `Config Settings Write`.

### D8 — Evidence is committed under `docs/`, redacted by construction

- **Options considered**: (a) keep the capture in `.seams/RL-412/`; (b) commit it under `docs/`.
- **Approach chosen**: (b) — raw captures in `docs/evidence/RL-412/0004/`, decision record at `docs/decisions/RL-412-CH-004-preflight-gate.md`.
- **Rationale**: `.gitignore:7` ignores `.seams/`, so option (a) would require `git add -f` to persist and would otherwise not survive a fresh checkout. The scope requires a *durable* rollback baseline, and seam 0005 may be planned in a later session from a clean clone. Nothing under `docs/**` matches any reason in `scripts/affected.mjs:150-165`, and no markdownlint or prettier config applies to `docs/**`, so the choice is CI-inert.
- **Redaction rules, decided before capture**:
  - The zone ID, the account ID, and the five DNS record IDs are committed verbatim. `docs/runbooks/cloudflare.md` already publishes all of them in this repo for its `terraform import` recipes, so redacting them here would protect nothing and would break the baseline's usefulness.
  - The `content` value of every **proxied** record is replaced at write time with the literal `<origin-redacted>` and accompanied by `content_sha256`. Proxied records exist precisely so the origin address is not public, and CH-006 — the ALB security-group lockdown — has not shipped, so the origin is still reachable directly. The digest preserves the only property rollback needs, which is equality against a later capture.
  - Record `id`, `name`, `type`, `proxied`, and `ttl` are committed verbatim; they are the fields a rollback compares.
  - The token id returned by `GET /user/tokens/verify` is stored only as `id_sha256`. The raw id names the exact production credential and is directly usable against `GET /user/tokens/{token_id}` by anyone holding a user-scoped token; the digest still proves that successive runs used the same credential.
  - No `Authorization` header, request line, or verbose transcript is ever captured.
  - Ruleset ids, rule `action` and `expression` values, page-rule ids, targets, and actions are committed verbatim. They are configuration that seam 0005 must transcribe exactly.
  - No Terraform plan file or plan output exists in this seam, per D7 and Locked Decision 6.
- **Redaction happens inside the capture**, in the same filter that writes each file. A post-hoc redaction pass would leave an unredacted file on disk that a later `git add` could commit.

### D9 — The zone ID is a constant in the script, not an operator input

- **Options considered**: (a) take the zone ID as an argument or environment variable; (b) hardcode `8b31c6f0d9a24e7f5c08b2ad61e97f43`.
- **Approach chosen**: (b).
- **Rationale**: option (a) adds an operator-supplied target, which is the failure mode where a correct read-only procedure is pointed at the wrong object. The id is already published in `docs/runbooks/cloudflare.md`, so hardcoding discloses nothing new. The script has exactly one legitimate target.

### D10 — Page rules are read once per status

- **Options considered**: (a) one unfiltered `GET /zones/{zone_id}/pagerules`; (b) one read with `status=active` and one with `status=disabled`.
- **Approach chosen**: (b), and both must succeed.
- **Rationale**: the endpoint's `status` filter defaults to a single status value, so option (a) silently returns rules of one status and would let the evidence claim a complete page-rule surface it does not have. Page rules take precedence over configuration rules and legacy page rules support an SSL setting action, so a `disabled` page rule with an SSL action is a latent override of whatever seam 0005 ships — it becomes live the moment someone re-enables it. Both counts and an `ssl_action_present` flag across both statuses are recorded.

### D11 — The master plan document is not edited by this seam

- **Options considered**: (a) close OQ-1 in `docs/plans/2026-07-24-origin-https-hardening.md` as part of this seam; (b) leave the plan document untouched and propose the closure.
- **Approach chosen**: (b). See Proposed Plan Changes.
- **Rationale**: the approved plan document is immutable outside the seam process, and any hand edit makes its approvals stale via the digest binding and routes it back to review. A plan-document edit here would stall every other seam under RL-412 to publish a fact the decision record already carries.

### D12 — `docs/runbooks/cloudflare.md` gains a pointer subsection

- **Options considered**: (a) leave the runbook untouched; (b) append one subsection pointing at the script and the decision record.
- **Approach chosen**: (b), a single new subsection that adds no new endpoint documentation and edits no existing section.
- **Rationale**: the runbook is the operator entry point named by the context, and a decision record no operator can find is not durable. The edit is bounded: the "Token rotation", "Purging cache", "DNS record rotation", and "IDs and authentication" sections are not modified.

## Proposed Code Changes

### `scripts/cloudflare-preflight-inventory.sh` (new) — CH-004

The single read-only capture procedure. Advances CH-004's preflight.

Invocation contract:

```
printf '%s' "$PROD_CLOUDFLARE_API_TOKEN" | scripts/cloudflare-preflight-inventory.sh <output-dir>
```

Pinned properties:

- `set -euo pipefail`, a docstring header, and a usage block, matching `scripts/prod-db-dump.sh`.
- The token is read from stdin only. Never from argv, never from a file, never from AWS Secrets Manager.
- `ZONE_ID` is the literal `8b31c6f0d9a24e7f5c08b2ad61e97f43`. No zone argument exists.
- Every `curl` invocation begins with `-q` as its **first** option, and additionally uses `--fail-with-body -sS` and an explicit GET method, following CH-002's `preflight.sh` idiom of `curl --fail-with-body -sS` plus `jq -e` assertions.
- The script invokes no `aws` command and no `terraform` command, at all.
- `capture_all` performs exactly these reads, in this order: the zone's DNS records; the zone's SSL mode setting; `GET /zones/{zone_id}/pagerules` with `status=active`; the same endpoint with `status=disabled`; `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint`; the zone-ruleset read used as the ABSENT discriminator per D4; `GET /user/tokens/verify`; then the two `API Tokens Read` introspection calls whose failure is tolerated per D7.
- Two of those reads have no path pinned by the context available to this plan: the zone DNS record list and the zone SSL-mode setting. The decision rule stands in for the fact: each must be a zone-scoped read-only GET resolved from Cloudflare's current API reference at implementation time, and the resolved path must be echoed verbatim into `manifest.json`. If either cannot be resolved to a read-only GET, the implementer stops and reports rather than substituting a broader call.
- Every read except the entry-point read and the two introspection reads must return 2xx or the run aborts non-zero with `PREFLIGHT FAIL: <reason>` and writes nothing into `docs/`.
- The entry-point read captures both its body and its HTTP status, because a 404 there is data rather than failure.
- All output is written to a `mktemp -d` working directory and moved into `<output-dir>` only after a full PASS. No partial baseline is ever produced.
- Terminal output is a single `PREFLIGHT PASS` or `PREFLIGHT FAIL: <reason>` line, matching the CH-002 precedent.
- Exit codes: `0` PASS with a verdict written; `1` fail-closed abort, including `indeterminate`; `2` usage error.

`dns-records.json` shape, which the slot `c2` verification asserts against:

```json
{
  "captured_at": "<UTC ISO-8601>",
  "source_path": "<resolved read path>",
  "records": [
    {
      "id": "<record id>",
      "name": "app.relayhq.io",
      "type": "A",
      "proxied": true,
      "content": "<origin-redacted>",
      "content_sha256": "<hex>",
      "ttl": 1
    }
  ]
}
```

`verdict.json` shape — the durable machine output of the gate:

```json
{
  "captured_at": "<UTC ISO-8601>",
  "zone_id": "8b31c6f0d9a24e7f5c08b2ad61e97f43",
  "script_commit": "<c1 commit sha>",
  "zone_ssl_mode": "<value as read>",
  "proxied_record_count": 5,
  "page_rules": { "active": 0, "disabled": 0, "ssl_action_present": false },
  "read_permission_proven": true,
  "entrypoint": "exists | absent | indeterminate",
  "entrypoint_ruleset_id": "<id or null>",
  "write_permission": "granted-by-policy | denied-by-policy | unproven",
  "recommended_path": "import-and-preserve | create-fresh | blocked"
}
```

`recommended_path` is derived only by D5's mapping. The script never writes prose and never writes the decision record.

Other files written into `<output-dir>`: `manifest.json`, `zone-ssl.json`, `pagerules-active.json`, `pagerules-disabled.json`, `ruleset-entrypoint.json`, `token-verify.json`, and `token-policies.json` only when introspection succeeded.

### `scripts/cloudflare-preflight-inventory-test.sh` (new) — CH-004

Offline self-test, following `scripts/kill-ports-test.sh`: builds a temp dir, shims executables into a `fake_bin` directory prepended to `PATH`, asserts exit codes and output, and has no live dependency. It shims `curl` with a fixture responder and shims `aws` and `terraform` with stubs that fail hard if invoked.

It asserts the invariants that make the read-only claim tooling rather than procedure:

- Every recorded `curl` argv has `-q` as its first option.
- Every recorded `curl` argv requests method GET, and none contains a request body flag or a non-GET method.
- No recorded `curl` argv contains `purge_cache`.
- The `aws` and `terraform` stubs are never invoked.
- No captured file contains the fixture token value.

### `docs/evidence/RL-412/0004/` (new) — CH-004

The single captured evidence set for zone `relayhq.io`, redacted per D8, committed as the rollback baseline. It is the input seam 0005 transcribes from when the verdict is `exists`.

### `docs/decisions/RL-412-CH-004-preflight-gate.md` (new) — CH-004

The durable decision record, authored by hand from `verdict.json`. Required content:

- The verdict values, restated in prose with the date of capture and the `c1` script commit SHA.
- The create-vs-import decision and the one evidence fact that determined it.
- The write-permission verdict and exactly what it binds in seam 0005, per D7.
- The complete existing rule list when `entrypoint` is `exists`, since seam 0005 deletes on apply anything it omits.
- The page-rule surface across both statuses, and whether any page rule carries an SSL action that would outrank a configuration rule.
- A statement that OQ-1 is resolved by this record and that closing it in the plan document is a separate plan-only seam.

### `docs/runbooks/cloudflare.md` (modified) — CH-004

One appended subsection pointing at the script and the decision record, and stating that the script is read-only and re-runnable to re-verify the baseline. No existing section is modified and no new endpoint is documented.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Add the read-only Cloudflare inventory script and its offline self-test; no live call yet | `scripts/cloudflare-preflight-inventory.sh`, `scripts/cloudflare-preflight-inventory-test.sh` | `shellcheck scripts/cloudflare-preflight-inventory.sh scripts/cloudflare-preflight-inventory-test.sh && bash scripts/cloudflare-preflight-inventory-test.sh` |
| c2 | Commit the captured redacted baseline, the decision record, and the runbook pointer | `docs/evidence/RL-412/0004/`, `docs/decisions/RL-412-CH-004-preflight-gate.md`, `docs/runbooks/cloudflare.md` | `jq -e '[.records[] \| select(.proxied) \| .content] \| all(. == "<origin-redacted>")' docs/evidence/RL-412/0004/dns-records.json >/dev/null && ! grep -Eq '"id"' docs/evidence/RL-412/0004/token-verify.json && ! grep -rEqi 'authorization|bearer' docs/evidence/RL-412/0004` |

The live capture runs between `c1` and `c2`, against the `c1` commit's exact script content, whose SHA is recorded into `manifest.json` and `verdict.json`.

## Production Deploy Safety

- No file under `infra/` is added or changed, so `scripts/affected.mjs:119-136` produces neither the `deploy-web` nor the `infra` reason and the merge to `main` triggers no staging deploy.
- The two new `scripts/` paths match nothing in `affected.mjs`; only `scripts/deploy-*.sh` appears there. Nothing under `docs/**` matches the docs lint reason at `scripts/affected.mjs:150-165`. The whole seam is CI-inert.
- No `terraform` command runs in this seam and no plan file is produced, so Locked Decision 6's digest-bound apply procedure is untouched.
- No Cloudflare object is created, updated, or deleted, and no SSL mode value is written in any form, per Locked Decision 5.
- Staging is per-path and explicit. `git add -A`, `git add .`, `git add -u`, and `git add -f` are all forbidden in this seam: the first three would stage the untracked root-level `preflight.sh`, and `-f` would override the `.gitignore:7` exclusion of `.seams/`.

## Proposed Plan Changes

- **What**: OQ-1 should be closed in `docs/plans/2026-07-24-origin-https-hardening.md`, citing `docs/decisions/RL-412-CH-004-preflight-gate.md` as its resolution.
- **Evidence**: the decision record produced by this seam, which answers whether the zone has an `http_config_settings` entry-point ruleset and locks create-vs-import on that answer.
- **Impact**: unblocks seam 0005. When the verdict is `indeterminate`, OQ-1 stays open and the proposal is withdrawn.
- **Not applied here**: this seam does not edit the plan document. The closure belongs to a separate `plan_only` seam, per D11.

## Test Plan

Tests to add, names and expected outcomes only:

- `curl argv begins with -q` — every recorded invocation has `-q` first; fails if any does not.
- `all reads are GET` — no recorded invocation carries a non-GET method or a request body.
- `no purge_cache in any argv` — no recorded invocation targets the purge endpoint.
- `aws and terraform are never invoked` — both stubs report zero calls.
- `entrypoint 200 yields exists` — fixture returns a ruleset; `verdict.json` has `entrypoint: "exists"`, a non-null `entrypoint_ruleset_id`, and `recommended_path: "import-and-preserve"`.
- `entrypoint 404 with read proof yields absent` — fixture returns 404 for the entry point and 2xx for the discriminator read; verdict is `absent` and `create-fresh`, exit 0.
- `entrypoint 404 without read proof yields indeterminate` — fixture returns 404 for both; verdict is `indeterminate` and `blocked`, exit 1, and nothing is written to the output dir.
- `both page-rule statuses are read` — fixture returns one active and one disabled rule; `page_rules.active` and `page_rules.disabled` are both 1.
- `page rule with SSL action is flagged` — `ssl_action_present` is true when either status contains an SSL action.
- `proxied origin content is redacted` — fixture proxied record's content does not appear in any output file, and its `content` field is `<origin-redacted>` with a populated `content_sha256`.
- `token id is never stored raw` — `token-verify.json` contains `id_sha256` and no `id`.
- `token value never reaches disk` — the fixture token string appears in no file under the output dir.
- `dead token fails closed` — `GET /user/tokens/verify` returning a non-active status aborts with exit 1 before any other conclusion is drawn.
- `introspection 403 yields unproven` — both `API Tokens Read` calls failing gives `write_permission: "unproven"` and exit 0.
- `mid-run read failure writes nothing` — a 500 on the page-rule read aborts with `PREFLIGHT FAIL`, exit 1, and an empty output dir.
- `usage error exits 2` — invocation with no output-dir argument exits 2.

Verification to run, smallest loop first per **Verification Policy**:

1. `shellcheck scripts/cloudflare-preflight-inventory.sh scripts/cloudflare-preflight-inventory-test.sh` — CI runs no shellcheck, so this local run is the only lint gate these files ever get.
2. `bash scripts/cloudflare-preflight-inventory-test.sh` — the full offline suite above, no live dependency.
3. The `c2` row's redaction assertions, run against the real captured evidence rather than fixtures.
4. `git status --short` and `git diff --cached --name-only` before the final commit, confirming the staged set is exactly the expected files and that root `preflight.sh` is absent from it.

Slow-path verification is not recommended. The seam has no runtime surface to exercise, and every slow path available would mean issuing more requests to the production zone.

The live run itself is not verification and is not repeated for confidence. It is executed once, between `c1` and `c2`, after the entire offline suite passes.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A 404 from the phase entry-point read is treated as proof of absence | Seam 0005 takes create-fresh, claims the zone's single `http_config_settings` entry point, and deletes every existing rule on apply — outage-level | Agent must confirm with user | Addressed — D4's three-valued verdict with a positive read-proof discriminator; `indeterminate` exits 1 |
| Page rules read once, unfiltered | The other status's rules are invisible; a page rule with an SSL action outranks the configuration rule seam 0005 ships, silently or on re-enable | Agent must check instructions | Addressed — D10 reads both statuses and both must succeed |
| `~/.curlrc` injects a method, body, URL, or redirect | A mutating call reaches the production zone | Agent may decide | Addressed — `-q` is the first option on every invocation, asserted offline by the self-test |
| Operator pastes the runbook's `POST /zones/{zone_id}/purge_cache` while working in the same file | Production cache purge; an incident, not a change | Agent may decide | Addressed — the procedure is one reviewed script, and the self-test fails if `purge_cache` appears in any argv |
| The prod token is passed on argv | The production Cloudflare token is world-readable via `ps` | Agent may decide | Addressed — stdin only, following `scripts/prod-db-dump.sh` |
| The AWS Secrets Manager copy is tested instead of the GitHub environment secret | A verdict about the wrong credential, or a false FAIL from the single-space placeholder | Agent must confirm with user | Addressed — D6 tests only the operator-supplied GitHub environment secret |
| A stray `aws` or `terraform` invocation | Runs as `arn:aws:iam::731408225964:user/admin` against the prod account | Agent must confirm with user | Addressed — zero invocations, enforced by hard-failing stubs in the self-test |
| `git add -A` or `git add .` used when staging | The untracked root-level `preflight.sh` enters the seam diff, which the boundary forbids | Agent may decide | Addressed — per-path staging only; `-A`, `.`, `-u`, and `-f` forbidden |
| Proxied records' origin content committed verbatim | Origin addresses disclosed in the repo while CH-006's ALB security-group lockdown has not shipped, enabling direct-to-origin bypass | Agent must confirm with user | Addressed — D8 redacts to `<origin-redacted>` plus `content_sha256` at write time |
| `Config Settings Write` cannot be proven without mutating | Seam 0005's first prod apply is the first real test of the permission and may fail at the gate | Agent must confirm with user | Addressed by contract, not eliminated — `unproven` is recorded and binds seam 0005 per D7 |
| Evidence is committed but goes stale as a rollback baseline | A later rollback restores a state that no longer matches the zone | Agent may decide | Deferred to CH-007 — the runbook pointer states the script is re-runnable to re-verify |
| The AWS copy has drifted from the GitHub environment secret | Token rotation updates one copy and not the other; a future apply authenticates with a stale credential | Agent must confirm with user | Deferred to CH-007 — not tested here, per D6 |

## Dependencies

- Seam 0003 committed.
- Base PR #455 merged, so this seam branches from `origin/main` and its PR targets `main`.
- An operator able to supply the value of the GitHub environment secret `PROD_CLOUDFLARE_API_TOKEN` on stdin at implementation time. GitHub environment secrets cannot be read back through any API, so no agent can obtain it unaided; without it the seam cannot proceed past `c1`.
- Local `shellcheck`, `jq`, and curl 8.7.1, all present on this checkout.
