---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "Cloudflare preflight decision gate for relayhq.io"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the seam executes against the live production zone with a production secret, and the secrets-domain risk flag forces the Tier 3 floor regardless of the docs-only diff."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "feat/rl412-ch-004-cf-preflight-gate"
pr_strategy: "independent seam PRs to main"
seam_pr_shape: independent_pr
merge_strategy: "Independent to main — branch from origin/main, PR targets main"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "OQ-1 is seam-blocking: no create-vs-import decision and no strict-mode Terraform mechanics may be chosen until the zone's ruleset, page-rule, and SSL surface is inventoried. This seam exists to produce that evidence and freeze it into a durable decision record, so the follow-on Tier 3 seam 0005 plans against facts instead of guesses."
summary: "Capture a read-only inventory of zone relayhq.io plus a non-mutating test of the prod Cloudflare token, and commit the resulting create-vs-import decision as a durable record."
key_points:
  - "Both OQ-1 outcomes are pre-authorized here, so neither result forces a re-plan."
  - "A 404 on the entrypoint read is auth-ambiguous and is never read as 'absent' without a passing read control."
  - "Read-only discipline is proven by an offline self-test against a shimmed curl before any prod credential is used."
depends_on: ["0003"]
expected_files:
  - scripts/cf-preflight-inventory.sh
  - scripts/cf-preflight-inventory-test.sh
  - docs/runbooks/cloudflare-strict-ssl-preflight.md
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

# Seam Plan: 0004 - Cloudflare preflight decision gate for relayhq.io

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

This seam takes a complete read-only picture of what is already configured on the
production `relayhq.io` zone, tests what the production Cloudflare token can
actually do, and writes both down as a permanent decision record. It settles the
one question blocking the strict-SSL work: whether the zone already has a
configuration-rules entry point that must be preserved, or none, so a fresh one
can be created. Nothing about the zone changes and no user or operator sees any
behavior difference — every call is a read, and the deliverable is a committed
document plus two operator scripts.

**Tier 3 appendix.** The risky act is not a diff: it is pointing a live
production Cloudflare API token at the production zone from an operator machine
whose AWS identity is already `arn:aws:iam::731408225964:user/admin`. The
Proposed Code Changes entry carrying it is `scripts/cf-preflight-inventory.sh`,
specifically its single `cf_get()` call site, which is the only function in the
seam permitted to invoke `curl`. Blast radius if that contract breaks: a mutating
call against the entry-point ruleset would clobber the zone's live configuration
rules, because a zone holds at most one entry-point ruleset per phase. Out of
scope: any `infra/*.tf` change, any `terraform apply`, any zone-wide SSL mode
change, and the strict-mode Terraform itself.

## Discovery Summary

The Context Pack establishes five findings that shape this plan.

`GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint` returns 404 both for a
missing entrypoint ruleset and for some authorization failures, and Cloudflare's
published schema documents only a generic 4XX. A bare 404 therefore cannot answer
OQ-1.

`GET /zones/{zone_id}/pagerules` takes a `status` filter that defaults to a single
status value, so one unfiltered read returns only rules of that one status. Page
rules take precedence over configuration rules and legacy page rules support an
SSL setting action. A `disabled` page rule with an SSL action is invisible to a
default read and is a latent override of seam 0005's configuration rule.

Terraform manages every rule of a ruleset it declares, and a rule omitted from
configuration is deleted on apply. The rollback baseline is only useful if it is
rule-complete.

`GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups` are tagged
`API Tokens Read`, a user-scoped permission, and a zone-scoped token carries no
user-scoped permissions. Policy introspection is therefore expected to fail for
the token under test, which removes the obvious route to proving the grant.

`docs/runbooks/cloudflare.md` lines 51-65 state the GitHub environment secrets are
the provider authentication for the apply and the AWS copies are not. The AWS copy
at `relayhq-prod/cloudflare-api-token` was created with a single-space placeholder
and populated out of band, and the runbook does not record whether it has been
synchronized since. A test run against the AWS copy is not automatically a test of
what the deploy uses.

Two repo surprises matter. The untracked root-level `preflight.sh` from CH-002 is
not ignored, so `git add -A` or `git add .` would stage it into this seam.
`.gitignore:7` ignores `.seams/`, which makes that directory the safe home for raw
capture output.

## Seam Boundary

- **Smallest slice now**: two commit slots. Slot `c1` adds
  `scripts/cf-preflight-inventory.sh` and its offline self-test
  `scripts/cf-preflight-inventory-test.sh`, with no prod contact of any kind. Slot
  `c2` runs the script against the live zone and commits
  `docs/runbooks/cloudflare-strict-ssl-preflight.md` carrying the inventory, the
  rollback baseline, the create-vs-import decision, and the token-test result.
- **Checklist coverage**: CH-004, partially. This seam covers the preflight
  decision gate only.
- **Explicit non-scope**: the hostname-scoped configuration rule, its
  `cloudflare_ruleset` Terraform, its tfvars gate, and its prod apply, all
  deferred to seam 0005; importing the existing ruleset into Terraform state, which
  is state mutation owned by the seam that manages the ruleset; any zone-wide SSL
  mode change, permanently forbidden by Locked Decision 5; CH-005 origin redirect,
  CH-006 ALB SG lockdown, and the CH-007 runbook sweep beyond this baseline;
  rotating, re-scoping, or creating any Cloudflare API token, which is an
  out-of-band operator action; and the untracked root `preflight.sh`, which is not
  seam-owned and is neither staged, modified, nor deleted.
- **Why this is not smaller**: the inventory and the token test cannot be split.
  The entrypoint read's 404 is auth-ambiguous, so the create-vs-import decision is
  only trustworthy when a passing `Config Settings Read` control was proved in the
  same run against the same token. Splitting them yields a decision whose input
  cannot be distinguished from a permission failure. The slot split is the finest
  legitimate cut: `c1` is reviewable with zero production exposure, and `c2` is the
  first moment a prod credential is required.

## Tier Rationale and Gates

- **Tier evidence**: the scope declared provisional Tier 2, and the diff really is
  docs plus two scripts with no runtime code. Tier 2 in **Approval Tiers** covers
  changes that alter no behavior, and Locked Decision 7 permits a Tier 2 argument
  only when the seam "verifiably changes no live behavior". The word that fails
  here is *verifiably*. Read-only discipline in this seam is enforced by procedure,
  not by tooling: nothing in CI can prove the operator's live run issued only GETs,
  because CI runs no shellcheck and no job references `*-test.sh`. Separately, the
  `prod-cloudflare-token-secret-handling` flag puts this seam in the secrets domain,
  where Tier 3 floors apply regardless of the declared tier. Final tier: 3.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before
  implementation, and that approval covers the declared two-slot list. Reviewer
  approval of the report plus a `/discuss` human approval before the final commit
  and any publication. Slot `c1` is a local-only work product sanctioned by the
  approved slot list; nothing is pushed before the report gate. The human plan
  approval is the authorization for the live prod run in `c2` — no live call is
  issued before it is recorded.
- **Risk alignment**: the matrix below is dominated by one scenario, accidental
  mutation of a live zone object, and one secret-handling scenario. Both belong to
  the same act — running one script against prod with one token — so the seam is
  not high-tier because independent concerns were bundled, and splitting further
  would not lower either risk.

## Design Decisions

### Final tier: 3 rather than the scope's provisional 2

- **Options considered**: hold Tier 2 on the strength of a docs-and-scripts diff;
  escalate to Tier 3.
- **Approach chosen**: Tier 3, with `requires_human_approval: true`.
- **Rationale**: Locked Decision 7's Tier 2 carve-out is conditioned on
  *verifiable* absence of live behavior change, and the live-run half of this seam
  is unverifiable after the fact by any repo artifact. The secrets-domain flag
  independently forces the floor. Holding Tier 2 would put the first live prod
  credential use behind an automatic gate, which is exactly the gate the seam's
  own risk flags exist to prevent.

### Read-only enforcement lives in one committed script, not in inline runbook commands

- **Options considered**: inline the `curl` commands in the decision record and
  have the operator paste them; add a root-level script beside the untracked
  `preflight.sh`; add a committed helper under `scripts/`.
- **Approach chosen**: a committed helper `scripts/cf-preflight-inventory.sh`, plus
  an offline self-test `scripts/cf-preflight-inventory-test.sh`.
- **Rationale**: `read-only-discipline-enforced-by-procedure-not-by-tooling` is a
  named risk flag, and pasted commands leave it a promise. A script with a single
  `curl` call site converts the promise into an assertion an offline test can make
  before any prod credential exists. The pattern already exists in this repo:
  `scripts/prod-db-dump.sh` and `scripts/analytics-smoke.sh` are committed operator
  helpers with a docstring header, `set -euo pipefail`, and a usage block, and
  `scripts/kill-ports-test.sh` is an offline self-test that shims executables into a
  `fake_bin` directory prepended to `PATH` and asserts exit codes with no live
  dependency. The root-level option loses because it collides with the untracked
  `preflight.sh` the boundary forbids touching. CI cost is nil:
  `scripts/affected.mjs:150-165` matches `scripts/` only as `scripts/deploy-*.sh`,
  and no other `scripts/` path appears anywhere in `affected.mjs`. Neither new file
  may be named `deploy-*`.

### Every `curl` invocation passes `-q` first and goes through one wrapper

- **Options considered**: ordinary `curl` invocations at each call site; a single
  `cf_get()` wrapper.
- **Approach chosen**: `cf_get()` is the only function permitted to invoke `curl`,
  and it pins `-q` as the first command-line option, an explicit GET method, and
  `--fail-with-body -sS`.
- **Rationale**: `curl` reads `~/.curlrc` on startup unless `-q` is the first
  option, and a curlrc can inject URLs, methods, request bodies, and redirects. On
  an operator machine with a hostile or merely stale curlrc, a plain `curl` in this
  seam is a possible write against the prod zone. One wrapper makes the property
  testable in a single place. `--fail-with-body -sS` matches the fail-closed shape
  CH-002's probe already used.

### The prod token is never passed in argv

- **Options considered**: `-H "Authorization: Bearer $TOKEN"` on the command line;
  an exported environment variable expanded into a header argument; the token read
  on stdin and supplied to `curl` through a stdin-fed config, the same config-file
  mechanism `~/.curlrc` uses.
- **Approach chosen**: read on stdin, supplied through a stdin-fed config.
- **Rationale**: `scripts/prod-db-dump.sh` reads the DB password from stdin and
  states the reason in its own comment — "argv is world-readable via ps". Both
  rejected options place the expanded secret in the process command line. The
  script also sets no `-x` trace and never echoes the token variable.

### The token under test is identified before it is tested

- **Options considered**: test the AWS Secrets Manager copy and treat it as
  `PROD_CLOUDFLARE_API_TOKEN`; require the operator to supply the token value out
  of band; do both and compare.
- **Approach chosen**: do both and compare, by calling `GET /user/tokens/verify`
  with each candidate and comparing the returned token `id`.
- **Rationale**: `docs/runbooks/cloudflare.md` lines 51-65 state the GitHub
  environment secrets are the provider authentication for the apply and the AWS
  copies are not, GitHub environment secrets cannot be read back through any API,
  and the AWS copy was created with a single-space placeholder with no recorded
  synchronization since. Testing the AWS copy alone can therefore certify a token
  the apply will never use. `GET /user/tokens/verify` is callable with the token
  under test itself and returns that token's `id` and `status`, so identity can be
  compared without printing either secret. If the operator cannot produce the
  GitHub secret's value, the run still proceeds and the record states
  `token_identity: aws-copy-unusable` or `diverges-from-aws-copy`, and states
  explicitly that the permission result binds the AWS copy only.

### The write permission is tested as far as non-mutating calls allow, and no further

- **Options considered**: `GET /user/tokens/{token_id}` policy introspection; a
  `terraform plan` with the full prod variable set; a real write against the zone;
  a bounded combination of liveness, read control, and best-effort introspection.
- **Approach chosen**: the bounded combination, with three pre-authorized verdicts.
- **Rationale**: policy introspection is tagged `API Tokens Read`, a user-scoped
  permission that a zone-scoped token does not carry, so it is expected to fail and
  cannot be the test. A real write is forbidden by the boundary. `terraform plan`
  loses on two independent grounds: exercising the ruleset resource requires adding
  an `infra/*.tf` resource, which the boundary names as detectable scope excess, and
  a plan issues reads, so it exercises `Config Settings Read` and never
  `Config Settings Write`. It would raise plan-file sensitivity under Locked
  Decision 6 and local prod-credential exposure while proving nothing the cheaper
  reads do not. The honest conclusion is pinned rather than faked: the only
  operations tagged `Config Settings Write` are `PUT .../phases/{phase}/entrypoint`
  and `POST /zones/{zone_id}/rulesets`, both mutating, so `write_permission:
  unprovable-non-mutatingly` is a legitimate recorded outcome. It does not block
  seam 0005; it binds seam 0005 to treat its first write as the test, under Locked
  Decision 6's digest-bound apply, with this seam's rollback baseline in hand.

### A 404 on the entrypoint read is decided against a read control, never alone

- **Options considered**: treat 404 as "no entrypoint ruleset exists"; require a
  paired control read before interpreting it.
- **Approach chosen**: the paired control.
- **Rationale**: the live API returns 404 both for a missing entrypoint ruleset and
  for some authorization failures, and the published schema documents only a
  generic 4XX, so the status code alone is not evidence. The control is a read of
  the zone's ruleset collection, a `Config Settings Read` operation on the same zone
  with the same token. The decision table is pinned below and is the seam's core
  contract.

### Raw capture stays uncommitted; the committed record is rule-complete

- **Options considered**: commit the raw API responses; keep raw responses
  uncommitted and commit only a summary; keep raw responses uncommitted and commit
  a rule-complete transcription.
- **Approach chosen**: raw JSON responses land under `.seams/RL-412/0004-evidence/`
  and are never committed; the record carries a rule-complete transcription plus a
  SHA-256 digest of each raw file.
- **Rationale**: `.gitignore:7` ignores `.seams/`, so raw responses containing full
  API envelopes and token metadata cannot reach the index through `git add -A`.
  A summary-only record loses because Terraform deletes any rule omitted from
  configuration, so a baseline that is not rule-complete is an outage waiting for
  seam 0005. Committing raw envelopes loses because they carry token metadata and
  fields no redaction allowlist has reviewed. Digests make the uncommitted evidence
  tamper-evident and citable from the committed record.

### The decision record is a new file under `docs/runbooks/`

- **Options considered**: append to `docs/runbooks/cloudflare.md`; edit
  `docs/plans/2026-07-24-origin-https-hardening.md`; add a sibling runbook file.
- **Approach chosen**: a new file, `docs/runbooks/cloudflare-strict-ssl-preflight.md`.
- **Rationale**: the approved plan document is immutable and any hand edit makes its
  approvals stale, so the plan doc is not an option. Appending to
  `docs/runbooks/cloudflare.md` loses because that file's published IDs and import
  recipes are referenced by other procedures and a large append raises the chance
  of collateral edits in a Tier 3 diff. A sibling keeps discovery one directory
  away. CI cost is nil either way: `scripts/affected.mjs:150-165` lists specific
  root markdown files for the docs lint reason and nothing under `docs/**` is
  matched, and `scripts/affected.mjs:119-136` routes only files under `infra/` into
  the `deploy-web` and `infra` reasons.

## Proposed Code Changes

### `scripts/cf-preflight-inventory.sh` (new) — CH-004

A fail-closed, read-only operator helper following the repo's existing helper
shape: docstring header, `set -euo pipefail`, usage block. It takes the token on
stdin and writes one JSON file per call into an output directory supplied as its
only argument. It prints an explicit `PASS` line on success, matching CH-002's
probe convention, and exits non-zero on any non-2xx it does not explicitly classify.

Pinned internal contract:

- `cf_get()` is the sole `curl` call site. It pins `-q` as the first option, an
  explicit GET, and `--fail-with-body -sS`. No other function may invoke `curl`.
- No `set -x`. The token variable is never echoed, never written to the output
  directory, and never passed in argv.
- Calls issued, in order: `GET /user/tokens/verify`; the zone ruleset collection
  read used as the `Config Settings Read` control;
  `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint`;
  `GET /zones/{zone_id}/pagerules?status=active`;
  `GET /zones/{zone_id}/pagerules?status=disabled`; the zone DNS-record list read;
  the zone SSL-setting read; and one best-effort `GET /user/tokens/{token_id}`
  whose failure is recorded and does not abort the run.
- The two `pagerules` reads are separate calls with explicit distinct `status`
  values. An unfiltered `pagerules` read is not permitted, because the endpoint's
  `status` filter defaults to a single status value.
- Zone ID `8b31c6f0d9a24e7f5c08b2ad61e97f43` and account ID
  `2f7e04c9b1a8d3562e90f4c7a8d1b30e` come from `docs/runbooks/cloudflare.md`, which
  already publishes both.
- Classification is emitted as machine-readable lines, not left to the operator's
  reading of raw JSON.

Entrypoint classification is the seam's core contract:

```
control 2xx  + entrypoint 2xx  -> entrypoint_ruleset: present     -> decision: import-and-preserve
control 2xx  + entrypoint 404  -> entrypoint_ruleset: absent      -> decision: create-fresh
control non-2xx (any status)   -> entrypoint_ruleset: inconclusive-> decision: BLOCKED
control 2xx  + entrypoint other-> entrypoint_ruleset: inconclusive-> decision: BLOCKED
```

`present` maps to import-and-preserve unconditionally, including a ruleset with
zero rules, because a zone holds at most one entry-point ruleset per phase, so
creating a second is impossible and declaring one fresh would clobber the existing
object. `BLOCKED` is a terminal outcome for this seam: the record is still written,
no create-vs-import decision is claimed, and seam 0005 stays blocked pending the
out-of-band token action that is out of this seam's scope.

### `scripts/cf-preflight-inventory-test.sh` (new) — CH-004

An offline self-test with no live dependency, following `scripts/kill-ports-test.sh`:
build a temp dir, shim `curl` as a fake executable in a `fake_bin` directory
prepended to `PATH`, drive the script with scripted response fixtures, and assert
exit codes, output lines, and the recorded argv of every shimmed call. Named
`*-test.sh` deliberately: no job in `.github/`, `package.json`, or `affected.mjs`
references `*-test.sh`, so it stays out of CI.

### `docs/runbooks/cloudflare-strict-ssl-preflight.md` (new) — CH-004

The durable decision record. It opens with a fixed machine-checkable decision block
so the verdict is greppable and cannot drift into prose:

```
entrypoint_ruleset: present | absent | inconclusive
ruleset_id: <id> | none
decision: import-and-preserve | create-fresh | BLOCKED
write_permission: confirmed-by-policy | unprovable-non-mutatingly | absent
token_identity: matches-aws-copy | diverges-from-aws-copy | aws-copy-unusable
zone_ssl_mode: <value returned verbatim>
captured_at_utc: <timestamp>
```

Body sections, all required:

1. **Rollback baseline — entry-point ruleset.** Every rule of the
   `http_config_settings` entrypoint if present, in order, each with its index,
   `action`, `expression`, and `action_parameters`. Rule-complete or the seam is not
   done, because Terraform deletes any rule omitted from configuration.
2. **Rollback baseline — page rules.** Both the `active` and the `disabled` list,
   each rule's targets and actions, with any legacy SSL setting action called out
   explicitly. Page rules take precedence over configuration rules, so an SSL action
   here would override seam 0005's rule.
3. **Proxied-record inventory.** The proxied records `app`, `api`, `metrics`,
   `staging`, and `downloads.relayhq.io`, with proxied status and record IDs, which
   `docs/runbooks/cloudflare.md` already publishes for its `terraform import`
   recipes.
4. **Zone SSL mode**, recorded verbatim, with an explicit restatement that Locked
   Decision 5 permanently forbids changing it.
5. **Terraform-side statement**: whether `infra/` already declares a
   `cloudflare_zone_setting` for this zone's SSL mode. This is a repo read, and it
   matters because a zone-wide flip would otherwise be one value edit away.
6. **Token test result**, with the calls issued, their statuses, the verdict, and
   what the verdict binds.
7. **Call log**: every request issued, with method and path, so a reviewer can
   confirm each one is a GET.
8. **Evidence digests**: the SHA-256 of each raw capture file under
   `.seams/RL-412/0004-evidence/`.
9. **Hand-off to seam 0005**: the decision, the `ruleset_id` if importing, and the
   import syntax that applies,
   `terraform import cloudflare_ruleset.example 'zones/<zone_id>/<ruleset_id>'`.

Redaction is an allowlist, not a denylist. Only the fields enumerated in sections
1-8 are transcribed. Zone ID, account ID, DNS record IDs, and the ruleset ID are
commit-safe: the runbook already publishes the first three, and the ruleset ID is
the same class of identifier and is required by the import recipe. Always excluded
from the commit: the token value, the token `id` and any token metadata, any full
API response envelope, any DNS record `content` value, and any Terraform plan
output, which Locked Decision 6 forbids committing or pasting. A field that must be
excluded but is needed for restore is written as `[REDACTED:<field>]` — and if that
would make the baseline restore-insufficient, the implementer stops and asks,
because an incomplete baseline is worse than a delayed one.

No `infra/**` file is added or changed. No `.tf`, no tfvars, no state.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Read-only inventory helper and its offline self-test; no prod contact | `scripts/cf-preflight-inventory.sh`, `scripts/cf-preflight-inventory-test.sh` | `bash scripts/cf-preflight-inventory-test.sh && shellcheck scripts/cf-preflight-inventory.sh scripts/cf-preflight-inventory-test.sh` |
| c2 | Live read-only run and the committed decision record | `docs/runbooks/cloudflare-strict-ssl-preflight.md` | `grep -Eq '^decision: (import-and-preserve\|create-fresh\|BLOCKED)$' docs/runbooks/cloudflare-strict-ssl-preflight.md && git status --porcelain preflight.sh \| grep -qx '?? preflight.sh'` |

## Production Deploy Safety

This seam's files route into no deploy. `scripts/affected.mjs:119-136` routes any
changed file under `infra/` into both the `deploy-web` and `infra` CI reasons, and
a `deploy-web` reason on a merge to `main` triggers the staging deploy workflow
with plan and apply. No file under `infra/` is touched, so the merge triggers
neither. `scripts/affected.mjs:150-165` matches `scripts/` only as
`scripts/deploy-*.sh`, and both new scripts are named `cf-preflight-inventory*`, so
they match no reason. Nothing under `docs/**` is matched by the docs lint reason.

Branch from `origin/main`, PR targets `main`; base PR #455 is merged, so the seam
PR is independent and is listed in the base PR's nested stack list.

Staging is path-explicit. `git add` is called with exact paths only. `git add -A`,
`git add .`, and `git add -f` are forbidden in this seam: the first two would stage
the untracked root `preflight.sh` that the boundary reserves, and `git add -f`
would override `.gitignore:7` and commit the raw evidence directory.

## Test Plan

Offline self-test, `scripts/cf-preflight-inventory-test.sh` — assertions and
expected outcomes:

- Every shimmed `curl` invocation records `-q` as its first argument. Fails if any
  call omits it or places it later.
- Every shimmed invocation records method GET, and no invocation carries a
  request-body flag.
- The token value supplied on stdin never appears in any recorded argv line.
- A non-2xx from the ruleset collection control classifies as `inconclusive` and
  yields `decision: BLOCKED`, with a non-zero exit.
- Control 2xx plus entrypoint 404 classifies as `absent` and yields
  `decision: create-fresh`.
- Control 2xx plus entrypoint 200 classifies as `present` and yields
  `decision: import-and-preserve`, including when the fixture ruleset has zero
  rules.
- The `pagerules` endpoint is called exactly twice, once with `status=active` and
  once with `status=disabled`.
- A failing `GET /user/tokens/{token_id}` is recorded as
  `write_permission: unprovable-non-mutatingly` and does not abort the run.
- Mismatched token `id` values between the two `verify` calls yield
  `token_identity: diverges-from-aws-copy`.

Static checks: `shellcheck scripts/cf-preflight-inventory.sh
scripts/cf-preflight-inventory-test.sh`. Shellcheck is present locally and CI runs
none, so this is the only place the check happens.

Live-run verification, slot `c2`, after the human plan approval is recorded:

- The record's call log lists every request with method and path, and every entry
  is a GET.
- `git status --porcelain` still shows `?? preflight.sh` untracked.
- `git diff --cached --name-only` equals exactly
  `docs/runbooks/cloudflare-strict-ssl-preflight.md`.
- `git diff --check` and `git diff --cached --check` are clean.
- No path under `.seams/` or `infra/` appears in the staged set.

Slow-path verification: none exists for this seam and none is recommended. There is
no `terraform plan`, no `terraform apply`, and no end-to-end suite that could
exercise a read-only inventory. The offline self-test is the strongest available
signal and it runs on every slot.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A `curl` invocation without `-q` picks up a `~/.curlrc` that injects a method or body | A write reaches the prod zone; the single entry-point ruleset is clobbered; outage-level | Agent must check instructions | Addressed — one `cf_get()` call site pins `-q` first, asserted by the offline self-test before any prod credential is used |
| A 404 on the entrypoint read is read as "absent" when it was an authorization failure | Seam 0005 creates a fresh ruleset over an existing entry point and deletes its live rules | Agent must confirm with user | Addressed — the paired read control makes `absent` reachable only with a 2xx control; every other combination is `BLOCKED` |
| The `pagerules` list is read once and returns only one status | A `disabled` page rule with an SSL action stays invisible and later overrides seam 0005's configuration rule | Agent may decide | Addressed — two explicit reads, `status=active` and `status=disabled`, asserted by the self-test |
| The rollback baseline omits a rule of the existing entrypoint ruleset | Seam 0005's apply deletes the omitted rule, since Terraform deletes rules omitted from configuration | Agent must ask user what to do | Addressed — the record is rule-complete or the implementer stops; redaction that breaks restore-sufficiency is an explicit stop condition |
| The token tested is the AWS copy, which is stale or still the single-space placeholder | The record certifies a token the apply never uses; seam 0005 fails at apply time with a permission error | Agent must confirm with user | Addressed — `verify` token `id` comparison, with `token_identity` recorded as one of three pre-authorized values |
| The token appears in argv and is captured by `ps` or shell history | Prod zone credential disclosure | Agent must check instructions | Addressed — stdin only, stdin-fed config, no `set -x`, per `scripts/prod-db-dump.sh`'s stated reason |
| `git add -A` stages the untracked root `preflight.sh` | Boundary violation; a non-seam-owned file ships in a Tier 3 PR | Agent may decide | Addressed — path-explicit staging, plus the `?? preflight.sh` assertion in slot `c2`'s verification |
| Raw API responses reach the index | Token metadata and unreviewed fields are published | Agent may decide | Addressed — capture lands under `.seams/`, ignored by `.gitignore:7`; `git add -f` forbidden |
| `write_permission` resolves to `unprovable-non-mutatingly` | No non-mutating call proves `Config Settings Write`; the grant stays untested until seam 0005's first write | Agent must confirm with user | Deferred to seam 0005 — pre-authorized outcome; seam 0005 treats its first write as the test under Locked Decision 6's digest-bound apply |
| The operator cannot obtain the GitHub environment secret's value | The permission result binds only the AWS copy | Agent must confirm with user | Addressed — the record states the binding explicitly rather than implying broader coverage |

## Dependencies

- Seam 0003 committed.
- The Tier 3 `/discuss` human plan approval recorded before slot `c2` — it is the
  authorization for the live prod run, not just a process gate.
- An operator able to supply the `PROD_CLOUDFLARE_API_TOKEN` value out of band, or
  an explicit acceptance that the run binds the AWS copy at
  `relayhq-prod/cloudflare-api-token` only.
- Local `curl`, `jq`, and `shellcheck`. `terraform` and `aws` are not used against
  the zone; the only AWS call is the read of the secret copy.
