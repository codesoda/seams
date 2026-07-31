---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "CH-004 preflight decision gate: read-only zone inventory and create-vs-import decision record"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** because the seam executes against the live production Cloudflare zone with a production secret, and Tier 2's 'verifiably changes no live behavior' cannot be verified in advance when read-only discipline is enforced by procedure rather than by tooling."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "feat/rl412-ch004-cf-preflight"
pr_strategy: "independent seam PRs to main"
seam_pr_shape: "independent_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main (base PR #455 merged)"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "Seam 0004 exists because Locked Decision 5 makes the CH-004 preflight a completed decision gate before strict-mode mechanics are chosen, and OQ-1 is seam-blocking: seam 0005 cannot pick create-fresh or import-and-preserve for the zone's single http_config_settings entry-point ruleset until the zone's current surface is inventoried. This plan pins the read-only capture procedure, its fail-closed contracts, the redaction rules for the committed evidence, and all three pre-authorized decision branches so no outcome forces a re-plan."
summary: "Capture the relayhq.io proxied-record, SSL-mode, ruleset and page-rule baseline by read-only API calls, test the prod token's capability without mutating, and commit the resulting create-vs-import decision record."
key_points:
  - "A 404 from the http_config_settings entrypoint read never proves absence; without a 200 from a positive-control Config Settings Read the gate closes UNRESOLVED."
  - "Write permission is not provable by any non-mutating call available to a zone-scoped token; the plan pins a bounded token result plus an operator attestation rather than a terraform-plan pseudo-test."
  - "Diff is scripts/** and docs/** only; any infra/*.tf entry is scope excess and would route the merge into the staging deploy workflow."
depends_on: ["0003"]
expected_files:
  - scripts/cf-preflight-inventory.sh
  - scripts/cf-preflight-inventory-test.sh
  - docs/runbooks/cloudflare-ch004-preflight.md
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
created_at: "2026-07-24"
---

# Seam Plan: 0004 - CH-004 preflight decision gate

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

This seam closes the preflight decision gate for the origin-HTTPS hardening work: it records what the `relayhq.io` zone looks like today and decides whether the later hostname-scoped SSL change must adopt an existing configuration ruleset or create a new one. It is needed now because the follow-on seam cannot choose its mechanics until that inventory exists, and because the same capture doubles as the rollback baseline if anything later goes wrong. Nothing user-visible changes and no infrastructure is modified — the only production interaction is a set of reads plus one non-mutating check of the production API token.

Tier 3 detail: the risky change is not a diff, it is the procedure — an operator runs a new script that authenticates to the live production zone with `PROD_CLOUDFLARE_API_TOKEN`. The single Proposed Code Changes entry carrying that risk is `scripts/cf-preflight-inventory.sh`, whose external surface is `curl` read requests only. Blast radius if the discipline fails: a mutating call against a production zone that fronts `app`, `api`, `metrics`, `staging`, and `downloads.relayhq.io`. Out of scope: every Terraform change, every apply, and any zone-wide SSL mode change.

## Discovery Summary

Six Context Pack facts shape this plan and are not guessable from the scope artifact.

The `GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint` read returns 404 both for a missing entrypoint ruleset and for some authorization failures, and Cloudflare's published schema documents only a generic 4XX. The one fact this seam exists to establish is therefore not directly observable from its own response code.

`GET /zones/{zone_id}/pagerules` takes a `status` filter that defaults to a single status value, so one unfiltered read returns rules of one status only. Page rules take precedence over configuration rules and legacy page rules support an SSL setting action, so a `disabled` page rule missed by a single read is a live hazard for seam 0005.

The zone-ruleset read operations are tagged `Config Settings Read` and the writes (`PUT .../phases/{phase}/entrypoint`, `POST /zones/{zone_id}/rulesets`) are tagged `Config Settings Write`, and read does not imply write. The token-introspection endpoints that would expose the effective grant — `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups` — are tagged `API Tokens Read`, a user-scoped permission that a zone-scoped token does not carry. `GET /user/tokens/verify` is callable with the token under test but returns only `id` and `status`.

`docs/runbooks/cloudflare.md:51-65` states the GitHub environment secret is the provider authentication for the apply and that the AWS copies are not, and GitHub environment secrets cannot be read back through any API. The AWS copy at `relayhq-prod/cloudflare-api-token` was created with a single-space placeholder and populated out of band, and the runbook does not record whether it has been synchronized since. Any token this seam can actually reach may therefore be a different instance from the one that authenticates the apply.

`curl` reads `~/.curlrc` unless `-q` is the first command-line option, and a curlrc can inject URLs, methods, request bodies, and redirects. Read-only discipline for this seam is one flag deep.

`scripts/affected.mjs:119-136` routes any changed file under `infra/` into both `deploy-web` and `infra` reasons, and a `deploy-web` reason on a merge to `main` triggers the staging deploy workflow. `scripts/affected.mjs:150-165` matches specific root markdown files only and nothing under `docs/**`; the only `scripts/` paths anywhere in `affected.mjs` are `scripts/deploy-*.sh`. A `scripts/cf-*.sh` plus `docs/**` diff therefore matches no CI reason at all. Separately, `scripts/kill-ports-test.sh` establishes an in-repo precedent for an offline self-test that shims external binaries into a `fake_bin` directory prepended to `PATH`, and no job in `.github/`, `package.json`, or `affected.mjs` references `*-test.sh`.

## Seam Boundary

- **Smallest slice now**: two commits per the Planned Commits table — first the read-only capture script plus its offline self-test, then the committed decision record produced by one supervised operator run of that script against zone `8b31c6f0d9a24e7f5c08b2ad61e97f43`, plus a one-line pointer added to `docs/runbooks/cloudflare.md`.
- **Checklist coverage**: CH-004, partially. This seam delivers the decision gate only.
- **Explicit non-scope**: the hostname-scoped configuration rule and its `cloudflare_ruleset` / SSL-mode Terraform, its tfvars gate, and its prod apply (seam 0005); any `terraform apply` and any use of the Locked Decision 6 digest-bound apply procedure; importing the existing entrypoint ruleset into Terraform state; any zone-wide SSL mode change (permanently forbidden by Locked Decision 5); making `downloads.relayhq.io` strict-valid; CH-005 origin redirect, CH-006 ALB SG lockdown, and the remainder of the CH-007 runbook sweep; the untracked root-level `preflight.sh`, which is not seam-owned and is neither staged, modified, nor deleted; rotating, re-scoping, or creating any Cloudflare API token.
- **Why this is not smaller**: the inventory and the decision cannot be split, because a decision record with no captured evidence is not durable and captured evidence with no recorded decision leaves OQ-1 open. The two commit slots are the smallest legal split: the tooling that will touch production is frozen and reviewed before it is run.

## Tier Rationale and Gates

- **Tier evidence**: the scope declares provisional Tier 2 and the diff is docs and scripts only, which is Tier 1/2 shaped. The seam is nevertheless Tier 3. Locked Decision 7 permits a Tier 2 argument only when the seam "verifiably changes no live behavior", and here the read-only property is a property of a procedure an operator runs by hand against production, not of the committed diff. The `prod-cloudflare-token-secret-handling` flag is a secrets-domain flag and floors routing at Tier 3 independently. `**Approval Tiers**` also directs "if unsure, default Tier 3", and the failure mode under uncertainty is a mutation against a production zone.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before implementation begins, and that approval covers the declared two-slot list. Reviewer approval of the report plus a second `/discuss` human approval before the final commit and any publication. The c1 slot commit is a local-only work product sanctioned by the approved slot list; nothing is pushed before the report gate, so the capture script is never published before a human has read it.
- **Human gate content**: the plan approval is specifically approval to run `scripts/cf-preflight-inventory.sh` once against the production zone with the production token. The reviewer should treat that sentence, not the diff size, as what is being approved.
- **Risk alignment**: every row in the risk matrix below is either a mutation-against-production risk or a credential-exposure risk, and all of them attach to the one operator run. The seam bundles no independent concerns, so there is nothing to split out to lower the tier.

## Design Decisions

### D1 — 404 from the entrypoint read is never evidence of absence

- **Options considered**: (a) treat 404 as "no entrypoint ruleset exists" and record create-fresh; (b) treat 404 as inconclusive and require a positive control before either branch; (c) resolve the question by attempting a write and observing the error.
- **Approach chosen**: (b). The script exits with a distinct status meaning UNRESOLVED when the entrypoint read returns 404 and no other `Config Settings Read`-tagged read of the same zone has returned 200 in the same run. When such a positive control has returned 200, a 404 is recorded as absence.
- **Rationale**: the pack states the live API returns 404 both for a missing entrypoint ruleset and for some authorization failures, so (a) converts an authorization failure into a "no ruleset exists" finding. That finding would authorize create-fresh in seam 0005, and the pack also states Terraform manages every rule of a ruleset it declares and deletes rules omitted from configuration, and that a zone holds at most one entry-point ruleset per phase. A wrong absence reading is therefore a silent deletion of every existing rule on the zone's only `http_config_settings` entrypoint. (c) is forbidden by the seam boundary and would be the outage it is meant to prevent.
- **Pinned decision rule**: the implementer selects the positive control from Cloudflare's published read operations tagged `Config Settings Read` for this zone, records the exact path used verbatim in the evidence file, and must not substitute a read tagged with any other permission group. If no such read returns 200, the run ends UNRESOLVED; it does not fall back.

### D2 — the token capability test is bounded, and terraform plan is rejected as the test

- **Options considered**: (a) `GET /user/tokens/verify` alone; (b) verify plus `GET /user/tokens/{token_id}` policies and `GET /user/tokens/permission_groups`; (c) a `terraform plan` with the full prod variable set, as the known-unknown suggests; (d) a real write against a throwaway object.
- **Approach chosen**: a three-step ladder that records what is provable and explicitly labels what is not. T1: `GET /user/tokens/verify` with the token under test, recording `status` only. T2: attempt `GET /user/tokens/{token_id}`; a failure is the expected outcome and is recorded as such, and a 200 is recorded as a finding that the token is broader than the runbook implies, with its `policies` used as the effective-grant evidence. T3: when T2 does not return the grant, the write permission question is closed by an operator attestation — the operator confirms in the Cloudflare dashboard whether the token's policy includes `Config Settings Write` for `relayhq.io`, and records that as attested evidence with attester and date, explicitly labeled lower-grade than an API result.
- **Rationale**: (a) is insufficient because verify returns only `id` and `status`, which proves the token is live and proves nothing about permissions. (b) is the right instrument but the pack states both introspection endpoints are tagged `API Tokens Read`, a user-scoped permission, and that a zone-scoped token carries no user-scoped permissions — so it is expected to fail, which is why its failure is recorded as an outcome rather than an error. (c) loses on three counts: a Cloudflare provider plan exercises reads, so a successful plan proves `Config Settings Read` and nothing about `Config Settings Write`; the ruleset resource that would be planned does not exist until seam 0005, so there is nothing to plan; and Locked Decision 6 makes plan files for this zone sensitive artifacts that must not be committed or pasted, so the option adds credential and plan-file handling for zero incremental proof. (d) is a mutation and is forbidden.
- **Consequence pinned for seam 0005**: this seam does not claim to have proven write permission by API. Seam 0005 inherits the recorded token result as a precondition, and its first apply remains the empirical test, gated by the Locked Decision 6 digest-bound procedure.

### D3 — token provenance is part of the result, not an assumption

- **Options considered**: (a) test whatever token the operator supplies and record a single pass/fail; (b) record which token instance was tested and treat unconfirmed provenance as an unresolved token result.
- **Approach chosen**: (b). The evidence file records which instance was tested — the AWS copy at `relayhq-prod/cloudflare-api-token`, or a value the operator holds out of band — and the token question is only closed when the operator attests that the tested instance matches the GitHub environment secret.
- **Rationale**: `docs/runbooks/cloudflare.md:51-65` states the GitHub environment secrets are the provider authentication for the apply and the AWS copies are not, and GitHub environment secrets cannot be read back through any API. The AWS secret was created with a single-space placeholder and the runbook does not record any synchronization since. A pass recorded against an unsynchronized copy would hand seam 0005 false confidence about the credential that actually runs the apply.
- **Pinned guard**: if the supplied token is empty or consists only of whitespace, the script exits with a distinct status before issuing any request. That is the placeholder signature the runbook describes.

### D4 — a committed script plus an offline self-test, not inline runbook commands

- **Options considered**: (a) inline `curl` commands in the runbook for the operator to paste; (b) a committed script under `scripts/` with an offline self-test; (c) adopting the untracked root-level `preflight.sh`.
- **Approach chosen**: (b) — `scripts/cf-preflight-inventory.sh` with `scripts/cf-preflight-inventory-test.sh` alongside it.
- **Rationale**: the read-only property of this seam lives entirely in flags — `-q` first so `~/.curlrc` cannot inject a method, body, or redirect, and the absence of any method or body flag. Pasted commands put that property in the operator's hands at run time; a script puts it under review and under test before the human gate. (b) is also the only option that can be verified at all: `scripts/kill-ports-test.sh` establishes the shim-`PATH`-with-`fake_bin` pattern for asserting a script's external calls with no live dependency, which lets the self-test prove the read-only invariants without touching the zone. (c) is forbidden by the seam boundary — `preflight.sh` is untracked, not seam-owned, and must not be staged, modified, or deleted. Root `scripts/` already holds operator helpers of exactly this shape (`prod-db-dump.sh`, `analytics-smoke.sh`), and `affected.mjs` references only `scripts/deploy-*.sh`, so the new files match no CI reason.

### D5 — the script never calls `aws`

- **Options considered**: (a) the script fetches the token from `relayhq-prod/cloudflare-api-token` itself; (b) the operator supplies the token on stdin and the script's only external binary is `curl`.
- **Approach chosen**: (b).
- **Rationale**: `aws sts get-caller-identity` on this checkout returns `arn:aws:iam::731408225964:user/admin`, the prod account, so every `aws` invocation inside a script we control is an additional production surface with no benefit to the inventory. Keeping the external surface to `curl` alone is also what makes the offline self-test complete: the shim only has to model one binary. Secret retrieval, if needed, is a documented operator step in the runbook section, not script behavior.

### D6 — the token reaches `curl` through a 0600 config file, never argv

- **Options considered**: (a) `-H "Authorization: Bearer $TOKEN"` on the command line; (b) a `curl --config` file created with `umask 077` in a `mktemp -d` directory and removed by an `EXIT` trap.
- **Approach chosen**: (b), with `-q` still first on every invocation and `--config <dir>/auth.curlrc` immediately after it.
- **Rationale**: `scripts/prod-db-dump.sh` already encodes the local convention with its comment that "argv is world-readable via ps", and it reads the DB password from stdin for that reason. The same exposure applies to a production Cloudflare token on a shared operator host. Using an explicit `--config` file we create is compatible with `-q` first: `-q` suppresses only `~/.curlrc`, and the config we pass is the one we wrote.

### D7 — evidence lives in `docs/runbooks/`, and the approved plan doc is not edited

- **Options considered**: (a) `.seams/RL-412/`; (b) the plan document `docs/plans/2026-07-24-origin-https-hardening.md`; (c) a new file `docs/runbooks/cloudflare-ch004-preflight.md`.
- **Approach chosen**: (c), plus a single pointer line in `docs/runbooks/cloudflare.md`.
- **Rationale**: (a) is not durable for operators — `.gitignore:7` ignores `.seams/`, and committing there would require `git add -f`, which this plan forbids. (b) is illegal: the approved plan document is immutable and its approval records bind its SHA-256 digest, so editing it to record the OQ-1 outcome would stale the master-plan approvals. (c) puts the rollback baseline where an incident responder already looks — `docs/runbooks/cloudflare.md` is the file that carries the purge-cache and DNS-rotation procedures — and `affected.mjs:150-165` matches nothing under `docs/**`, so the file triggers no CI reason. OQ-1's resolution is carried by the decision record plus the seam report, never by an edit to the plan doc.

### D8 — redaction rules, decided before capture

- **Committable without redaction**: zone ID `8b31c6f0d9a24e7f5c08b2ad61e97f43`, account ID `2f7e04c9b1a8d3562e90f4c7a8d1b30e`, the five DNS record IDs, record names and proxied flags, the zone's current SSL mode value, and the full ruleset and page-rule surface — ids, names, `kind`, `phase`, and every rule's `action` and `expression`, plus page-rule targets, actions, and status.
- **Never committed, in any form**: any token value; the token `id` returned by `GET /user/tokens/verify`; any `Authorization` header or `curl` config file content; any Terraform plan file or excerpt of one; the value of the AWS secret.
- **Rationale**: `docs/runbooks/cloudflare.md` already publishes the zone ID, the account ID, and all five DNS record IDs in this repository for its documented `terraform import` recipes, so re-recording them changes no exposure and redacting them would make the import commands in the record unusable. The rollback baseline is worthless if the rule expressions and actions it exists to preserve are redacted. Token material is on the other side of the line because Locked Decision 6 already treats zone-authenticating artifacts as sensitive, and the token `id` is targeting metadata with no evidentiary value once `status` is recorded.
- **Capture location rule**: the script writes every raw response into a `mktemp -d` directory and prints that path; it never writes any file inside the repository working tree. The operator copies vetted excerpts into the decision record by hand. This makes an accidental `git add` incapable of sweeping a raw capture into the diff.

### D9 — three pre-authorized decision branches

Each branch is authorized by this plan, so no outcome forces a re-plan. The decision record must contain exactly one line matching `DECISION: <branch>` at column 1.

- **`DECISION: import-and-preserve`** — the entrypoint read returned 200 with a ruleset id. The record must additionally list every existing rule's `action` and `expression` verbatim, because Terraform deletes any rule of a declared ruleset that is omitted from configuration, and must record the exact import command shape for seam 0005 to execute later: `terraform import cloudflare_ruleset.<name> 'zones/8b31c6f0d9a24e7f5c08b2ad61e97f43/<ruleset_id>'`. This seam does not run it — importing is state mutation and belongs to the seam that manages the ruleset.
- **`DECISION: create-fresh`** — the entrypoint read returned 404 *and* a `Config Settings Read`-tagged positive control returned 200 in the same run. The record must name the positive control and quote its status.
- **`DECISION: unresolved`** — any of: a 404 with no successful positive control; any non-404 error on any read; a token whose provenance the operator cannot attest; a whitespace-only or empty token. The record is still written and still committed, stating the exact blocking condition and the out-of-band action needed. Seam 0005 stays blocked and OQ-1 stays open. This is a successful completion of this seam, not a failure — the gate's job is to be honest, and the plan says so explicitly so that no operator is pressured into guessing a branch.
- **Page-rule rider, applied on every branch**: if any page rule in either status carries an SSL setting action, the record flags it as a precedence hazard binding seam 0005, because page rules take precedence over configuration rules.

## Proposed Code Changes

### `scripts/cf-preflight-inventory.sh` (new) — advances CH-004

Read-only capture of the zone's current surface, plus the T1/T2 token steps of D2.

- **Invocation contract**: `scripts/cf-preflight-inventory.sh <zone-id>`, with the API token read from stdin. Usage block, docstring header, and `set -euo pipefail` per the conventions of `scripts/prod-db-dump.sh`. Prints the `mktemp -d` capture directory path on stdout and a single `PASS` line on success, matching the fail-closed shape of the untracked `preflight.sh` (`curl --fail-with-body -sS`, `jq -e` assertions, explicit `PASS`).
- **External surface**: `curl` and `jq` only. No `aws`, no `terraform`, no `git`.
- **Per-request invariants — the read-only contract**: every invocation begins `curl -q --config <capture-dir>/auth.curlrc --fail-with-body -sS`; `-q` is the first option on every invocation without exception; no `-X`, `--request`, `-d`, any `--data*`, `-T`, `--upload-file`, `-L`, or `--location` appears anywhere in the script.
- **Forbidden paths, asserted absent**: `POST /zones/{zone_id}/purge_cache`, `PUT /zones/{zone_id}/rulesets/phases/{phase}/entrypoint`, and `POST /zones/{zone_id}/rulesets`.
- **Captures, each written to its own file in the capture directory**: (1) the zone's proxied DNS record inventory, expected to cover `app`, `api`, `metrics`, `staging`, and `downloads.relayhq.io`; (2) the zone's current SSL mode; (3) `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint`; (4) `GET /zones/{zone_id}/pagerules` with `status=active` **and** a second call with `status=disabled` — two calls, both with an explicit `status`, because the filter defaults to a single status value; (5) the D1 positive control; (6) `GET /user/tokens/verify`; (7) `GET /user/tokens/{token_id}`, whose failure is an expected recorded outcome per D2.
- **Unknown-path decision rule**: the Context Pack does not give the exact read paths for captures (1) and (2). The implementer resolves them from Cloudflare's published API schema, must use a GET/list operation, and must record the exact path used verbatim in the decision record. If no GET path can be confirmed for a datum, the script omits it and the operator captures that datum by dashboard attestation, labeled as attested in the record. Substituting a non-GET call is forbidden and is scope excess.
- **Exit statuses**: `0` = every read succeeded and the entrypoint question resolved; distinct non-zero statuses for empty-or-whitespace token, HTTP failure on any read, and UNRESOLVED-entrypoint. `PASS` is printed on `0` only.
- **Credential handling**: token read once from stdin, written under `umask 077` to `<capture-dir>/auth.curlrc`, never placed in argv or in an exported environment variable, never echoed, and removed with the capture directory by an `EXIT` trap.

### `scripts/cf-preflight-inventory-test.sh` (new) — advances CH-004

Offline self-test, modeled on `scripts/kill-ports-test.sh`: builds a temp dir, shims `curl` and `jq` as fake executables in a `fake_bin` directory prepended to `PATH`, records each shimmed invocation's argv, and asserts exit codes and output with no live dependency. Named assertions and expected outcomes are in the Test Plan. No job in `.github/`, `package.json`, or `affected.mjs` references `*-test.sh`, so this runs locally and in verification only.

### `docs/runbooks/cloudflare-ch004-preflight.md` (new) — advances CH-004

The durable artifact. Required sections, in order:

1. **Procedure** — how an operator obtains the token, runs the script, and where captures land. States that captures live only in the `mktemp -d` directory and are never written into the repository.
2. **Redaction rules** — D8, restated as the rule the operator applies while transcribing.
3. **Captured evidence** — the transcribed inventory: proxied records, current SSL mode, the full `http_config_settings` entrypoint result including every rule's `action` and `expression`, both page-rule status reads with their results, and the exact API paths used for each capture.
4. **Token result** — the T1 status, the T2 outcome, the D3 provenance statement naming which instance was tested, and the T3 attestation if used.
5. **Decision** — the single `DECISION: <branch>` line per D9, its supporting evidence, and the branch-specific content D9 requires.
6. **Bindings on seam 0005** — the import command shape or the create-fresh preconditions, plus any page-rule precedence hazard.

### `docs/runbooks/cloudflare.md` (edit) — advances CH-004

One added line pointing to `docs/runbooks/cloudflare-ch004-preflight.md` as the pre-change zone baseline. No other line of this file changes; the published IDs, the token-rotation section, the purge-cache section, and the DNS-record-rotation section are untouched.

### Not changed

No file under `infra/` is added or changed, including `infra/.terraform.lock.hcl`. The untracked root-level `preflight.sh` is not staged, modified, or deleted.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Read-only capture script and its offline self-test, before any production call | `scripts/cf-preflight-inventory.sh`, `scripts/cf-preflight-inventory-test.sh` | `shellcheck scripts/cf-preflight-inventory.sh scripts/cf-preflight-inventory-test.sh && bash scripts/cf-preflight-inventory-test.sh` |
| c2 | Decision record from the supervised production run, plus runbook pointer | `docs/runbooks/cloudflare-ch004-preflight.md`, `docs/runbooks/cloudflare.md` | `grep -q -e '^DECISION: import-and-preserve' -e '^DECISION: create-fresh' -e '^DECISION: unresolved' docs/runbooks/cloudflare-ch004-preflight.md && ! grep -riq -e 'authorization:' -e 'bearer ' -e 'CLOUDFLARE_API_TOKEN=' docs/runbooks/cloudflare-ch004-preflight.md` |

The slot order is the safety mechanism: the tooling that touches production is committed and digest-recorded before it is run, and the operator run happens between c1 and c2.

## Production Deploy Safety

The seam's whole diff is `scripts/cf-*.sh` and `docs/**`. `scripts/affected.mjs:119-136` routes only `infra/` changes into the `deploy-web` and `infra` reasons, `affected.mjs:150-165` matches specific root markdown files and nothing under `docs/**`, and the only `scripts/` paths anywhere in `affected.mjs` are `scripts/deploy-*.sh`. Merging this PR to `main` therefore triggers no deploy workflow and no Terraform plan or apply.

Staging discipline, enforced during implementation: stage only the four named paths. Never `git add -A` or `git add .` — either would stage the untracked root-level `preflight.sh`, which is untracked but not ignored. Never `git add -f` — `.gitignore:7` ignores `.seams/` deliberately.

Branch from `origin/main` as `feat/rl412-ch004-cf-preflight`; the PR targets `main`, since base PR #455 has merged. No stacking: seam 0005 depends on this seam's *decision*, which is a committed document rather than a code dependency, so there is no branch-level ordering to preserve.

## Test Plan

Offline self-test assertions in `scripts/cf-preflight-inventory-test.sh`, by name and expected outcome:

- `test_q_is_first_option_on_every_curl` — every recorded `curl` argv has `-q` at position 1. Fails the suite otherwise.
- `test_no_method_or_body_or_redirect_flags` — no recorded argv contains `-X`, `--request`, `-d`, any `--data*`, `-T`, `--upload-file`, `-L`, or `--location`.
- `test_no_forbidden_paths` — no recorded URL contains `purge_cache`, and no recorded invocation targets the ruleset write paths.
- `test_token_never_in_argv` — the token fixture string appears in no recorded argv, and `auth.curlrc` is mode 0600.
- `test_empty_or_whitespace_token_rejected` — a single-space token exits with the placeholder status before any `curl` invocation is recorded.
- `test_http_error_is_fail_closed` — a shimmed non-2xx on any read exits non-zero, prints no `PASS`, and writes no decision output.
- `test_pagerules_read_twice_with_explicit_status` — exactly two pagerules invocations are recorded, one with `status=active` and one with `status=disabled`, and neither omits `status`.
- `test_entrypoint_404_without_positive_control_is_unresolved` — a shimmed 404 entrypoint with a failing positive control exits with the UNRESOLVED status and never reports absence.
- `test_entrypoint_404_with_positive_control_reports_absent` — the same 404 with a 200 positive control exits `0` and reports absence.
- `test_capture_dir_outside_repo` — no file is written inside the repository working tree.

Verification commands, per **Verification Policy**'s smallest-meaningful-loop rule:

```
shellcheck scripts/cf-preflight-inventory.sh scripts/cf-preflight-inventory-test.sh
bash scripts/cf-preflight-inventory-test.sh
git diff --check && git diff --cached --check
git status --porcelain
git diff --cached --name-only
```

`git status --porcelain` must still show the root-level `preflight.sh` as untracked and unmodified. `git diff --cached --name-only` must contain no `infra/` entry — that is the reviewer's scope-excess trigger, restated as a command.

The project-specific commands listed in **Verification Policy** do not apply here: the Context Pack lists no Rust workspace and no bugatti harness for this repository, and its local tooling is `shellcheck`, `jq`, `terraform`, `aws`, and curl 8.7.1. CI runs no shellcheck and no markdownlint or prettier config applies to `docs/**`, so `shellcheck` in the verification loop is the only lint this diff will ever receive.

Slow-path verification is **not** recommended, and specifically no verifier should run anything against the production zone. The single supervised operator run between c1 and c2 is the seam's deliverable, not a verification step, and repeating it would multiply production exposure for no additional evidence.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A bare 404 on the entrypoint read is recorded as "no ruleset exists" | Seam 0005 creates a fresh entrypoint ruleset on a zone that already has one; Terraform deletes every rule omitted from configuration; outage-level loss of live zone config | Agent must confirm with user | Addressed — D1 positive control plus the UNRESOLVED branch |
| A single unfiltered `GET /zones/{zone_id}/pagerules` read misses `disabled` page rules | A disabled page rule with an SSL setting action is later re-enabled and takes precedence over the new configuration rule, silently reverting the hardening | Agent must check instructions | Addressed — two explicit status reads, asserted by `test_pagerules_read_twice_with_explicit_status` |
| `~/.curlrc` on the operator host injects a method, body, or redirect | A mutating request reaches the production zone during a "read-only" run | Agent must check instructions | Addressed — `-q` first on every invocation, asserted by `test_q_is_first_option_on_every_curl` |
| The token tested is the AWS copy and is not synchronized with the GitHub environment secret | Seam 0005 proceeds believing the apply credential is capable when it is not, or vice versa | Agent must confirm with user | Addressed — D3 provenance rule; unattested provenance yields `DECISION: unresolved` |
| Token value, token `id`, or an `Authorization` header lands in the committed record | Production Cloudflare credential or targeting metadata published in the repository | Agent must check instructions | Addressed — D8 redaction rules plus the c2 verification grep gate |
| `terraform plan` is used as the write-permission test | A sensitive plan file is created and possibly pasted, in violation of Locked Decision 6, while proving only read permission | Agent may decide | Addressed — rejected in D2 with its reason |
| `git add -A` stages the untracked root-level `preflight.sh` | A non-seam file ships in the seam PR; reviewer detects scope excess | Agent may decide | Addressed — named-path staging rule plus `git status --porcelain` in verification |
| An `infra/` file is touched incidentally | `affected.mjs:119-136` routes the merge into `deploy-web`, triggering the staging deploy plan and apply | Agent must confirm with user | Addressed — no `infra/` path in the change set; `git diff --cached --name-only` check |
| Write permission cannot be established by any non-mutating means | The gate closes without the permission answer the scope asks for | Agent must ask user what to do | Open question — bounded by D2; the T3 operator attestation is the pinned fallback, and seam 0005's digest-bound apply remains the empirical test |
| The operator runs the script under the prod AWS admin identity `arn:aws:iam::731408225964:user/admin` | An unrelated AWS mutation during the same session | Agent may decide | Addressed — D5: the script makes no `aws` calls at all |

## Dependencies

- Seam 0003 committed (`depends_on: ["0003"]`).
- Human `/discuss` plan approval recorded before the operator runs anything against the production zone — that approval is what authorizes the live run, per the Tier 3 plan gate.
- An operator with access to a `PROD_CLOUDFLARE_API_TOKEN` instance and to the Cloudflare dashboard for the D2 T3 and D3 attestations. The token is supplied out of band; this seam does not rotate, re-scope, or create one.
