---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "Cloudflare preflight decision gate (read-only)"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** default and Locked Decision 7: the seam executes against the live production zone with the production provider credential, so its read-only property is verifiable only after a human reads the pinned command allowlist."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "feat/rl412-ch004-cloudflare-preflight-gate"
pr_strategy: "independent_seam_prs"
seam_pr_shape: "independent_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main; base PR #455 is merged."
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "OQ-1 is seam-blocking and Locked Decision 5 requires the CH-004 preflight to be a completed decision gate before the strict-mode mechanics are chosen. This seam exists so that the create-fresh vs. import-and-preserve decision for the zone's http_config_settings entry-point ruleset is made on captured evidence rather than asserted in a Tier 3 plan a human approves before the deciding evidence exists. It ships the read-only capture procedure, runs it once against zone relayhq.io, and writes the redacted result as the durable record seam 0005 is planned from."
summary: "Capture the relayhq.io proxied-record, SSL-mode, ruleset and page-rule surface read-only, test the prod Cloudflare token's capability non-mutatingly, and commit the resulting decision record that resolves OQ-1."
key_points:
  - "Every zone interaction is a GET from a fixed nine-entry allowlist enforced by an offline self-test, not by operator discipline."
  - "A 404 on the http_config_settings entrypoint read is never interpreted alone; without a 200 from the ruleset collection read the seam halts with OQ-1 unresolved."
  - "Both OQ-1 outcomes are pre-authorized here, so neither branch forces a re-plan; the token's write grant may legitimately end `unproven` and bind 0005 as an explicit precondition."
depends_on: ["0003"]
expected_files:
  - scripts/cf-preflight-inventory.sh
  - scripts/cf-preflight-inventory-test.sh
  - docs/runbooks/cloudflare-ssl-preflight-2026-07-24.md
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

# Seam Plan: 0004 - Cloudflare preflight decision gate (read-only)

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Takes a complete read-only snapshot of how the relayhq.io zone is configured
today — which hostnames are proxied, what SSL mode the zone is on, and every
existing rule and page rule that could interact with a stricter setting — and
writes it down as a permanent record. On that evidence it decides whether the
follow-on work creates a new configuration ruleset or has to adopt and preserve
an existing one, and it tests whether the production Cloudflare token actually
holds the permission that decision needs.

Why now: the open question about whether the zone already has an
`http_config_settings` entry-point ruleset blocks every downstream choice, and
Locked Decision 5 requires this gate to be finished before the mechanics are
picked.

What changes observably: nothing. No Cloudflare object is created, updated or
deleted, no SSL mode is changed, and no Terraform runs.

Tier 3 detail. The risky action is not a code change: it is running an
authenticated command sequence against the live production zone using the
production provider credential `PROD_CLOUDFLARE_API_TOKEN`, on an account that
`aws sts get-caller-identity` confirms is prod (`arn:aws:iam::731408225964:user/admin`).
The single Proposed Code Changes entry carrying it is
`scripts/cf-preflight-inventory.sh` and its nine-entry request allowlist. Blast
radius if that allowlist is wrong: a mutating call against a zone that fronts
`app`, `api`, `metrics`, `staging` and `downloads.relayhq.io`, which is
outage-level. Out of scope: any Terraform, any state import, any SSL mode
change, and the whole configuration rule itself, which is seam 0005.

## Discovery Summary

- `docs/runbooks/cloudflare.md` already publishes the zone ID
  `8b31c6f0d9a24e7f5c08b2ad61e97f43`, the account ID
  `2f7e04c9b1a8d3562e90f4c7a8d1b30e`, and all five DNS record IDs. Those
  identifiers are therefore not secrets in this repo, and redacting them from a
  new record would be theatre that also breaks the `terraform import` recipe
  seam 0005 needs.
- The planned diff is CI-inert. `scripts/affected.mjs:119-136` routes only
  `infra/` into the `deploy-web` and `infra` reasons;
  `scripts/affected.mjs:150-165` matches specific root markdown files and
  nothing under `docs/**`; the only `scripts/` paths anywhere in `affected.mjs`
  are `scripts/deploy-*.sh`. Nothing this seam adds fires a CI reason.
- Both patterns this seam needs already exist. `scripts/prod-db-dump.sh` reads
  its secret from stdin with the comment *"argv is world-readable via ps"*, and
  carries a docstring header, `set -euo pipefail` and a usage block.
  `scripts/kill-ports-test.sh` is an offline self-test that shims executables
  into a `fake_bin` directory prepended to `PATH` and asserts exit codes with no
  live dependency; no job in `.github/`, `package.json` or `affected.mjs`
  references `*-test.sh`.
- Two silent-wrong-answer traps sit in the capture itself. The page-rules list
  endpoint's `status` filter defaults to a single status, so one unfiltered read
  returns only part of the page-rule surface. The entry-point read returns 404
  both for a missing entrypoint and for some authorization failures, and
  Cloudflare's published schema documents only a generic 4XX.
- The AWS copy of the token at `relayhq-prod/cloudflare-api-token` is not the
  apply-time credential — the runbook states *"The AWS copies are not provider
  authentication for the same apply; the GitHub environment secrets are."* It
  was created with a single-space placeholder, and the runbook does not record
  whether it has been synchronized since. GitHub environment secrets cannot be
  read back through any API.
- Token policy introspection is not reliably available. `GET /user/tokens/{token_id}`
  and `GET /user/tokens/permission_groups` are tagged `API Tokens Read`, a
  user-scoped permission, and a zone-scoped token carries no user-scoped
  permissions.
- The untracked root-level `preflight.sh` from CH-002 is untracked but not
  ignored, so `git add -A` or `git add .` would stage it. `.gitignore:7` ignores
  `.seams/` only.

## Seam Boundary

- **Smallest slice now**: two commits. `c1` adds
  `scripts/cf-preflight-inventory.sh` and its offline self-test
  `scripts/cf-preflight-inventory-test.sh`. `c2` adds the filled, redacted
  record `docs/runbooks/cloudflare-ssl-preflight-2026-07-24.md` produced by one
  operator run of that script against zone relayhq.io, plus a one-line pointer
  to it in `docs/runbooks/cloudflare.md`.
- **Checklist coverage**: CH-004, preflight portion only.
- **Explicit non-scope**: the hostname-scoped configuration rule and its
  `cloudflare_ruleset` Terraform, tfvars gate and prod apply (seam 0005); any
  `terraform` invocation at all, including `plan`; importing the entry-point
  ruleset into Terraform state; any zone-wide SSL mode change; making
  `downloads.relayhq.io` strict-valid; CH-005, CH-006 and the remainder of the
  CH-007 sweep; rotating, re-scoping or minting any Cloudflare token; the
  untracked root `preflight.sh`, which is not seam-owned and is neither staged,
  modified nor deleted.
- **Why this is not smaller**: splitting "ship the script" from "run the script"
  into two seams would leave a seam whose deliverable is an unrun script, with
  OQ-1 still open and 0005 still blocked — the gate would not be a gate. The
  token capability probe cannot be separated from the inventory either: both
  authenticate with the same production credential, and separating them doubles
  the number of production-secret exposures for no gain. The reviewability
  concern that would motivate a split is served instead by the two-slot commit
  sequence, which pins the exact script text in git before it touches prod.

## Tier Rationale and Gates

- **Tier evidence**: Tier 3. The committed diff is docs and scripts, which is
  Tier 1/2 territory under **Approval Tiers**, and the scope declares
  provisional Tier 2 on that basis. Locked Decision 7 allows a Tier 2 argument
  only where a seam "verifiably changes no live behavior". Here the read-only
  property is a property of one shell script's request list, not of any tool
  that could enforce it — that is the `read-only-discipline-enforced-by-procedure-not-by-tooling`
  flag. It becomes verifiable only once a human has read the allowlist, so the
  Tier 2 escape is unavailable before the gate that Tier 3 supplies.
  Independently, `prod-cloudflare-token-secret-handling` is a secrets-domain
  flag whose Tier 3 routing floors apply regardless of the declared tier, and
  the output of this seam binds a later Tier 3 seam.
- **Gate impact**: reviewer approval, then a `/discuss` human plan approval
  before implementation begins; that approval covers the declared two-slot list
  in Planned Commits. That same human plan approval is the operator's
  authorization to run `scripts/cf-preflight-inventory.sh` against the
  production zone — no live call is made before it. After implementation:
  verifier `verified`, report-reviewer approval, then a `/discuss` human
  approval before the final commit `c2` and any push or PR. Slot commit `c1` is
  a local-only work product sanctioned by the approved slot list and is not
  pushed before that gate.
- **Risk alignment**: the two highest rows of the risk matrix — accidental
  mutation, and misreading a 404 as "no ruleset exists" — are both mitigated
  inside the script text the human reads at the plan gate, which is why the gate
  belongs before implementation rather than after. No independent concerns are
  bundled: every item in the slice serves the single decision OQ-1 asks for.

## Design Decisions

### D1 — A committed script, not inline runbook commands

**Options considered**: (a) inline `curl` recipes in
`docs/runbooks/cloudflare.md` for the operator to copy; (b) a committed
read-only helper script under `scripts/`; (c) an ad-hoc one-off command
sequence, uncommitted, like the untracked `preflight.sh` left by CH-002.

**Approach chosen**: (b) — `scripts/cf-preflight-inventory.sh`.

**Rationale**: the pack records that `curl` reads `~/.curlrc` on startup unless
`-q` is the first command-line option, and that a curlrc can inject URLs,
methods, request bodies and redirects. A copy-pasted command loses `-q` the
first time an operator reformats it, which converts this seam's central risk
from theoretical to routine. A file can be reviewed once at the Tier 3 gate,
shellchecked, self-tested offline, and re-run unchanged by 0005 and CH-007 to
prove the zone still matches the baseline. Option (c) is what CH-002 produced
and is exactly why an untracked artifact is now a boundary hazard the plan has
to route around. `scripts/` already holds this class of file —
`prod-db-dump.sh` and `analytics-smoke.sh` are operator helpers, not build
inputs — and the only `scripts/` paths in `affected.mjs` are
`scripts/deploy-*.sh`, so the name must not match that glob;
`cf-preflight-inventory.sh` does not.

### D2 — The script writes the redacted record itself

**Options considered**: (a) the script writes raw captures and the implementer
hand-transcribes a redacted record into `docs/`; (b) the script composes the
redacted record directly at the docs path and keeps raw JSON in a gitignored
evidence directory.

**Approach chosen**: (b).

**Rationale**: hand transcription re-introduces the human-procedure failure mode
this whole seam exists to remove, and it can silently omit a field — an omitted
rule from the entry-point transcript is a rule seam 0005 deletes on apply.
Composing in the script makes both redaction and completeness testable offline
by `scripts/cf-preflight-inventory-test.sh` and re-checkable by the `c2`
verification command.

### D3 — Redaction rule

**Options considered**: (a) redact all zone, account, record and ruleset
identifiers; (b) redact nothing; (c) redact credential material only.

**Approach chosen**: (c). Zone ID, account ID, DNS record IDs, ruleset IDs, rule
IDs, page-rule IDs, expressions and action parameters are committed verbatim.
The token value, the token `id` returned by `GET /user/tokens/verify`, and any
`Authorization` header content are never written to the record, and never
written to the evidence directory either.

**Rationale**: (a) loses the seam's purpose — `docs/runbooks/cloudflare.md`
already publishes the zone ID, account ID and all five DNS record IDs for its
`terraform import` recipes, so redacting the same class of identifier would be
inconsistent with committed precedent while making the record unusable as the
input to 0005's import command. (b) is rejected because the token id is
credential-adjacent metadata with no downstream use: the record needs the
capability *conclusion*, not the identity of the credential. The mechanical
form of the rule is a single assertion — the record must contain no run of 40
or more characters from `[A-Za-z0-9_-]` — which catches a pasted token while
leaving 32-hex Cloudflare object identifiers untouched.

### D4 — No `terraform` invocation in this seam

**Options considered**: (a) run `terraform plan` with the full prod variable set
as the faithful write-permission test, as the scope's known-unknowns raise; (b)
no `terraform` invocation at all.

**Approach chosen**: (b).

**Rationale**: (a) is not merely risky, it is unreachable inside this boundary.
A plan needs a `cloudflare_ruleset` resource to plan against, and writing that
resource means adding a file under `infra/`, which is the scope's own stated
detector of scope excess and which `scripts/affected.mjs:119-136` routes into
the `deploy-web` and `infra` reasons, where a merge to `main` triggers the
staging deploy workflow's plan **and apply**. Locked Decision 6 additionally
makes plan files for this zone sensitive artifacts that must not be committed or
pasted, so the evidence a plan produced could not be carried into the record.
The consequence is accepted explicitly in D5 rather than worked around.

### D5 — Three-valued token capability outcome

**Options considered**: (a) a binary pass/fail token test; (b) a three-valued
outcome `carries` / `lacks` / `unproven` with a pre-authorized consequence for
each.

**Approach chosen**: (b).

**Rationale**: no non-mutating proof of `Config Settings Write` is guaranteed to
exist for this token. `GET /user/tokens/verify` is callable with the token under
test but returns only `id` and `status`, which proves validity, not grant. The
only reads that expose the token's `policies` are tagged `API Tokens Read`, a
user-scoped permission that a zone-scoped token does not carry, so introspection
may simply fail. The successful `Config Settings Read` calls in this seam prove
Read, and the pack is explicit that "A token holding Read for a surface does not
necessarily hold Write." A binary test would therefore have to report either a
false pass or a blocking fail on a routine outcome. The scope's `accomplishes`
sentence already anticipates this by saying "confirmed by test to carry (**or to
lack**)". Consequences pinned here so no branch forces a re-plan:

- `carries` — `GET /user/tokens/{token_id}` and
  `GET /user/tokens/permission_groups` both succeeded, and the token's policies
  grant the `Config Settings Write` permission group with allow effect on a
  resource covering zone `8b31c6f0d9a24e7f5c08b2ad61e97f43`. Seam 0005 proceeds
  with no credential precondition.
- `lacks` — both reads succeeded and that grant is absent. Seam 0005 is blocked
  until an out-of-band operator action re-scopes or replaces the token via the
  runbook's "Token rotation" section. That action is not in this seam.
- `unproven` — either read failed, which is the expected outcome for a
  zone-scoped token. Seam 0005 proceeds, and inherits a mandatory precondition:
  its first anticipated failure mode is an authorization failure on the write,
  with the runbook's "Token rotation" section as the remediation.

### D6 — 404 on the entrypoint read is never interpreted alone

**Options considered**: (a) treat 404 from
`GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint` as "no
entry-point ruleset exists"; (b) require a companion read that independently
proves the token can read the zone's ruleset surface in the same run.

**Approach chosen**: (b).

**Rationale**: the pack states the live API returns 404 both for a missing
entrypoint ruleset and for some authorization failures, and that the published
schema documents only a generic 4XX. Under (a), an authorization failure reads
as "absent", OQ-1 resolves to create-fresh, and 0005 declares a fresh
`cloudflare_ruleset` for a phase that already has an entry point. Because a zone
holds at most one entry-point ruleset per phase, and because Terraform manages
every rule of a ruleset it declares — a rule omitted from configuration is
deleted on apply — that path silently destroys the zone's live configuration
rules. That is the `single-entry-point-ruleset-clobber-risk-downstream` flag, and
the cost asymmetry between "one extra GET" and "prod rule deletion" makes (b) the
only defensible option.

### D7 — The token actually under test is identified, not assumed

**Options considered**: (a) test the AWS Secrets Manager copy at
`relayhq-prod/cloudflare-api-token`; (b) test only a value the operator supplies
out of band; (c) test the operator-supplied value and separately fetch the AWS
copy, comparing the two by the token `id` each one's verify call returns.

**Approach chosen**: (c), with (b) as the fallback when no AWS copy is readable
and an explicit `aws-copy-only` degraded mode when the operator has no
out-of-band value.

**Rationale**: (a) alone can produce a confident PASS about a credential that is
not the one the apply uses. The runbook says the AWS copies are not provider
authentication for the same apply, the secret was created with a single-space
placeholder, and the runbook does not record whether it has been synchronized.
GitHub environment secrets cannot be read back through any API, so the
apply-time value can only reach the test out of band. Comparing token `id`
values turns "probably the same token" into a recorded fact, at the cost of one
extra verify call. When the ids match, the record states
`AWS copy synchronization: matched` and the capability conclusion binds the
apply-time credential. When they differ, or the copy is the single-space
placeholder, the record states `divergent` or `placeholder` and the conclusion
binds only the operator-supplied value. In `aws-copy-only` mode the capability
conclusion is advisory and the record forces `Token capability: unproven`
regardless of what the probes returned.

### D8 — OQ-1 is closed by the record, not by editing the plan document

Only reasonable approach: approval of `docs/plans/2026-07-24-origin-https-hardening.md`
binds that file's digest, so a hand edit to strike OQ-1 would make the master
plan's approvals stale and route it back to review for no benefit. The record at
`docs/runbooks/cloudflare-ssl-preflight-2026-07-24.md` carries an explicit
`OQ-1 resolution:` line, and seam 0005 cites that line. There are therefore no
Proposed Plan Changes.

## Proposed Code Changes

### `scripts/cf-preflight-inventory.sh` (new) — CH-004

Operator-run read-only capture and token capability probe. Shape follows
`scripts/prod-db-dump.sh`: docstring header, `set -euo pipefail`, usage block,
secret from stdin. Fail-closed shape follows the CH-002 preflight:
`--fail-with-body -sS`, `jq -e` assertions, and a single explicit `PASS` line
emitted only when every mandatory read succeeded and the record is complete. Any
other outcome exits non-zero and emits no `PASS`.

**Credential contract.** The Cloudflare token value is read once from stdin into
a shell variable. It never appears in any process's argv — `prod-db-dump.sh`
already records the reason as *"argv is world-readable via ps"*. Every request
is therefore issued as `curl -q --config -`, with the `Authorization` header and
the URL supplied through curl's stdin config rather than on the command line.
`-q` is first on every invocation, which is what neutralizes `~/.curlrc`. `-L`
is never passed, so a redirect cannot retarget a request.

**Preconditions, each fail-closed before any Cloudflare call.**

1. `aws sts get-caller-identity` returns account `731408225964`; any other
   account aborts.
2. Stdin is not a TTY and supplies a non-empty token value.
3. The evidence directory can be created at mode 0700.

**Request allowlist.** Exactly these nine reads, all GET, no request body, in
this order. The self-test asserts that no other method or URL is ever issued.

| # | Read | Status handling |
| --- | --- | --- |
| R1 | Zone DNS records list — captures `name`, `type`, `proxied`, `id` | fatal on non-2xx |
| R2 | Zone settings read for the zone's current SSL mode value | fatal on non-2xx |
| R3 | `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint` | status captured as data |
| R4 | Zone ruleset collection read (`Config Settings Read`) | fatal on non-2xx |
| R5 | `GET /zones/{zone_id}/pagerules` with `status` = `active` | fatal on non-2xx |
| R6 | `GET /zones/{zone_id}/pagerules` with `status` = `disabled` | fatal on non-2xx |
| R7 | `GET /user/tokens/verify` | fatal on non-2xx |
| R8 | `GET /user/tokens/{token_id}` using R7's id | status captured as data |
| R9 | `GET /user/tokens/permission_groups`, attempted only if R8 returned 2xx | status captured as data |

`{zone_id}` is `8b31c6f0d9a24e7f5c08b2ad61e97f43` throughout. R1, R2 and R4 are
the three reads whose exact path the available material does not fix: R4 is the
GET on the same zone ruleset collection whose write counterpart is
`POST /zones/{zone_id}/rulesets`, and R1 and R2 correspond to the surfaces the
`cloudflare_dns_record` and `cloudflare_zone_setting` resources manage. The
implementer resolves all three against Cloudflare's published API reference
before the run. The binding constraint, not the guessed path, is what this plan
pins: each must be a GET whose path sits under the same
`/zones/8b31c6f0d9a24e7f5c08b2ad61e97f43/` prefix the runbook's
`POST /zones/{zone_id}/purge_cache` entry uses, and the self-test's allowlist
assertion rejects anything else.

R5 and R6 are two separate reads by design: the `status` filter defaults to a
single status value, so one unfiltered read returns only rules of that status. A
run that issued fewer than two page-rule reads is invalid and exits non-zero.

**Outputs.** Raw response bodies are written one file per read as
`NN-<name>.json` under `.seams/RL-412/0004-evidence/<UTC-timestamp>/`, which
`.gitignore:7` already ignores. These are never staged; `git add -f` is not used
anywhere in this seam. The redacted record is written to
`docs/runbooks/cloudflare-ssl-preflight-2026-07-24.md`, path overridable by a
`--record-out` flag whose default is that path.

**Record schema.** Every key is mandatory; a missing value is written as the
literal `UNKNOWN` and forces `Rollback baseline: incomplete`.

```
Captured: <UTC timestamp>          Script commit: <sha of slot c1>
Zone: relayhq.io (8b31c6f0d9a24e7f5c08b2ad61e97f43)
Proxied records: <one line per record: name, type, proxied, id>
Runbook DNS table agreement: match | mismatch: <detail>
Zone SSL mode: <value as returned>
Entry-point ruleset: absent | present id=<ruleset_id> name=<name> rules=<n>
  <ordered transcript, one line per rule: index, id, action, expression,
   action_parameters, enabled, description>
Ruleset collection read: <HTTP status>
Entrypoint read: <HTTP status>
Page rules (active): <n>   <one line per rule: id, targets, actions, priority>
Page rules (disabled): <n> <one line per rule: id, targets, actions, priority>
Page rules with an SSL action: <n> ids=<...>
Token under test: github-environment-value | aws-copy-only
AWS copy synchronization: matched | divergent | placeholder | unreadable
Token capability: carries | lacks | unproven — evidence: <probe, HTTP status>
Rollback baseline: complete | incomplete: <what is missing>
OQ-1 resolution: absent -> create fresh | present -> import and preserve | unresolved
0005 precondition: <exact terraform import command | none — create fresh | blocked>
```

The rule transcript is ordered because `rules` is a list on `cloudflare_ruleset`
and element order is part of the configuration 0005 must reproduce.

**Decision rules the script applies, in this order.**

1. R4 non-2xx ⇒ `OQ-1 resolution: unresolved`, `0005 precondition: blocked`,
   exit non-zero, no `PASS`. This is the branch that prevents an authorization
   failure from being read as an absent ruleset.
2. R4 2xx and R3 2xx ⇒ `Entry-point ruleset: present`, full ordered transcript
   captured, `OQ-1 resolution: present -> import and preserve`, and
   `0005 precondition:` set to
   `terraform import cloudflare_ruleset.<name> 'zones/8b31c6f0d9a24e7f5c08b2ad61e97f43/<ruleset_id>'`.
   Import-and-preserve wins here because a zone holds at most one entry-point
   ruleset per phase and Terraform deletes any rule of a declared ruleset that
   the configuration omits.
3. R4 2xx and R3 404 with no `http_config_settings` entry point present in R4's
   payload ⇒ `Entry-point ruleset: absent`,
   `OQ-1 resolution: absent -> create fresh`,
   `0005 precondition: none — create fresh`.
4. R4 2xx and R3 4XX other than 404, or R3 404 while R4 does show an
   `http_config_settings` entry point ⇒ `unresolved` and `blocked`, as in rule 1.
5. Any page rule whose actions include an SSL setting, or whose targets match a
   proxied hostname, is listed under `Page rules with an SSL action`. That count
   being non-zero is a blocking finding for 0005 because page rules take
   precedence over configuration rules, so such a rule would override 0005's
   hostname-scoped rule.
6. R1's proxied set is diffed against the runbook's DNS ownership table. A
   mismatch is recorded and forces `Rollback baseline: incomplete`, because
   0005's hostname expression is written against that set.
7. R7 `status` not active ⇒ exit non-zero. Otherwise the capability outcome
   follows D5.

`downloads.relayhq.io` is captured as inventory only. No origin certificate is
tested and no strict-candidacy judgement is recorded for it — making it
strict-valid is master-plan Out of Scope.

### `scripts/cf-preflight-inventory-test.sh` (new) — CH-004

Offline self-test, patterned on `scripts/kill-ports-test.sh`: builds a temp dir,
shims `curl`, `aws` and `jq` as fake executables in a `fake_bin` directory
prepended to `PATH`, and asserts exit codes, record content and recorded
invocations with no live dependency. The `curl` shim appends its full argv and
its stdin config to an invocation log, which is what makes the allowlist and the
argv-hygiene assertions possible. Named `*-test.sh`, matching the existing
convention that no job in `.github/`, `package.json` or `affected.mjs`
references.

### `docs/runbooks/cloudflare-ssl-preflight-2026-07-24.md` (new) — CH-004

The durable decision record, written by the script and committed in slot `c2`.
A dated sibling of `docs/runbooks/cloudflare.md` rather than a section inside it:
the standing runbook is the operator's live reference, while this file is
point-in-time evidence that seam 0005 cites and that must not drift after
capture.

### `docs/runbooks/cloudflare.md` (edit) — CH-004

One added cross-reference line pointing at the record, so an operator reading
the standing runbook can find the CH-004 baseline. No other content changes; in
particular the "IDs and authentication", "Token rotation", "Purging cache" and
"DNS record rotation" sections are untouched.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Read-only capture script and its offline self-test, committed before anything touches the prod zone | `scripts/cf-preflight-inventory.sh`, `scripts/cf-preflight-inventory-test.sh` | `bash -c 'set -euo pipefail; shellcheck scripts/cf-preflight-inventory.sh scripts/cf-preflight-inventory-test.sh; bash scripts/cf-preflight-inventory-test.sh; staged=$(git diff --cached --name-only); ! grep -qxF preflight.sh <<<"$staged"; ! grep -q "^infra/" <<<"$staged"'` |
| c2 | The filled redacted decision record from the single operator run, plus the runbook cross-reference | `docs/runbooks/cloudflare-ssl-preflight-2026-07-24.md`, `docs/runbooks/cloudflare.md` | `bash -c 'set -euo pipefail; f=docs/runbooks/cloudflare-ssl-preflight-2026-07-24.md; for k in "OQ-1 resolution:" "Zone SSL mode:" "Entry-point ruleset:" "Page rules (active):" "Page rules (disabled):" "Proxied records:" "Token capability:" "Rollback baseline:"; do grep -qF "$k" "$f"; done; ! grep -qE "[A-Za-z0-9_-]{40,}" "$f"; staged=$(git diff --cached --name-only); ! grep -qxF preflight.sh <<<"$staged"; ! grep -q "^infra/" <<<"$staged"'` |

Splitting at this boundary is the point of declaring slots: `c1` pins the exact
script text in git history before it is pointed at production, so the text that
ran cannot be edited afterwards without the diff showing it.

## Production Deploy Safety

- Nothing under `infra/` is added or changed, so `scripts/affected.mjs:119-136`
  never fires the `deploy-web` or `infra` reasons and merging this seam to `main`
  triggers no staging deploy. Both slot verification commands assert no staged
  path begins with `infra/`.
- Neither new script matches `scripts/deploy-*.sh`, the only `scripts/` pattern
  present in `affected.mjs`, so neither becomes a deploy input.
- Nothing under `docs/**` is matched by the docs lint reason at
  `scripts/affected.mjs:150-165`, so the record and the runbook edit are
  CI-inert.
- No `terraform` command runs in this seam, so Locked Decision 6's digest-bound
  apply procedure is never entered and no plan file exists to mishandle.
- No Cloudflare object is created, updated or deleted, and no SSL mode value
  reaches the zone in any form, satisfying Locked Decision 5.
- Staging is path-scoped: every `git add` in this seam names explicit paths.
  `git add -A`, `git add .` and `git add -f` are not used, because the first two
  would stage the untracked root `preflight.sh` and the third would defeat
  `.gitignore:7` on the evidence directory. Both slot verification commands
  assert `preflight.sh` is not staged, and the seam report records the
  post-commit `git status --porcelain` line showing it still untracked.

## Test Plan

All tests live in `scripts/cf-preflight-inventory-test.sh` and run offline
against shimmed executables. Names and expected outcomes:

- `every_request_is_get` — no recorded `curl` invocation uses a method other
  than GET, and every recorded URL is one of the nine allowlist entries.
- `curlrc_is_neutralized` — every recorded `curl` invocation has `-q` as its
  first option.
- `token_never_in_argv` — the token sentinel appears in no recorded argv and in
  no file written under the evidence directory.
- `no_redirect_following` — no recorded invocation passes `-L`.
- `wrong_aws_account_halts` — the `aws` shim returns an account other than
  `731408225964`; the script exits non-zero before any `curl` invocation is
  recorded.
- `inactive_token_halts` — R7 returns a non-active status; the script exits
  non-zero with no `PASS`.
- `pagerules_both_statuses_required` — exactly two page-rule reads are recorded,
  one per status value; a fixture that answers only one causes a non-zero exit.
- `entrypoint_404_with_unreadable_collection_is_inconclusive` — R3 404 and R4
  4XX; the record says `OQ-1 resolution: unresolved` and `0005 precondition:
  blocked`, and the script exits non-zero.
- `entrypoint_404_with_readable_collection_resolves_absent` — R3 404 and R4 2xx
  without the phase; the record says `absent -> create fresh`.
- `entrypoint_200_resolves_import` — the record says
  `present -> import and preserve`, every rule in the fixture appears in the
  transcript in fixture order, and the `0005 precondition` line contains the
  import command with the fixture ruleset id.
- `ssl_page_rule_is_flagged` — a disabled page rule carrying an SSL action is
  counted under `Page rules with an SSL action`.
- `dns_mismatch_marks_baseline_incomplete` — a proxied set differing from the
  runbook table forces `Rollback baseline: incomplete`.
- `placeholder_aws_copy_detected` — the AWS shim returns the single-space
  placeholder; the record says `AWS copy synchronization: placeholder` and no
  capability conclusion is bound to it.
- `divergent_token_ids_recorded` — the two verify calls return different ids;
  the record says `divergent`.
- `aws_copy_only_forces_unproven` — with no operator-supplied value, the record
  says `Token under test: aws-copy-only` and `Token capability: unproven`
  regardless of probe results.
- `record_contains_no_credential_material` — the record matches no run of 40 or
  more `[A-Za-z0-9_-]` characters, while the 32-hex zone id is still present.

Verification commands:

- `shellcheck scripts/cf-preflight-inventory.sh scripts/cf-preflight-inventory-test.sh`
- `bash scripts/cf-preflight-inventory-test.sh`
- `seams verify --seam 0004 --slot c1`, then `seams verify --seam 0004 --slot c2`
- `git diff --check` and `git diff --cached --check` after staging

`shellcheck` is present locally but CI runs none, so a clean shellcheck run is an
implementer obligation evidenced in the report, not a CI guarantee.

Slow-path verification is not recommended and there is no applicable e2e suite.
The one live execution against the production zone is the seam's deliverable
rather than a verification step: it runs once, after the Tier 3 human plan
approval, and its evidence is the committed record plus the timestamped evidence
directory under `.seams/RL-412/0004-evidence/`. It is not repeated to satisfy
verification.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A hostile `~/.curlrc` or an edited command turns a read into a write against zone relayhq.io | Outage-level change to live traffic for `app`, `api`, `metrics`, `staging`, `downloads` | Agent must confirm with user | Addressed — `curl -q` first on every invocation, URL and headers from a stdin config, no `-L`, and a self-test asserting the nine-entry GET-only allowlist |
| A 404 from the entrypoint read is an authorization failure read as "no ruleset exists" | 0005 creates a fresh entry-point ruleset for a phase that already has one and deletes every live rule on apply | Agent must confirm with user | Addressed — D6; R4 must return 2xx or the seam halts with OQ-1 unresolved |
| A single unfiltered page-rules read misses the other status | An existing SSL page rule silently overrides 0005's configuration rule, or reappears when re-enabled | Agent may decide | Addressed — R5 and R6 are separate mandatory reads and a one-read run exits non-zero |
| The capability conclusion is bound to the AWS copy while the apply uses the GitHub environment secret | 0005's apply fails with an authorization error mid-change, or runs under a differently scoped credential | Agent must confirm with user | Addressed — D7 token-id comparison, with `placeholder` / `divergent` / `aws-copy-only` all forcing a weaker recorded conclusion |
| `Config Settings Write` cannot be proven without mutating | 0005 is planned on an unverified credential precondition | Agent must ask user what to do | Deferred to seam 0005 — the `unproven` branch of D5 hands it an explicit precondition and a named remediation |
| Token value or token id reaches the committed record or git history | Production credential disclosure in a repository | Agent must confirm with user | Addressed — D3 redaction rule, enforced in the script, asserted by `record_contains_no_credential_material` and re-checked by the `c2` verification command |
| `git add -A` stages the untracked root `preflight.sh` | Scope excess: a non-seam-owned CH-002 artifact enters this seam's diff | Agent may decide | Addressed — path-scoped staging only, asserted by both slot verification commands |
| A stray file under `infra/` enters the diff | `scripts/affected.mjs:119-136` fires `deploy-web`, and a merge to `main` triggers the staging deploy plan and apply | Agent may decide | Addressed — both slot verification commands reject any staged path starting `infra/` |
| The zone's live proxied set differs from the runbook's DNS ownership table | 0005's hostname-scoped expression targets a hostname that is absent or not proxied | Agent may decide | Addressed — R1 is diffed against the table and a mismatch forces `Rollback baseline: incomplete` |
| `downloads.relayhq.io` appears in the inventory and is treated as a strict candidate | Desktop updater breakage from work the master plan places Out of Scope | Agent must check instructions | Addressed — captured as inventory only, with no strict-candidacy judgement recorded |
| The evidence directory is force-added past `.gitignore:7` | Raw responses including headers land in git | Agent may decide | Addressed — `git add -f` is not used in this seam, and the report records the post-commit `git status --porcelain` |

## Dependencies

- Seam 0003 committed.
- Tier 3 human plan approval recorded before any live call — it is the operator's
  authorization to run the script against the production zone.
- An operator holding the `PROD_CLOUDFLARE_API_TOKEN` value out of band, since
  GitHub environment secrets cannot be read back through any API. Without it the
  run proceeds in the degraded `aws-copy-only` mode defined in D7.
- AWS credentials on the checkout resolving to account `731408225964`.
- Local `shellcheck`, `jq`, and `curl` 8.7.1.
