---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "Cloudflare preflight decision gate for relayhq.io"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the seam runs a production credential against the live prod zone and its recorded verdict authorizes a later behavior-changing seam, so the human plan gate applies despite a docs-and-scripts diff."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "feat/rl412-ch004-cloudflare-preflight"
pr_strategy: "independent_seam_prs"
seam_pr_shape: "independent_pr"
merge_strategy: "Independent to main - branch from origin/main, PR targets main; base PR #455 already merged"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "OQ-1 is seam-blocking and Locked Decision 5 requires the CH-004 preflight to be a completed decision gate before strict-mode mechanics are chosen. This seam exists to produce that gate: a reviewable read-only inventory of zone relayhq.io, a non-mutating test of the prod Cloudflare token, and a committed decision record that seam 0005 is bound to."
summary: "Capture the zone's proxied-record, SSL-mode, ruleset and page-rule baseline read-only, test the prod token's write capability without mutating anything, and commit the create-fresh vs import-and-preserve decision."
key_points:
  - "Read-only discipline is enforced by a reviewed script whose bytes are frozen and committed before it touches prod, not by operator prose."
  - "Every OQ-1 branch is pre-authorized here, including UNRESOLVED and INDETERMINATE terminal outcomes, so no live result forces a re-plan."
  - "Raw captures stay in gitignored .seams/; only the distilled record is committed, under pinned redaction rules."
depends_on: ["0003"]
expected_files:
  - scripts/cloudflare-preflight.sh
  - scripts/cloudflare-preflight-test.sh
  - docs/runbooks/cloudflare-preflight-RL-412.md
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

# Seam Plan: 0004 - Cloudflare preflight decision gate for relayhq.io

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Inspects the production Cloudflare zone for relayhq.io without changing it, and
writes down what is there: which records are proxied, what SSL mode the zone
runs, whether a configuration-rules entry point already exists, and every page
rule live on the zone. It then tests whether the production Cloudflare token can
write that surface, using a check that cannot alter anything.

Now, because the strict-SSL work is blocked on that answer. The open question is
whether the follow-on seam creates a fresh rule set or takes over an existing
one, and picking wrong would silently delete live rules.

Nothing user-visible changes. No infrastructure code changes. No Cloudflare
object changes.

**Tier 3 detail.** No behavior changes; the tier comes from touching production
with a production secret and from binding a later seam. The risky entry in
Proposed Code Changes is `scripts/cloudflare-preflight.sh`, which sends live
authenticated requests to zone `8b31c6f0d9a24e7f5c08b2ad61e97f43`. Blast radius
if that script is wrong: a mutating request against the prod zone is an
outage-level event. Out of scope: any Terraform, any apply, any SSL mode change,
any state import.

## Discovery Summary

The evidence needed to answer OQ-1 is not obtainable from any file in the repo,
so the seam has to execute against prod; that is the whole reason the gate is
carved out of CH-004.

Findings that shape the design:

- `docs/runbooks/cloudflare.md` already publishes the zone ID, the account ID,
  and all five DNS record IDs. Those identifiers are therefore not secrets by
  this repo's own standard, which settles most of the redaction question.
- The runbook says the AWS Secrets Manager copy at
  `relayhq-prod/cloudflare-api-token` was created with a single-space
  placeholder and populated out of band, and it does not record whether the copy
  has been synchronized since. The GitHub environment secret
  `PROD_CLOUDFLARE_API_TOKEN` is the actual provider authentication, and GitHub
  environment secrets cannot be read back through any API. The seam therefore
  cannot test the credential the apply will use. It can only test the AWS copy,
  and it must say so.
- `aws sts get-caller-identity` on this checkout returns
  `arn:aws:iam::731408225964:user/admin`, the prod account. Reading the AWS copy
  will succeed without extra setup.
- The live API returns 404 for a missing `http_config_settings` entry-point
  ruleset and also for some authorization failures. A bare 404 is therefore not
  evidence of absence, and the naive reading of OQ-1 is unsound.
- `GET /zones/{zone_id}/pagerules` takes a `status` filter that defaults to a
  single status value. One unfiltered read returns only one status class, so the
  "complete existing page-rule surface" the scope demands needs two reads.
- Page rules take precedence over configuration rules and legacy page rules
  support an SSL setting action. An SSL-acting page rule would override the
  hostname-scoped configuration rule seam 0005 plans, so its presence is a
  blocking finding, not trivia.
- `curl` reads `~/.curlrc` unless `-q` is the first command-line option, and a
  curlrc can inject URLs, methods, request bodies, and redirects. Read-only
  discipline is not achievable at all without `-q` first on every invocation.
- `scripts/kill-ports-test.sh` establishes an offline self-test pattern in this
  repo: temp dir, fake executables in a `fake_bin` directory prepended to `PATH`,
  assertions on exit codes and output, no live dependency. No job in `.github/`,
  `package.json`, or `affected.mjs` references `*-test.sh`, so such a file is CI-inert.
- `scripts/affected.mjs:150-165` lists `scripts/` paths only as
  `scripts/deploy-*.sh`, and matches nothing under `docs/**`. Files added by this
  seam produce no CI reason at all.
- The untracked root-level `preflight.sh` from CH-002 is not ignored, so
  `git add -A` or `git add .` would stage it. This seam stages by explicit path only.

## Seam Boundary

**Smallest slice now**: two commits, per the Planned Commits table. Add a
tracked read-only inventory script plus its offline self-test, and a decision
record skeleton (c1). Run the script against the prod zone, then fill and commit
the record (c2).

**Checklist coverage**: CH-004, preflight portion only.

**Explicit non-scope**: the hostname-scoped configuration rule, its
`cloudflare_ruleset` Terraform, its tfvars gate, and its prod apply, all
deferred to seam 0005; any `terraform apply`; any use of the Locked Decision 6
digest-bound apply procedure; importing the entry-point ruleset into Terraform
state; any zone-wide SSL mode change; making `downloads.relayhq.io`
strict-valid; CH-005 origin redirects; CH-006 ALB SG lockdown; the wider CH-007
runbook sweep; the untracked root `preflight.sh`, which is not seam-owned and is
not staged, modified, or deleted; and rotating, re-scoping, or creating any
Cloudflare API token.

**Why this is not smaller**: the script and the record are one reviewable unit
because the record's fields are the script's outputs. Splitting the token test
from the zone inventory would produce two gates where the plan locks one, and
the create-vs-import decision needs both halves to be answerable.

## Tier Rationale and Gates

**Tier evidence**: the diff is docs and scripts, which reads as Tier 1 or Tier 2
by surface alone. Two facts override that. First, `prod-cloudflare-token-secret-handling`
is a secrets-domain flag, and Tier 3 routing floors apply regardless of declared
tier. Second, Locked Decision 7 allows a Tier 2 argument only when the seam
"verifiably changes no live behavior"; here read-only discipline is enforced by
procedure rather than by tooling, so no-mutation is a claim about a script a
human must read, not a property a build guarantees. The seam is Tier 3.

**Gate impact**: reviewer approval plus a `/discuss` human plan approval before
implementation begins, and that approval covers the declared two-slot list.
After implementation, report-reviewer approval plus a `/discuss` human approval
before the final commit and any publication. Slot `c1` is a local-only work
product sanctioned by the approved slot list. The human plan gate is
load-bearing beyond process: the bytes approved at that gate are the bytes that
hit prod, and slot `c1` freezes them before slot `c2` runs them.

**Risk alignment**: every row in the risk matrix below is a prod-contact or
downstream-binding risk, not bundled independent concerns. No split is
warranted.

## Design Decisions

### 1. Procedure lives in a tracked script, not inline runbook commands

**Options considered**: (a) inline `curl` commands in the decision record for an
operator to copy; (b) a tracked helper script under `scripts/`; (c) reuse or
extend the untracked root `preflight.sh`.

**Chosen**: (b), a new `scripts/cloudflare-preflight.sh`.

**Rationale**: the governing risk is `read-only-discipline-enforced-by-procedure-not-by-tooling`.
Option (a) fails it outright — a reviewer approves prose, the operator retypes
it, and the two can differ, which is exactly how a `-X PUT` reaches prod. Option
(b) makes the exact bytes that contact the zone a reviewable artifact, and it
makes the read-only property mechanically checkable by grep (see Test Plan).
Option (c) is forbidden by the scope; the root `preflight.sh` is not seam-owned.
`scripts/` already holds operator helpers of this shape, including
`prod-db-dump.sh`, so the location follows existing convention. `scripts/affected.mjs`
lists only `scripts/deploy-*.sh`, so the new file triggers no CI reason.

### 2. Offline self-test instead of any live rehearsal

**Options considered**: (a) no test; (b) a dry run against a non-production
zone; (c) an offline self-test with shimmed `curl` and `jq`.

**Chosen**: (c), `scripts/cloudflare-preflight-test.sh`.

**Rationale**: option (a) leaves the parsing and branching logic unexercised
until it runs against prod, which is the one place a bug is unaffordable. Option
(b) needs a second zone that the Context Pack does not establish exists, and it
would still be live contact. Option (c) has direct precedent in
`scripts/kill-ports-test.sh` — temp dir, `fake_bin` on `PATH`, exit-code and
output assertions, no live dependency — and it lets the OQ-1 branches, including
the 404 branches, be exercised deterministically. It is CI-inert because no job
references `*-test.sh`.

### 3. A 404 on the entry-point read is treated as unresolved, not as absence

**Options considered**: (a) read `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint`
and treat 404 as "no ruleset exists"; (b) treat 404 as ambiguous and resolve it
with a positive control.

**Chosen**: (b).

**Rationale**: the published schema documents only a generic 4XX for that read,
and the live API returns 404 both for a missing entry-point ruleset and for some
authorization failures. Under option (a) an under-scoped token yields "create
fresh", seam 0005 creates a second entry point for a phase that permits at most
one, and the existing rules are clobbered — the `single-entry-point-ruleset-clobber-risk-downstream`
flag realized. The decision rule is pinned in Design Decision 4.

### 4. Three-valued OQ-1 outcome with pinned branch rules

**Chosen**: the script emits exactly one of three values for `oq1_entrypoint`,
and each maps to one `decision` value.

- HTTP 200 with a ruleset id ⇒ `oq1_entrypoint: present`, `decision: import-and-preserve`.
  The record must capture the ruleset id and every existing rule's `action`,
  `expression`, and `action_parameters` verbatim.
- HTTP 404, plus at least one 200 response from another read on the zone's
  ruleset surface under the same token, ⇒ `oq1_entrypoint: absent`,
  `decision: create-fresh`. The 200 is the positive control proving the token
  holds `Config Settings Read` for this zone, which is what makes the 404 mean
  absence.
- HTTP 404 with no such positive control, or any other non-200 status, ⇒
  `oq1_entrypoint: UNRESOLVED`, `decision: UNRESOLVED`.

**Rationale**: `UNRESOLVED` is a legal terminal outcome of this seam, not a
failure to complete it. Locked Decision 5 requires the gate to be complete
before mechanics are chosen; an honest "not determined" completes the gate and
correctly keeps seam 0005 blocked, whereas a guess completes nothing and risks
the clobber. Pre-authorizing all three branches here is what stops any live
result from forcing a re-plan.

### 5. Write-permission test: token verification, with INDETERMINATE pre-authorized

**Options considered**: (a) `GET /user/tokens/verify`, then `GET /user/tokens/{token_id}`
for policies, then `GET /user/tokens/permission_groups` to resolve
`Config Settings Write`; (b) `terraform plan` with the full prod variable set;
(c) an idempotent write probe.

**Chosen**: (a), with a three-valued verdict.

**Rationale**: option (c) does not exist — every write operation named for this
surface, `PUT /zones/{zone_id}/rulesets/phases/{phase}/entrypoint` and
`POST /zones/{zone_id}/rulesets`, mutates, and the boundary forbids mutation
absolutely. Option (b) is the only faithful test, but it needs the ruleset
resource that seam 0005 owns, and Locked Decision 6 makes plan files for this
zone sensitive artifacts that must not be committed or pasted; it is deferred to
seam 0005 as a gated step. Option (a) is non-mutating and cheap, but it is known
to be incomplete: `GET /user/tokens/{token_id}` and
`GET /user/tokens/permission_groups` are tagged `API Tokens Read`, a user-scoped
permission, and a zone-scoped token carries no user-scoped permissions. So the
verdict is three-valued:

- policies resolve and include a `Config Settings Write` grant covering this
  zone ⇒ `token_write_permission: carries`;
- policies resolve and contain no such grant ⇒ `token_write_permission: lacks`;
- `GET /user/tokens/verify` succeeds but the policy reads fail, or the token
  value is unavailable ⇒ `token_write_permission: INDETERMINATE`.

`INDETERMINATE` blocks seam 0005 from starting and escalates to the operator
out of band. Rotating or re-scoping a token is non-scope.

### 6. The credential tested is the AWS copy, and the record says so

**Options considered**: (a) test whatever token the operator supplies and record
"the prod token"; (b) read the AWS Secrets Manager copy at
`relayhq-prod/cloudflare-api-token` and record the source explicitly.

**Chosen**: (b).

**Rationale**: the runbook states the GitHub environment secrets are the
provider authentication for the apply and that "the AWS copies are not provider
authentication for the same apply", that GitHub environment secrets cannot be
read back through any API, and that the AWS copy was created with a single-space
placeholder with no record of later synchronization. A verdict labelled "the
prod token" would therefore be unfalsifiable and possibly about the wrong
string. The record pins `token_source_tested: aws-secretsmanager-copy` and
`github_secret_equality: unverified`, and seam 0005 inherits that caveat as a
precondition. If the retrieved value is a single space or is otherwise not a
plausible token, the script exits with `token_write_permission: INDETERMINATE`
before making any authenticated zone request.

### 7. Redaction: published identifiers commit, token material never does

**Options considered**: (a) redact all zone identifiers; (b) commit the distilled
record with identifiers and keep raw captures out of git.

**Chosen**: (b).

**Rationale**: `docs/runbooks/cloudflare.md` already publishes the zone ID, the
account ID, and all five DNS record IDs in the tracked tree, so redacting them
in a sibling document protects nothing and makes the record unusable for the
`terraform import` address form `zones/<zone_id>/<ruleset_id>`. Raw JSON bodies
are a different matter — they carry fields nobody has reviewed for
sensitivity — so they land in `.seams/RL-412/evidence/0004/`, which is ignored
via `.gitignore:7`. Pinned rules:

- **Commit**: zone ID, account ID, DNS record IDs, record names, proxy status,
  SSL mode value, ruleset id, rule `action` / `expression` / `action_parameters`,
  page-rule targets and actions, counts, HTTP status codes.
- **Never commit**: any token value, any token id, any policy dump, any
  `Authorization` header, any Terraform plan file or its contents, any raw API
  response body. Record the token's `status` string only.
- Raw captures are never force-added; `git add -f` on `.seams/` is forbidden in
  this seam.

### 8. Record location

**Options considered**: (a) append a section to `docs/runbooks/cloudflare.md`;
(b) a new `docs/runbooks/cloudflare-preflight-RL-412.md` plus a one-line pointer
from the existing runbook; (c) an entry in the master plan document.

**Chosen**: (b).

**Rationale**: option (c) is unavailable — the approved plan document is
immutable, and editing it would stale both its approvals. Option (a) grafts a
dated one-off finding into a live operational runbook that other seams read and
edit, widening the conflict surface for CH-005 through CH-007. Option (b) keeps
the record self-contained in the existing `docs/runbooks/` directory while the
pointer keeps it discoverable from the canonical runbook. `scripts/affected.mjs`
matches nothing under `docs/**`, so neither file triggers CI.

## Proposed Code Changes

### `scripts/cloudflare-preflight.sh` (new) — CH-004

Operator-run read-only inventory. Header docstring, `set -euo pipefail`, and a
usage block, matching `scripts/prod-db-dump.sh`. Non-negotiable contracts:

- **`-q` first.** Every `curl` invocation starts `curl -q`. Without it a
  `~/.curlrc` can inject URLs, methods, bodies, and redirects, and no other
  control in this plan survives that. The operator's `~/.curlrc` is never read,
  moved, or deleted.
- **No mutating verb, no body.** No invocation uses `-X`, `--request`, `-d`,
  `--data`, `--json`, `-T`, or `--upload-file`. Every request is a GET. The
  script never calls `POST /zones/{zone_id}/purge_cache`, even though the
  runbook documents it for incident response.
- **Token never in argv.** `prod-db-dump.sh` records the reason: "argv is
  world-readable via ps". The token reaches `curl` through stdin or the
  environment, never a command-line argument, and is never echoed or written to
  any evidence file.
- **Fail-closed by default, one exception.** Reads use `--fail-with-body -sS`
  with `jq -e` assertions and end on an explicit `PASS` line, following the
  CH-002 probe. The single exception is the `http_config_settings` entry-point
  read, where a non-2xx status is data rather than an error: that call captures
  status and body and must not abort the script. This exception is deliberate
  and is the only one.
- **Argument-free.** The script takes no zone or ruleset argument that could
  select a different object; the zone ID is the constant
  `8b31c6f0d9a24e7f5c08b2ad61e97f43`.

Reads performed, in order, each writing its raw response to
`.seams/RL-412/evidence/0004/`:

1. AWS Secrets Manager read of `relayhq-prod/cloudflare-api-token`, with the
   placeholder check from Design Decision 6.
2. `GET /user/tokens/verify` with the token under test, capturing `status`.
3. Token policy reads per Design Decision 5, whose failure is expected and
   non-fatal.
4. The zone's DNS records list read, to capture name and proxy status for every
   record. The Context Pack does not fix this endpoint's path, so the
   implementer takes it from the Cloudflare API reference and records the exact
   URL used in the evidence header. The result is compared against the five
   records the runbook publishes — `app`, `api`, `metrics`, `staging`, and
   `downloads.relayhq.io` — and any divergence is recorded verbatim as a finding.
5. The zone's SSL mode read, recorded verbatim and never normalized.
6. `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint`, per
   Design Decision 4.
7. `GET /zones/{zone_id}/pagerules?status=active` and
   `GET /zones/{zone_id}/pagerules?status=disabled`. Both are required: the
   `status` filter defaults to a single value, so one read cannot yield the
   complete surface the scope demands. Any page rule carrying an SSL setting
   action is flagged, because page rules take precedence over configuration
   rules.

### `scripts/cloudflare-preflight-test.sh` (new) — CH-004

Offline self-test per Design Decision 2, following the `scripts/kill-ports-test.sh`
pattern. Named cases and expected outcomes are in the Test Plan. It makes no
network call and requires no credential.

### `docs/runbooks/cloudflare-preflight-RL-412.md` (new) — CH-004

The durable decision record. Fixed field block, so the verdict is greppable and
so slot `c2` can assert completeness:

```
- oq1_entrypoint: present | absent | UNRESOLVED
- ruleset_id: <id or n/a>
- decision: create-fresh | import-and-preserve | UNRESOLVED
- token_write_permission: carries | lacks | INDETERMINATE
- token_source_tested: aws-secretsmanager-copy | none
- github_secret_equality: unverified
- ssl_mode: <verbatim value>
- proxied_records: <name list>
- pagerules_active: <n>
- pagerules_disabled: <n>
- pagerules_with_ssl_action: <n>
- blocking_findings: <list or none>
```

Below the block: the rollback baseline in full — every existing rule of the
entry-point ruleset verbatim when one exists, every page rule of both statuses,
and the SSL mode. Then the binding note for seam 0005: Terraform manages every
rule of a ruleset it declares, and a rule omitted from configuration is deleted
on apply, so on `import-and-preserve` seam 0005 must re-declare every rule
listed here before adding its own. The import address form is
`zones/8b31c6f0d9a24e7f5c08b2ad61e97f43/<ruleset_id>`. Redaction follows Design
Decision 7.

### `docs/runbooks/cloudflare.md` (edit) — CH-004

One added line under "IDs and authentication" pointing to the record file. No
other change; existing content is not reflowed.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Add the read-only script, its offline self-test, and the record skeleton with unfilled verdict fields. No prod contact yet. | `scripts/cloudflare-preflight.sh`, `scripts/cloudflare-preflight-test.sh`, `docs/runbooks/cloudflare-preflight-RL-412.md` | `shellcheck scripts/cloudflare-preflight.sh scripts/cloudflare-preflight-test.sh && bash scripts/cloudflare-preflight-test.sh` |
| c2 | Run the frozen script against the prod zone, fill the record from its output, add the runbook pointer. | `docs/runbooks/cloudflare-preflight-RL-412.md`, `docs/runbooks/cloudflare.md` | `bash scripts/cloudflare-preflight-test.sh && grep -qE '^- decision: (create-fresh\|import-and-preserve\|UNRESOLVED)$' docs/runbooks/cloudflare-preflight-RL-412.md && ! git diff --cached --name-only \| grep -qE '^(infra/\|preflight\.sh$)'` |

`scripts/cloudflare-preflight.sh` is not modified in `c2`. If the live run shows
the script is wrong, the fix is a new `c1`-shaped change that re-enters review,
never an edit stacked onto the run.

## Production Deploy Safety

No file under `infra/` is added or changed, so the `scripts/affected.mjs:119-136`
routing that puts any `infra/` change into both the `deploy-web` and `infra` CI
reasons never fires, and the merge to `main` triggers no staging deploy plan or
apply. The two new `scripts/` files do not match `scripts/deploy-*.sh`, the only
`scripts/` pattern `affected.mjs` recognizes. Nothing under `docs/**` is matched
by the docs lint reason. The seam's merge is CI-inert by construction.

No `terraform apply` runs. No Terraform state is read or written. No Cloudflare
object is created, updated, or deleted. No zone-wide SSL mode change reaches the
zone in any form, per Locked Decision 5.

Staging is by explicit path only. `git add -A` and `git add .` are forbidden in
this seam because the untracked root `preflight.sh` is not ignored and would be
staged. `git add -f` is forbidden because it would override `.gitignore:7` and
commit raw captures.

## Test Plan

Offline self-test cases in `scripts/cloudflare-preflight-test.sh`, each shimming
`curl` and `jq` in a `fake_bin` directory prepended to `PATH`. Names and expected
outcomes only:

- `entrypoint_200_sets_import` — 200 with a ruleset id yields
  `oq1_entrypoint: present` and `decision: import-and-preserve`.
- `entrypoint_404_with_control_sets_create` — 404 plus a 200 positive control
  yields `oq1_entrypoint: absent` and `decision: create-fresh`.
- `entrypoint_404_without_control_sets_unresolved` — 404 with no positive
  control yields `UNRESOLVED` for both fields and a non-zero exit.
- `entrypoint_403_sets_unresolved` — any other non-200 status yields
  `UNRESOLVED`.
- `pagerules_requires_both_statuses` — the script issues both the `status=active`
  and `status=disabled` reads; omitting either fails the case.
- `pagerule_ssl_action_is_blocking` — a page rule carrying an SSL setting action
  raises `pagerules_with_ssl_action` above zero and appears in
  `blocking_findings`.
- `placeholder_secret_aborts_before_zone_calls` — a single-space secret value
  yields `token_write_permission: INDETERMINATE` and no authenticated zone
  request is issued.
- `policy_read_failure_is_indeterminate_not_fatal` — a failing token-policy read
  yields `INDETERMINATE` while the zone inventory still completes.
- `token_never_in_argv` — the shimmed `curl` records its argument vector and the
  case fails if the token value appears in it.

Static checks, run by the implementer and re-runnable by the reviewer:

```
shellcheck scripts/cloudflare-preflight.sh scripts/cloudflare-preflight-test.sh
grep -nE '(-X|--request|--data|--json|--upload-file|purge_cache)' scripts/cloudflare-preflight.sh   # expect no match
grep -c 'curl -q' scripts/cloudflare-preflight.sh   # expect equal to the total curl count
grep -niE '(bearer|authorization|\.tfplan)' docs/runbooks/cloudflare-preflight-RL-412.md   # expect no match
git status --porcelain preflight.sh   # expect the file still untracked and unmodified
```

CI runs no shellcheck and no markdown lint applies to `docs/**`, so these checks
exist only here and in review; that is why they are named as commands rather
than left to a linter.

Slow-path verification is not recommended. There is no application behavior to
regress. The costly verification for this seam is human reading of
`scripts/cloudflare-preflight.sh` at the Tier 3 plan gate, before slot `c2` runs it.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A mutating request reaches the prod zone | Outage-level change to live traffic handling | Agent must confirm with user | Addressed — GET-only contract, no-body contract, grep checks in Test Plan, human reads the script at the Tier 3 gate before it runs |
| `~/.curlrc` injects a method, body, or URL | Same as above, with no trace in the reviewed script | Agent must check instructions | Addressed — `-q` first on every invocation, asserted by grep count |
| 404 read as absence when the token merely lacks read scope | Seam 0005 creates a second entry point for a phase allowing one, clobbering live rules | Agent must confirm with user | Addressed — Design Decision 4 positive-control rule; `UNRESOLVED` pre-authorized |
| Existing rules captured incompletely | Seam 0005 omits a rule from configuration and Terraform deletes it on apply | Agent must confirm with user | Addressed — verbatim rule capture is a required record field; binding note carried into the record |
| Page-rule surface captured for one status only | An SSL-acting disabled rule is missed and later re-enabled over the configuration rule | Agent may decide | Addressed — both status reads required, both counts recorded |
| AWS copy is stale or still the placeholder | The verdict describes a token the apply never uses | Agent must confirm with user | Addressed — placeholder abort, `token_source_tested` and `github_secret_equality` pinned in the record |
| Token value or policy dump lands in a commit | Production credential exposure | Agent must confirm with user | Addressed — Design Decision 7 redaction rules, raw captures in ignored `.seams/`, no `git add -f`, grep check |
| `git add -A` stages the untracked root `preflight.sh` | Scope excess; a foreign file enters the seam PR | Agent may decide | Addressed — explicit-path staging, `git status --porcelain preflight.sh` check, slot `c2` guard |
| Write permission stays INDETERMINATE | Seam 0005 cannot start; a prod apply could fail mid-way on authorization | Agent must ask user what to do | Deferred — escalation to the operator is the pinned outcome; token rotation is non-scope |
| A file is added under `infra/` | `affected.mjs:119-136` fires the `deploy-web` reason and merge to `main` triggers a staging plan and apply | Agent may decide | Addressed — no `infra/` path in `expected_files`; slot `c2` guard rejects a staged `infra/` path |

## Dependencies

- Seam 0003 committed.
- Operator session with the prod AWS identity `arn:aws:iam::731408225964:user/admin`,
  needed for the Secrets Manager read.
- Local `shellcheck`, `jq`, and curl 8.7.1 present; `terraform` is not invoked by
  this seam.
- Human `/discuss` plan approval recorded before slot `c1` implementation begins,
  per Tier Rationale and Gates.
