---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "CH-004 Cloudflare preflight decision gate"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the seam executes against the live production zone with a production secret, and read-only discipline is enforced by procedure rather than by tooling, so the human plan gate is the control that authorizes the command surface."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "feat/rl412-ch004-cf-preflight-gate"
pr_strategy: "independent_pr"
seam_pr_shape: "independent_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main; base PR #455 already merged"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "OQ-1 is seam-blocking and Locked Decision 5 requires the CH-004 preflight to be a completed decision gate before strict-mode mechanics are chosen. This seam exists so that seam 0005 inherits a locked create-vs-import decision, a full rollback baseline of the zone's existing configuration surface, and a recorded token-capability verdict, instead of stating mechanics in a Tier 3 plan a human approves before the deciding evidence exists."
summary: "Capture the zone's proxied-record, SSL-mode, page-rule and entry-point-ruleset surface with read-only calls, test the prod token's capability without mutating anything, and commit the resulting decision record that binds seam 0005."
key_points:
  - "Both OQ-1 outcomes are pre-authorized here: EXISTS binds seam 0005 to import-and-preserve, ABSENT binds it to create-fresh, and a bare 404 is AMBIGUOUS rather than absence."
  - "No terraform command runs, no infra/*.tf file is touched, and every curl invocation starts with -q so ~/.curlrc cannot convert a read into a write."
  - "Raw API responses stay untracked under .seams/; only redacted derived facts reach git."
depends_on: ["0003"]
expected_files:
  - scripts/cf-preflight-ch004.sh
  - scripts/cf-preflight-ch004-test.sh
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
created_at: "2026-07-27"
---

# Seam Plan: 0004 - CH-004 Cloudflare preflight decision gate

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Inspects the production Cloudflare zone for relayhq.io and writes down what is
already configured there, without changing anything.

Needed now because the strict-SSL work cannot pick its mechanics until someone
knows whether the zone already has an entry-point configuration ruleset, and
what page rules and DNS records would be affected. That question is recorded as
seam-blocking, and the answer decides whether the next seam creates a new
ruleset or adopts the existing one.

Nothing user-visible changes. No Cloudflare object is created, updated, or
deleted, and the zone-wide SSL mode is read but never written.

**Tier 3 detail.** The risky change is running fail-closed HTTPS probes against
the live production zone while holding `PROD_CLOUDFLARE_API_TOKEN`. The Proposed
Code Changes entry carrying it is `scripts/cf-preflight-ch004.sh`. Blast radius
if the read-only contract fails: an accidental write to the single
`http_config_settings` entry-point ruleset or to the zone SSL mode would change
origin connection behavior for every proxied hostname at once. Out of scope:
the configuration rule itself, any Terraform state change, and any apply.

## Discovery Summary

- `docs/runbooks/cloudflare.md` already publishes zone id
  `8b31c6f0d9a24e7f5c08b2ad61e97f43`, account id
  `2f7e04c9b1a8d3562e90f4c7a8d1b30e`, and all five DNS record IDs. Those
  identifiers are therefore not new exposure when they appear in a committed
  decision record.
- The runbook names five proxied records: `app`, `api`, `metrics`, `staging`,
  and `downloads.relayhq.io`.
- The runbook states the deploy workflow authenticates the Terraform Cloudflare
  provider with the GitHub environment secret `PROD_CLOUDFLARE_API_TOKEN`, and
  that "The AWS copies are not provider authentication for the same apply". The
  AWS copy at `relayhq-prod/cloudflare-api-token` was created with a
  single-space placeholder, and the runbook does not record whether it has been
  synchronized since. GitHub environment secrets cannot be read back through any
  API. Consequence: the token under test must come from the same out-of-band
  source used to set the GitHub environment secret, or the verdict binds
  nothing.
- `GET /zones/{zone_id}/pagerules` takes a `status` filter defaulting to a
  single status value, so one unfiltered read returns only `active` or only
  `disabled` rules. Page rules take precedence over configuration rules and
  legacy page rules support an SSL setting action. A missed `disabled` rule that
  someone later re-enables would silently override seam 0005's work.
- `GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint` returns 404 both for
  a missing entry-point ruleset and for some authorization failures, and the
  published schema documents only a generic 4XX. A 404 is therefore not evidence
  of absence.
- Zone-ruleset reads are tagged `Config Settings Read`; the writes
  `PUT .../phases/{phase}/entrypoint` and `POST /zones/{zone_id}/rulesets` are
  tagged `Config Settings Write`. Holding Read does not imply holding Write.
- Token introspection is user-scoped. `GET /user/tokens/{token_id}` and
  `GET /user/tokens/permission_groups` are tagged `API Tokens Read`, and a
  zone-scoped token carries no user-scoped permissions. The authoritative
  policy read is therefore expected to fail for a correctly scoped prod token.
- `scripts/affected.mjs:119-136` routes any changed file under `infra/` into
  both the `deploy-web` and `infra` CI reasons, and a `deploy-web` reason on a
  merge to `main` triggers the staging deploy workflow. `affected.mjs:150-165`
  matches only specific root markdown files for docs lint, and the only
  `scripts/` entries anywhere in `affected.mjs` are `scripts/deploy-*.sh`.
  Nothing under `docs/**` is matched. A non-`deploy-` script and any `docs/`
  file therefore trigger no CI reason.
- `scripts/prod-db-dump.sh` reads the DB password from stdin, with the comment
  "argv is world-readable via ps". That is the established local pattern for
  handling a production credential in an operator helper.
- `scripts/kill-ports-test.sh` is an offline self-test that shims `lsof` and
  `ps` as fake executables in a `fake_bin` directory prepended to `PATH` and
  asserts exit codes with no live dependency. No job in `.github/`,
  `package.json`, or `affected.mjs` references `*-test.sh`.
- `curl` reads `~/.curlrc` on startup unless `-q` is the first command-line
  option, and a curlrc can inject URLs, methods, request bodies, and redirects.
  This is the only mechanism in the pack by which a read-shaped invocation can
  become a write.
- An untracked root-level `preflight.sh` from CH-002 exists and is not ignored,
  so `git add -A` or `git add .` would stage it. `.gitignore:7` ignores
  `.seams/`, and `git add -f` overrides an ignore.
- `aws sts get-caller-identity` on this checkout returns the prod account
  `arn:aws:iam::731408225964:user/admin`.

## Seam Boundary

- **Smallest slice now**: two commits. `c1` adds a read-only inventory script
  and its offline self-test. `c2` adds the durable decision record produced by
  running that script once against the production zone, plus a one-line cross
  reference from the existing Cloudflare runbook.
- **Checklist coverage**: contributes the preflight decision gate half of
  CH-004.
- **Explicit non-scope**: the hostname-scoped configuration rule, its
  `cloudflare_ruleset` Terraform, its tfvars gate, and its prod apply, all
  deferred to seam 0005; importing the existing ruleset into Terraform state;
  any terraform apply or plan-file authorization gate; any zone-wide SSL mode
  change; making `downloads.relayhq.io` strict-valid; CH-005 origin redirect;
  CH-006 ALB SG lockdown; the wider CH-007 runbook sweep; rotating, re-scoping,
  or creating any Cloudflare API token; and the untracked root `preflight.sh`,
  which is not seam-owned and is neither staged, modified, nor deleted.
- **Why this is not smaller**: the decision record cannot be written before the
  script runs, and the script has no reviewable value without the record it
  feeds. Splitting further would leave a committed prod-touching script with no
  recorded outcome.

## Tier Rationale and Gates

- **Tier evidence**: the diff is docs plus two shell files and changes no
  runtime code, which reads as Tier 2 under **Approval Tiers**. Locked Decision
  7 allows Tier 2 only where a seam "verifiably changes no live behavior". Here
  the read-only property is a property of the procedure, not of the tooling: no
  mechanism outside the script's own flags prevents a write. That is the
  `read-only-discipline-enforced-by-procedure-not-by-tooling` flag, and it
  removes the "verifiably" clause. Combined with the
  `prod-cloudflare-token-secret-handling` secrets-domain flag, the seam is
  Tier 3.
- **Gate impact**: reviewer approval, then a `/discuss` human approval of this
  plan before implementation begins; that approval covers the declared two-slot
  list in Planned Commits. After implementation, report-reviewer approval and a
  second `/discuss` human approval before the final commit and any publication.
  The human plan gate is the substantive control: it authorizes the exact
  command surface that will touch production.
- **Risk alignment**: every row in Identified Risks is a consequence of the same
  two concerns, live-zone reads and prod-token handling. The seam bundles no
  independent concern, so the tier is not inflated by bundling and a split would
  not lower it.

## Design Decisions

### 1. Tracked helper script rather than inline runbook commands

- **Options considered**: (a) commands written inline in the decision record and
  retyped by the operator; (b) a new tracked script under `scripts/`; (c) reuse
  or extend the untracked root `preflight.sh`.
- **Approach chosen**: (b), a new `scripts/cf-preflight-ch004.sh`.
- **Rationale**: option (c) is forbidden — the untracked `preflight.sh` is not
  seam-owned and must not be staged or modified. Option (a) makes the read-only
  contract unreviewable: a reviewer would have to trust that the operator typed
  `-q` first every time, and a mistyped flag against this zone is outage-level.
  A tracked script makes the flag discipline a diff a reviewer can check and a
  self-test can assert. The script also stays runnable by seam 0005 to
  re-confirm the baseline immediately before its apply. The naming constraint is
  hard: `affected.mjs` lists only `scripts/deploy-*.sh`, so a `deploy-`-prefixed
  name would attach this file to deploy inputs.

### 2. No terraform command runs in this seam

- **Options considered**: (a) a `terraform plan` with the full prod variable set
  as the faithful write-permission test, named as a possibility in the scope's
  known unknowns; (b) no terraform at all.
- **Approach chosen**: (b).
- **Rationale**: three independent reasons. First, a plan needs a configuration
  declaring the ruleset, which means adding an `infra/*.tf` resource; the scope
  names that as detectable scope excess, and `affected.mjs:119-136` would route
  it into `deploy-web` and `infra`, triggering the staging deploy on merge to
  `main`. Second, a plan would not answer the question: plan-time provider
  traffic is reads, and `Config Settings Write` is exercised only by
  `PUT .../entrypoint` or `POST /zones/{zone_id}/rulesets` at apply time, so a
  green plan proves `Config Settings Read` and nothing more. Third, Locked
  Decision 6 makes plan files for this zone sensitive artifacts that must not be
  committed or pasted, which adds handling burden for zero added signal.

### 3. Three-valued token-capability verdict

- **Options considered**: (a) require a binary carries/lacks answer before the
  gate closes; (b) record a third `UNPROVEN` value with a pre-bound consequence.
- **Approach chosen**: (b), with the authoritative path attempted first.
- **Rationale**: `GET /user/tokens/verify` is callable with the token under test
  and proves the token is active, but it returns only `id` and `status`, not
  per-zone grants. The reads that do resolve grants,
  `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups`, are
  tagged `API Tokens Read`, and a zone-scoped token carries no user-scoped
  permissions, so they are expected to fail. No remaining non-mutating call
  distinguishes "holds `Config Settings Write`" from "holds only
  `Config Settings Read`". Option (a) would therefore force either a mutation,
  which the boundary forbids, or a re-plan, which the split rationale exists to
  avoid. The policy read is still attempted because it is one read and, when it
  succeeds, it is authoritative. `UNPROVEN` binds seam 0005 to treat its first
  write as the permission test under Locked Decision 6's digest-bound apply.

### 4. A 404 on the entry-point read is AMBIGUOUS, never ABSENT

- **Options considered**: (a) treat 404 as "no entry-point ruleset exists";
  (b) treat 404 as unresolved and escalate to an out-of-band dashboard read.
- **Approach chosen**: (b).
- **Rationale**: the live API returns 404 both for a missing entry-point ruleset
  and for some authorization failures, and the published schema documents only a
  generic 4XX, so the status code alone cannot separate the cases. No other
  zone-ruleset read is available to serve as a positive authorization control.
  Option (a) is the exact path to the `single-entry-point-ruleset-clobber-risk`
  outcome: a zone holds at most one entry-point ruleset per phase, and Terraform
  deletes any rule of a declared ruleset omitted from configuration, so a
  create-fresh decision taken on a misread 404 would drop every existing rule on
  the zone's `http_config_settings` entry point at 0005's apply. A dashboard
  read mutates nothing and stays inside the boundary.

### 5. Raw responses stay untracked; only derived facts are committed

- **Options considered**: (a) commit raw JSON captures as evidence; (b) commit
  a redacted decision record and keep raw captures under the ignored `.seams/`
  tree.
- **Approach chosen**: (b).
- **Rationale**: raw captures include the `/user/tokens/verify` body, which
  carries token metadata, and would make the redaction question a per-file
  judgement forever. Zone id, account id, and the five DNS record IDs are
  already published in `docs/runbooks/cloudflare.md`, so restating them costs
  nothing; token material is categorically different. `.gitignore:7` already
  ignores `.seams/`, which makes the default outcome the safe one, and `git
  add -f` is the only way to defeat it.

### 6. OQ-1's resolution lives in the decision record, not in the plan document

- **Approach chosen**: the plan document at
  `docs/plans/2026-07-24-origin-https-hardening.md` is not edited.
- **Rationale**: the approved plan document is immutable and its approvals bind
  its digest, so an edit would stale them. The decision record is the durable
  artifact, and seam 0005 reads it directly. This is the only reasonable option.

## Proposed Code Changes

### `scripts/cf-preflight-ch004.sh` (new, executable) — CH-004

Operator-run, fail-closed inventory probe. Follows the local operator-helper
shape: docstring header, `set -euo pipefail`, usage block, explicit `PASS` line
on success, matching `scripts/prod-db-dump.sh` and the untracked CH-002 probe.

Pinned contract:

- Token is read from stdin, never from argv, per the "argv is world-readable via
  ps" constraint recorded in `scripts/prod-db-dump.sh`. It is passed to curl
  through a config stream on stdin as a `header = "Authorization: Bearer …"`
  line, never as a `-H` argument, and is never echoed or written to any file.
- Every curl invocation begins with `-q` as the first command-line option, then
  `--fail-with-body -sS`, an explicit GET request method, and a timeout. `-q`
  is mandatory because `~/.curlrc` can otherwise inject URLs, methods, request
  bodies, and redirects.
- Every response is gated on `jq -e '.success == true'` before any field is
  read.
- Output directory is a positional argument defaulting to
  `.seams/RL-412/evidence/0004/`. The script writes nowhere else. It never
  writes under `infra/`, never runs `terraform`, `aws`, or `git`, and issues no
  request with a method other than GET.
- Exit codes: `0` gate complete with a decision recorded; `2` token verify
  failed; `3` entry-point read ambiguous, meaning 404 with no authorization
  control; `4` unexpected non-2xx on any other read; `5` missing prerequisite,
  meaning absent `curl`, absent `jq`, or empty token on stdin.

Reads performed, in order, each capture landing in the output directory:

1. `GET /user/tokens/verify` with the token under test. Captures `status` only.
2. `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups`. Both
   are expected to fail for a zone-scoped token; a failure here is not fatal and
   sets the verdict to `UNPROVEN` per Design Decision 3.
3. `GET /zones/8b31c6f0d9a24e7f5c08b2ad61e97f43/rulesets/phases/http_config_settings/entrypoint`.
   On 200, records the ruleset id and the full ordered rule list. On 404,
   records `AMBIGUOUS` and exits 3 per Design Decision 4.
4. `GET /zones/8b31c6f0d9a24e7f5c08b2ad61e97f43/pagerules?status=active` and the
   same path with `status=disabled`. Both calls are required, because the filter
   defaults to a single status value.
5. One GET per DNS record, using the five record IDs published in
   `docs/runbooks/cloudflare.md`, recording `type` and `proxied` for each.
6. One GET of the zone's SSL mode setting, recording the current value.

The Context Pack does not publish the request paths for reads 5 and 6. The
implementer takes them from Cloudflare's API reference and records the exact URL
used in the capture file. The binding constraints are fixed here: GET only,
`-q` first, fail-closed on `.success`, and no write to the SSL mode under any
circumstance, because Locked Decision 5 permanently forbids a zone-wide SSL mode
change.

### `scripts/cf-preflight-ch004-test.sh` (new) — CH-004

Offline self-test on the `scripts/kill-ports-test.sh` pattern: builds a temp
dir, shims `curl` and `jq` as fake executables in a `fake_bin` directory
prepended to `PATH`, and asserts against canned fixtures with no live
dependency. This converts the procedural read-only contract into an asserted
one. It is not wired into CI, matching the existing `*-test.sh` convention.

### `docs/runbooks/cloudflare-ch004-preflight.md` (new) — CH-004

The durable decision record. Required sections, in order:

1. **Run metadata** — UTC timestamp, operator, script commit SHA, zone id, and
   the token source. The token source must state that the value came from the
   same out-of-band source used to set the GitHub environment secret. If the AWS
   copy at `relayhq-prod/cloudflare-api-token` was used instead, the record
   states that the verdict binds nothing, because the runbook does not record
   whether that copy has been synchronized since it was created with a
   placeholder.
2. **Token capability** — exactly one of `PROVEN_WRITE`, `PROVEN_NO_WRITE`,
   `UNPROVEN`, with the read that produced it.
3. **Entry-point ruleset (OQ-1)** — exactly one of `EXISTS <ruleset_id>`,
   `ABSENT`, `AMBIGUOUS`.
4. **Existing rule surface** — ordered table of index, action, expression, and
   `action_parameters` summary for every rule of the entry-point ruleset. This
   table is the rollback baseline.
5. **Page rules** — every rule from both status reads, with id, status, targets,
   and actions. Any rule carrying an SSL setting action is called out
   explicitly, because page rules take precedence over configuration rules.
6. **Proxied DNS records** — `app`, `api`, `metrics`, `staging`, and
   `downloads.relayhq.io`, each with type and proxied flag.
7. **Zone SSL mode** — the captured value, and the statement that it is never
   changed.
8. **Decision** — exactly one of `CREATE_FRESH` or `IMPORT_AND_PRESERVE`, with
   the single evidence line that forces it.
9. **Binding on seam 0005** — the pre-authorized opening move for the recorded
   outcome, per the branch table below.

Redaction rules, binding on the implementer:

- Permitted in git: zone id, account id, the five DNS record IDs, the
  entry-point ruleset id, rule expressions and actions, page-rule targets and
  actions, DNS proxied flags, and the SSL mode value. The identifiers are
  already published in `docs/runbooks/cloudflare.md`; the ruleset id is required
  by seam 0005 to compose
  `terraform import cloudflare_ruleset.<name> 'zones/<zone_id>/<ruleset_id>'`.
- Forbidden in git: any token value, the token id or status object from
  `/user/tokens/verify`, any policy object from `/user/tokens/{token_id}`, any
  raw response body, any Terraform plan file or excerpt of one, and any AWS
  secret material.
- Raw captures under `.seams/RL-412/evidence/0004/` are never `git add -f`'d.

### `docs/runbooks/cloudflare.md` (edited) — CH-004

Append one cross-reference line pointing to the new decision record. Nothing
else in the runbook changes. Nothing under `docs/**` is matched by
`affected.mjs:150-165`, so this triggers no CI reason.

### Decision branches, both pre-authorized

| OQ-1 outcome | Decision | Binding on seam 0005 |
| --- | --- | --- |
| `EXISTS <id>` | `IMPORT_AND_PRESERVE` | 0005 imports the ruleset into state, then transcribes every rule from the baseline table into configuration before adding the hostname-scoped strict rule. Terraform deletes any rule of a declared ruleset omitted from configuration. |
| `ABSENT` | `CREATE_FRESH` | 0005 declares a new `cloudflare_ruleset` with `kind`, `name`, and `phase`, and one rule carrying `action`, `expression`, and `action_parameters.ssl = "strict"`. No import. |
| `AMBIGUOUS` | none recorded | Gate exits 3. Operator confirms presence or absence by a read-only dashboard check, reruns, and the record is completed with `EXISTS` or `ABSENT`. |

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Read-only inventory script plus its offline self-test | `scripts/cf-preflight-ch004.sh`, `scripts/cf-preflight-ch004-test.sh` | `shellcheck scripts/cf-preflight-ch004.sh scripts/cf-preflight-ch004-test.sh && bash scripts/cf-preflight-ch004-test.sh` |
| c2 | Decision record from the single production run, plus runbook cross reference | `docs/runbooks/cloudflare-ch004-preflight.md`, `docs/runbooks/cloudflare.md` | `bash scripts/cf-preflight-ch004-test.sh && ! grep -qiE 'bearer [a-zA-Z0-9_-]{20,}\|"token_id"\|\.tfplan' docs/runbooks/cloudflare-ch004-preflight.md` |

## Production Deploy Safety

- No file under `infra/` is added or changed, so `affected.mjs:119-136` produces
  no `deploy-web` or `infra` reason and the merge to `main` triggers no staging
  deploy.
- Stage by explicit path only. `git add -A` and `git add .` are forbidden for
  this seam, because the untracked root `preflight.sh` is not ignored and would
  be staged. `git add -f` is forbidden anywhere under `.seams/`.
- No `terraform` invocation and no `aws` write. The checkout's AWS identity is
  the prod account `arn:aws:iam::731408225964:user/admin`, so an accidental
  `aws` write lands in production.
- The production run happens once, by an operator, after the human plan gate.

## Test Plan

Self-test cases in `scripts/cf-preflight-ch004-test.sh`, names and expected
outcomes only:

- `first_arg_is_dash_q` — the curl shim records every invocation; asserts
  argument one is `-q` on all of them. Fails the run otherwise.
- `no_write_methods` — asserts no invocation carries a request method other than
  GET and no invocation carries a request body flag.
- `token_absent_from_argv` — asserts the fixture token string appears in no
  recorded argv line.
- `pagerules_both_statuses` — asserts exactly two page-rule reads occur, one
  `status=active` and one `status=disabled`.
- `entrypoint_200_sets_exists` — fixture returns a ruleset; asserts decision
  `IMPORT_AND_PRESERVE` and that every fixture rule appears in the baseline
  output.
- `entrypoint_404_is_ambiguous` — asserts exit code 3 and that neither
  `CREATE_FRESH` nor `ABSENT` is emitted.
- `token_verify_failure_exits_2` — asserts exit code 2 and that no further read
  is attempted.
- `success_false_body_fails_closed` — fixture returns HTTP 200 with
  `.success == false`; asserts a nonzero exit.
- `policy_read_403_sets_unproven` — asserts capability verdict `UNPROVEN` and
  exit code 0.

Verification commands:

- `shellcheck scripts/cf-preflight-ch004.sh scripts/cf-preflight-ch004-test.sh`
- `bash scripts/cf-preflight-ch004-test.sh`
- `git status --porcelain` before staging, to confirm the untracked root
  `preflight.sh` is still untracked and unstaged.

Slow-path verification is not recommended. The self-test is fully offline, and
the only live execution is the single operator run that produces the record.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A curl invocation omits `-q` and `~/.curlrc` injects a method or body | A read becomes a write against the prod zone; outage-level | Agent must check instructions | Addressed — `-q` first on every call, asserted by `first_arg_is_dash_q` and `no_write_methods` |
| Token passed as a `-H` argument | Prod credential readable via `ps` | Agent may decide | Addressed — stdin only, asserted by `token_absent_from_argv` |
| Entry-point 404 read as absence | Seam 0005 creates fresh and Terraform deletes every existing rule on the zone's single `http_config_settings` entry point | Agent must confirm with user | Addressed — Design Decision 4, exit code 3 |
| Only one page-rule status read | An SSL-action page rule is missed; it takes precedence over the configuration rule 0005 adds | Agent may decide | Addressed — two reads, asserted by `pagerules_both_statuses` |
| `Config Settings Write` unprovable without mutating | Seam 0005's apply fails part way through | Agent must confirm with user | Addressed — Design Decision 3, `UNPROVEN` pre-binds 0005 |
| Token taken from the AWS copy rather than the GitHub environment secret source | The verdict describes a token the deploy does not use | Agent must confirm with user | Addressed — record states the source; AWS copy is not read |
| `git add -A` stages the untracked root `preflight.sh` | Non-seam file enters the seam PR; boundary breach | Agent may decide | Addressed — explicit-path staging, `git status --porcelain` check |
| Raw capture committed with token metadata | Credential metadata in permanent history | Agent must check instructions | Addressed — redaction rules, `.gitignore:7`, c2 verification grep |
| An `infra/*.tf` file added to enable a terraform plan | `affected.mjs:119-136` triggers the staging deploy on merge; scope excess | Agent must check instructions | Addressed — Design Decision 2 |
| Zone SSL mode written instead of read | Zone-wide SSL change, permanently forbidden by Locked Decision 5 | Agent must confirm with user | Addressed — read-only contract, `no_write_methods` |

## Dependencies

- Seam 0003 committed.
- An operator holding the prod Cloudflare token from the same source used to set
  the GitHub environment secret `PROD_CLOUDFLARE_API_TOKEN`.
- Local `curl`, `jq`, and `shellcheck`, all present per the Context Pack.
- The `/discuss` human plan approval recorded before implementation begins.
