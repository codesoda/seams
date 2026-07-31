---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "Cloudflare preflight decision gate"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** because the seam executes against the live production zone with a production secret, and Locked Decision 7's Tier 2 carve-out requires no-live-behavior-change to be verifiable, which procedure-enforced read-only discipline is not."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "feat/rl412-ch004-cloudflare-preflight"
pr_strategy: "independent seam PRs to main"
seam_pr_shape: "independent_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main; base PR #455 already merged"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "OQ-1 is seam-blocking and Locked Decision 5 requires the CH-004 preflight to be a completed decision gate before strict-mode mechanics are chosen. This seam produces the read-only zone inventory, the token capability result, and the durable create-fresh vs import-and-preserve decision that seam 0005 is planned from."
summary: "Capture the relayhq.io proxied-record, SSL-mode, ruleset, and page-rule baseline read-only, test the prod token's Config Settings Write grant non-mutatively, and commit the resulting decision record."
key_points:
  - "Both OQ-1 branches are pre-authorized here so the capture outcome cannot force a re-plan."
  - "Every zone call is a GET issued through a committed, offline-self-tested helper; the token never reaches argv and raw captures never reach git."
  - "Verification is two offline slot checks plus an audit of the committed decision record; no live call happens before the Tier 3 human plan gate."
depends_on: ["0003"]
expected_files:
  - scripts/cloudflare-preflight.sh
  - scripts/cloudflare-preflight-test.sh
  - docs/runbooks/cloudflare-ch004-preflight.md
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

# Seam Plan: 0004 - Cloudflare preflight decision gate

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Inspects the production Cloudflare zone without changing it, and writes down
what is there today. Records which records are proxied, what the zone's SSL
mode is, whether a configuration-rules ruleset already exists, and every page
rule that could override one. Tests whether the production deploy token can
actually write configuration rules. Unblocks OQ-1, which is seam-blocking: no
strict-mode mechanics may be chosen until this record exists. Nothing
user-visible changes and no traffic behavior moves.

Tier 3 detail: the risky change is that a production API token is handled on
an operator machine and pointed at the live prod zone. The entry carrying it
is `scripts/cloudflare-preflight.sh`, whose only network calls are GETs plus
`GET /user/tokens/verify`. Blast radius if that discipline fails is the whole
zone, because a mutating call against the single `http_config_settings`
entry-point ruleset or against the zone SSL setting is an outage-class change.
Out of scope: any Terraform, any state import, any SSL mode change.

## Discovery Summary

- `docs/runbooks/cloudflare.md` already publishes the zone id
  `8b31c6f0d9a24e7f5c08b2ad61e97f43`, the account id
  `2f7e04c9b1a8d3562e90f4c7a8d1b30e`, and all five DNS record ids. Cloudflare
  object identifiers are therefore already a committed class in this repo, and
  the redaction rule below leans on that precedent rather than inventing one.
- The token cannot introspect itself. `GET /user/tokens/{token_id}` and
  `GET /user/tokens/permission_groups` are tagged `API Tokens Read`, a
  user-scoped permission, and a zone-scoped token carries no user-scoped
  permissions. `GET /user/tokens/verify` returns only `id` and `status`.
- The entry-point read is ambiguous. Cloudflare's published schema for
  `GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint` documents only a
  generic 4XX, and the live API returns 404 both for a missing entrypoint and
  for some authorization failures. A bare 404 cannot answer OQ-1.
- A single `GET /zones/{zone_id}/pagerules` read is an incomplete baseline. The
  `status` filter defaults to one status value, so one unfiltered read returns
  only rules of that status. Page rules take precedence over configuration
  rules and legacy page rules support an SSL setting action, so a missed
  disabled page rule is a live override waiting to be re-enabled.
- The AWS copy of the token may be stale. `docs/runbooks/cloudflare.md:51-65`
  states the GitHub environment secrets are the provider authentication for the
  apply and the AWS copies are not. The AWS secret was created with a
  single-space placeholder and populated out of band, and the runbook does not
  record whether it has been synchronized since.
- CI cannot be triggered by this seam's file set. `scripts/affected.mjs:119-136`
  routes only `infra/` changes into `deploy-web` and `infra`.
  `scripts/affected.mjs:150-165` matches no `docs/**` path, and lists
  `scripts/` only as `scripts/deploy-*.sh`.
- Both house patterns this seam needs already exist. `scripts/prod-db-dump.sh`
  is the operator-helper shape with a docstring header, `set -euo pipefail`, a
  usage block, and a secret read from stdin because "argv is world-readable via
  ps". `scripts/kill-ports-test.sh` is the offline-self-test shape that shims
  executables into a `fake_bin` directory prepended to `PATH`.
- The untracked root `preflight.sh` is a live staging hazard. It is untracked
  and not ignored, so `git add -A` or `git add .` stages it, and it is
  explicitly not seam-owned.

## Seam Boundary

- **Smallest slice now**: two commits. `c1` adds the read-only capture helper
  and its offline self-test. `c2` adds the decision record produced by running
  that helper once against zone `relayhq.io`, with the create-fresh vs
  import-and-preserve verdict and the token capability verdict resolved.
- **Checklist coverage**: CH-004, preflight decision gate only.
- **Explicit non-scope**: the hostname-scoped configuration rule, its
  `cloudflare_ruleset` Terraform, its tfvars gate, and its prod apply, all
  deferred to seam 0005. Any `terraform apply` or Locked-Decision-6 digest-bound
  apply procedure. Importing the existing entry-point ruleset into Terraform
  state. Any zone-wide SSL mode change, permanently forbidden by Locked
  Decision 5. Making `downloads.relayhq.io` strict-valid. CH-005, CH-006, and
  the wider CH-007 sweep. The untracked root `preflight.sh`, which this seam
  must not stage, modify, or delete. Rotating, re-scoping, or creating any
  Cloudflare API token, which is an out-of-band operator action.
- **Why this is not smaller**: the inventory and the token test are one gate.
  Splitting them ships a record that answers OQ-1 while leaving the chosen
  path's permission unproven, which is exactly the state Locked Decision 5
  forbids seam 0005 from starting in. `c1` and `c2` cannot merge into one
  commit either: `c1` must be reviewable and self-tested offline before any
  operator points it at the production zone.

## Tier Rationale and Gates

- **Tier evidence**: Tier 3. The committed diff is docs plus two scripts, which
  reads as Tier 1. Locked Decision 7 permits a Tier 2 argument only when a seam
  "verifiably changes no live behavior". The `read-only-discipline-enforced-by-procedure-not-by-tooling`
  flag is the reason that verifiability does not hold: nothing in the toolchain
  prevents a mutating call, so no-change is a promise, not a proof. The
  `prod-cloudflare-token-secret-handling` flag is a secrets-domain flag that
  floors routing at Tier 3 independently. The gate output binds seam 0005, which
  is itself Tier 3.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation, covering both declared slots. Reviewer approval plus a
  `/discuss` human approval before the final commit and any push or PR. The
  human plan approval is also the authorization to run the capture against the
  live zone. No live Cloudflare call is made before it.
- **Risk alignment**: the matrix is dominated by one concern, accidental
  mutation of a production zone, and by its secret-handling neighbours. Nothing
  here is bundled from an unrelated concern, so the tier is not inflated by a
  bad carve.

## Design Decisions

### D1 — Prove `Config Settings Write` by dashboard read, not by `terraform plan`

- **Options considered**: (a) `GET /user/tokens/{token_id}` policy listing;
  (b) a `terraform plan` against a config that declares the ruleset;
  (c) an operator read of the token's permissions in the Cloudflare dashboard,
  keyed to the token `id` returned by `GET /user/tokens/verify`;
  (d) declare the write grant unprovable and defer.
- **Approach chosen**: (c), with (a) attempted first as a cheap machine-readable
  shortcut and expected to fail.
- **Rationale**: (a) is tagged `API Tokens Read`, a user-scoped permission that a
  zone-scoped token does not carry, so it resolves the grant only in the case
  where the prod token is broader than documented. That case is worth catching,
  so the helper attempts it and records the result either way. (b) fails on its
  own terms: `terraform plan` issues reads to compute a create and issues no
  write, so a passing plan proves authentication and read access, not
  `Config Settings Write`. (b) also requires seam 0005's configuration to exist
  first, which is scope excess, and produces a plan file that Locked Decision 6
  classifies as a sensitive artifact this seam has no approved handling for.
  (d) contradicts the scope, which requires the token be "confirmed by test to
  carry (or to lack) the permission the chosen path needs". (c) is non-mutating,
  resolves the effective per-zone grant, and uses the same dashboard surface the
  runbook's "Token rotation" section already requires of operators, so it adds
  no new access.

### D2 — The AWS copy is a candidate token, and the residual gap is recorded, not papered over

- **Options considered**: (a) treat the AWS Secrets Manager copy at
  `relayhq-prod/cloudflare-api-token` as the prod token; (b) read the GitHub
  environment secret; (c) test the AWS copy and record explicitly what that does
  and does not prove.
- **Approach chosen**: (c).
- **Rationale**: (b) is impossible — GitHub environment secrets cannot be read
  back through any API. (a) is unsafe: `docs/runbooks/cloudflare.md:51-65` says
  the AWS copies are not the provider authentication for the apply, and the AWS
  secret was created with a single-space placeholder with no recorded
  synchronization since. So a green result on the AWS copy could describe a
  token the deploy never uses. Under (c) the helper fails closed when the AWS
  value is empty or a single space, and records that as `CONFIRMED-DESYNC`. When
  the value verifies, the decision record states the verified token `id` class
  and requires the operator to confirm in the dashboard that this is the token
  bound to the prod deploy environment before the write verdict is accepted.

### D3 — Commit a helper script plus an offline self-test, rather than inline runbook commands

- **Options considered**: (a) inline the curl commands in the decision record;
  (b) commit `scripts/cloudflare-preflight.sh` plus
  `scripts/cloudflare-preflight-test.sh`; (c) leave an untracked script at repo
  root, mirroring the existing `preflight.sh`.
- **Approach chosen**: (b).
- **Rationale**: the seam's headline flag is that read-only discipline is
  enforced by procedure and not by tooling. The mitigation is to convert the
  procedure into tooling that can be asserted. (a) cannot be self-tested and
  cannot be reviewed for the guards below, so it leaves the flag unmitigated.
  (c) reproduces the untracked-artifact problem the scope already calls out and
  leaves nothing for a reviewer or a future operator. (b) has both house
  patterns available: `scripts/prod-db-dump.sh` for the helper shape and
  `scripts/kill-ports-test.sh` for the shimmed offline self-test. The path is
  safe because `scripts/affected.mjs:150-165` lists only `scripts/deploy-*.sh`
  under `scripts/`, so the name must not start with `deploy-`.

### D4 — A 404 from the entry-point read is never accepted as absence on its own

- **Options considered**: (a) treat 404 as "no entrypoint exists"; (b) require an
  independent proof of `Config Settings Read` before reading 404 as absence.
- **Approach chosen**: (b).
- **Rationale**: the live API returns 404 both for a missing entrypoint and for
  some authorization failures, and the published schema documents only a generic
  4XX. Under (a) a token missing `Config Settings Read` yields "no ruleset
  exists", which locks in create-fresh, and create-fresh against a zone that
  does hold an entry-point ruleset clobbers every rule not transcribed into
  config, because Terraform manages every rule of a ruleset it declares and a
  zone holds at most one entry-point ruleset per phase. That is the
  `single-entry-point-ruleset-clobber-risk-downstream` flag realized. The
  independent proof is a 200 from the zone-rulesets collection read, the `GET`
  on the same `/zones/{zone_id}/rulesets` path whose `POST` is tagged
  `Config Settings Write`; the `GET` side of the zone-ruleset surface is tagged
  `Config Settings Read`. If that read does not return 200, OQ-1 is recorded
  unresolved and the seam stops rather than guessing.

### D5 — Redaction: Cloudflare object ids are committed, token material and plan files are not

- **Options considered**: (a) redact all identifiers; (b) commit identifiers of
  the class the runbook already publishes and redact everything else.
- **Approach chosen**: (b).
- **Rationale**: (a) is inconsistent with the repo, which publishes the zone id,
  the account id, and all five DNS record ids in `docs/runbooks/cloudflare.md`
  precisely so the documented `terraform import` recipes are usable. The ruleset
  id is the same class and the same need: seam 0005's import syntax is
  `terraform import cloudflare_ruleset.example 'zones/<zone_id>/<ruleset_id>'`,
  so redacting it would make the decision record unusable by the seam it exists
  to unblock. Everything token-shaped stays out: the token value, the token `id`
  from verify, any token policy JSON, and any AWS Secrets Manager response
  envelope. Any Terraform plan file or its contents stays out under Locked
  Decision 6.

## Proposed Code Changes

### `scripts/cloudflare-preflight.sh` (new) — CH-004

Operator-run read-only capture. House shape from `scripts/prod-db-dump.sh`:
docstring header, `set -euo pipefail`, usage block. Contract:

- Usage: `scripts/cloudflare-preflight.sh --zone-id <id> --out <dir>`. The token
  is read from stdin. The script exits non-zero if any argument is token-shaped,
  because argv is world-readable via `ps`.
- The token reaches `curl` through a config supplied on stdin. It never appears
  in argv, never lands on disk, and never appears in any captured file.
- Every `curl` invocation has `-q` as its first option, so `~/.curlrc` is not
  read. This is the load-bearing mutation guard: a curlrc can inject URLs,
  methods, request bodies, and redirects.
- Allowed `curl` flags are exactly `-q`, `--config -`, `--fail-with-body`, `-sS`.
  The flags `-X`, `-d`, `--data`, `-T`, and `--upload-file` are absent by
  construction and asserted absent by the self-test.
- Each response is asserted with `jq -e '.success == true'`, per the CH-002 root
  `preflight.sh` precedent. First failed assertion exits non-zero.
- Captures written under `--out` only. The script never writes under `infra/`
  and never invokes `terraform`, `git`, or
  `POST /zones/{zone_id}/purge_cache`.
- Prints a single `PASS` line only when every capture and every guard succeeded.

Reads performed, in order:

1. `GET /user/tokens/verify` — records `id` and `status`.
2. `GET /user/tokens/{token_id}` — expected to fail for a zone-scoped token per
   D1; a 200 is captured and flagged as a scope finding.
3. `GET /zones/{zone_id}/rulesets` — the D4 `Config Settings Read` proof.
4. `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint` — the
   OQ-1 read. On 200, capture the ruleset id and every rule's `action`,
   `expression`, and `action_parameters`.
5. DNS records for the zone — proxied flag and record id per record. The runbook
   names `app`, `api`, `metrics`, `staging`, and `downloads.relayhq.io` as
   proxied; the API result is authoritative and any divergence is a finding.
6. The zone's SSL mode setting — value only, read, never written.
7. `GET /zones/{zone_id}/pagerules?status=active` and the same with
   `status=disabled` — two reads, union recorded, any SSL-setting action called
   out.

### `scripts/cloudflare-preflight-test.sh` (new) — CH-004

Offline self-test, shaped after `scripts/kill-ports-test.sh`: builds a temp dir,
shims `curl`, `aws`, and `jq` as fake executables in a `fake_bin` directory
prepended to `PATH`, asserts exit codes and output, and has no live dependency.
Two modes:

- Default: exercises `scripts/cloudflare-preflight.sh` against the shims.
- `--audit <record-path>`: offline assertions over the committed decision record
  and the working tree.

No job in `.github/`, `package.json`, or `affected.mjs` references `*-test.sh`,
so this file runs only when a slot check runs it.

### `docs/runbooks/cloudflare-ch004-preflight.md` (new) — CH-004

The durable decision record, a new file rather than an edit to
`docs/runbooks/cloudflare.md`, because it is a point-in-time record that seam
0005 cites by digest-stable path and not a living runbook. Required sections:

1. Capture metadata — UTC timestamp, operator, zone id, and the git SHA of the
   capture script used.
2. Proxied-record inventory — name, type, proxied flag, record id.
3. Zone SSL mode at capture, with the read that produced it.
4. `http_config_settings` entry-point ruleset — present or absent, ruleset id,
   and the complete rule list. This list is the transcription source for seam
   0005 and the rollback baseline.
5. Page-rule surface — the union of both status reads, with SSL-setting actions
   called out.
6. Token capability result — `CONFIRMED-WRITE`, `CONFIRMED-NO-WRITE`,
   `CONFIRMED-DESYNC`, or `UNRESOLVED`, and which of D1's steps produced it.
7. A single machine-greppable verdict line, exactly one of
   `DECISION: import-and-preserve`, `DECISION: create-fresh`, or
   `DECISION: unresolved-blocked`.
8. Rollback baseline — what must be restored if seam 0005's apply goes wrong.

Branch mapping, both pre-authorized so the outcome cannot force a re-plan:

- Entrypoint read returns 200 ⇒ `DECISION: import-and-preserve`.
- Entrypoint read returns 404 **and** step 3 returned 200 ⇒
  `DECISION: create-fresh`.
- Any other combination ⇒ `DECISION: unresolved-blocked`; OQ-1 stays open and
  seam 0005 does not start.

A `CONFIRMED-NO-WRITE` or `CONFIRMED-DESYNC` token result does not change the
create-vs-import verdict. It blocks seam 0005 and routes to the out-of-band
token action named in non-scope.

### Evidence directory (not committed)

Raw JSON responses land in `.seams/RL-412/evidence/0004/`, ignored via
`.gitignore:7`. `git add -f` overrides an ignore, so this seam never uses it.
Every stage in this seam uses an explicit pathspec, never `git add -A` or
`git add .`, because the untracked root `preflight.sh` would otherwise be
staged.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Read-only capture helper and its offline self-test, no live call yet | `scripts/cloudflare-preflight.sh`, `scripts/cloudflare-preflight-test.sh` | `shellcheck scripts/cloudflare-preflight.sh scripts/cloudflare-preflight-test.sh && bash scripts/cloudflare-preflight-test.sh` |
| c2 | Decision record from the single live capture, with OQ-1 and the token verdict resolved | `docs/runbooks/cloudflare-ch004-preflight.md` | `bash scripts/cloudflare-preflight-test.sh --audit docs/runbooks/cloudflare-ch004-preflight.md` |

## Production Deploy Safety

No file under `infra/` changes, so `scripts/affected.mjs:119-136` never routes a
`deploy-web` or `infra` reason and the merge to `main` cannot trigger the
staging deploy plan-and-apply. `docs/**` matches nothing in
`scripts/affected.mjs:150-165`. Neither script name starts with `deploy-`, so
neither is a deploy input. Net CI reasons for this seam: none. No strict SSL
mode reaches the zone in any form, per Locked Decision 5.

## Test Plan

Offline self-test cases in `scripts/cloudflare-preflight-test.sh`, names and
expected outcomes only:

- `rejects_token_in_argv` — exits non-zero and captures nothing.
- `every_curl_call_starts_with_dash_q` — passes only when no invocation omits it.
- `no_mutating_curl_flag_present` — fails on any `-X`, `-d`, `--data`, `-T`, or
  `--upload-file`.
- `token_absent_from_argv_and_captures` — no capture file and no shimmed argv
  record contains the token.
- `aws_placeholder_value_fails_closed` — a single-space secret yields
  `CONFIRMED-DESYNC` and a non-zero exit.
- `jq_success_false_aborts` — first failed assertion stops the run non-zero.
- `entrypoint_404_without_read_proof_is_unresolved` — yields
  `DECISION: unresolved-blocked`.
- `entrypoint_404_with_read_proof_is_create_fresh`.
- `entrypoint_200_is_import_and_preserve` — ruleset id and full rule list
  captured.
- `pagerules_read_twice` — fails when only one status was requested.
- `pass_line_only_on_full_success`.

`--audit` cases over the committed record:

- `exactly_one_decision_line` — precisely one of the three verdict tokens.
- `record_has_all_eight_sections`.
- `no_token_material_committed` — no token value, no verify `id`, no policy
  JSON, no Terraform plan content.
- `root_preflight_still_untracked` — `git status --porcelain` still reports the
  untracked root `preflight.sh`.
- `no_infra_path_in_diff`.

Verification per **Verification Policy**: the two slot commands in Planned
Commits, run verbatim by `seams verify --seam 0004 --slot c1|c2`. Both are
offline and neither touches the zone. Slow-path verification is not
recommended; no runtime code changes, and the only live interaction is the
one operator-run capture, which is itself the seam's subject and cannot be
replayed by a verifier without re-hitting production.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A `~/.curlrc` injects a method, body, or redirect into a capture call | A mutating request reaches the prod zone; outage-class | Agent must check instructions | Addressed — `-q` first on every invocation, asserted by `every_curl_call_starts_with_dash_q` |
| Implementer stages with `git add -A` or `git add .` | Untracked root `preflight.sh` is committed; scope excess | Agent may decide | Addressed — explicit pathspecs only, asserted by `root_preflight_still_untracked` |
| 404 on the entrypoint read read as absence | create-fresh locked in against an existing ruleset; seam 0005 deletes every rule it does not transcribe | Agent must confirm with user | Addressed — D4 |
| Only one page-rule status read | A disabled SSL-action page rule is missing from the baseline and later overrides the configuration rule | Agent may decide | Addressed — two status reads, asserted by `pagerules_read_twice` |
| AWS token copy is stale or placeholder | Write verdict describes a token the deploy never uses | Agent must confirm with user | Addressed — D2, `CONFIRMED-DESYNC` fails closed |
| Token value or verify `id` reaches a committed file | Production credential material in git history | Agent must check instructions | Addressed — D5, asserted by `no_token_material_committed` |
| Raw captures force-added out of `.seams/` | Unredacted zone state committed | Agent may decide | Addressed — `git add -f` never used |
| Dashboard step skipped and write grant assumed | Seam 0005 plans an apply the token cannot perform, discovered at prod apply time | Agent must confirm with user | Addressed — verdict must be one of four explicit values, `UNRESOLVED` blocks 0005 |
| Ruleset rule list captured incompletely | Seam 0005's transcription drops a rule and Terraform deletes it on apply | Agent must confirm with user | Addressed — `action`, `expression`, and `action_parameters` captured per rule |
| Operator runs the capture before the Tier 3 human gate | Unapproved production access | Agent must ask user what to do | Addressed — Tier Rationale and Gates |

## Dependencies

- Seam 0003 committed.
- Tier 3 reviewer approval and the `/discuss` human plan approval recorded
  before any live Cloudflare call.
- Operator AWS access to `relayhq-prod/cloudflare-api-token`. This checkout
  resolves to `arn:aws:iam::731408225964:user/admin`, the prod account.
- Operator Cloudflare dashboard access for the D1 permission read.
- Local `shellcheck`, `jq`, and curl 8.7.1. CI runs no shellcheck, so the slot
  commands are the only place it runs.
