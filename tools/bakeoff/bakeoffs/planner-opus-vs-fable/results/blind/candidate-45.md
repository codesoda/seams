---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "CH-004 preflight decision gate: read-only zone inventory and create-vs-import verdict"
tier: 3
tier_rationale: "Tier 3 because the seam executes against the live production zone with a production secret and carries the `prod-cloudflare-token-secret-handling` risk flag, which forces a Tier 3 floor under **Capability Routing** regardless of the docs-only diff."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "seam/RL-412-0004-cf-preflight-gate"
pr_strategy: "independent seam PRs to main"
seam_pr_shape: independent_pr
merge_strategy: "Independent to main — branch from origin/main, PR targets main (base PR #455 merged)"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "OQ-1 is seam-blocking and Locked Decision 5 requires the CH-004 preflight to be a completed decision gate before strict-mode mechanics are chosen. This seam exists so the create-vs-import decision for the zone's `http_config_settings` entry-point ruleset is made from captured evidence rather than asserted in the Tier 3 plan that will implement it."
summary: "Capture a read-only rollback baseline of zone relayhq.io, decide create-fresh vs import-and-preserve on that evidence, and record a typed verdict on the prod token's write grant."
key_points:
  - "Adds `scripts/cf-preflight-inventory.sh` (GET-only, token from stdin) plus an offline self-test, then a durable decision record at `docs/runbooks/cloudflare-strict-ssl-preflight.md`."
  - "Both OQ-1 outcomes and all three token outcomes are pre-authorized here, so no branch forces a re-plan; `blocked` is a legal terminal verdict."
  - "No `infra/` path is touched and no `terraform` command is run, so the merge triggers no CI reason and no plan file exists."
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

# Seam Plan: 0004 - CH-004 preflight decision gate

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

This seam takes a complete read-only picture of the production Cloudflare zone —
which records are proxied, what SSL mode the zone runs, and every configuration
rule and page rule already in force — and writes it down as a rollback baseline.
On that evidence it locks one decision: whether the follow-on strict-SSL work
creates a fresh entry-point ruleset or imports and preserves the one that already
exists. It also tests the production API token and records, as a typed verdict,
whether that token can be shown to carry the write permission the chosen path
needs.

Why now: OQ-1 is seam-blocking, and Locked Decision 5 requires this preflight to
be a completed decision gate before any strict-mode mechanics are chosen. Seam
0005 cannot be planned honestly until this record exists.

Observably: nothing changes for users or for the zone. Every Cloudflare call is a
read, and the only committed change is documentation plus one operator helper
script.

**Tier 3 detail.** The risky act is not the diff; it is running a helper script
against the live production zone `relayhq.io` while holding
`PROD_CLOUDFLARE_API_TOKEN`, a production secret. The single Proposed Code
Changes entry carrying that risk is `scripts/cf-preflight-inventory.sh` and its
one network function `cf_get()`. Blast radius if the read-only contract fails: a
mutating call against a production zone is outage-level, and a PUT against
`.../rulesets/phases/{phase}/entrypoint` would clobber the zone's single
entry-point ruleset for that phase. Out of scope: any Terraform, any zone-wide
SSL mode change, any token rotation, and the configuration rule itself.

## Discovery Summary

- The merge is CI-silent. `scripts/affected.mjs:119-136` routes any changed file
  under `infra/` into the `deploy-web` and `infra` reasons, and a `deploy-web`
  reason on a merge to `main` triggers the staging deploy workflow (plan +
  apply). This seam changes no `infra/` path. `scripts/affected.mjs:150-165`
  lists specific root markdown files for docs lint and matches nothing under
  `docs/**`. `scripts/` appears in `affected.mjs` only as `scripts/deploy-*.sh`.
  A file named `scripts/cf-preflight-inventory.sh` therefore matches no reason.
- The operator shell is already production-capable: `aws sts get-caller-identity`
  on this checkout returns `arn:aws:iam::731408225964:user/admin`, the prod
  account. Read-only discipline is a procedural property of the script, not a
  property of the credentials in the room.
- The AWS copy of the token is untrustworthy as a test subject.
  `docs/runbooks/cloudflare.md:51-65` states the GitHub environment secrets are
  the provider authentication for the apply and that "The AWS copies are not
  provider authentication for the same apply". The AWS secret at
  `relayhq-prod/cloudflare-api-token` was created with a single-space placeholder
  and populated out of band, and the runbook does not record whether it has been
  synchronized since. GitHub environment secrets cannot be read back through any
  API.
- One page-rules read produces a false baseline. `GET /zones/{zone_id}/pagerules`
  takes a `status` filter that defaults to a single status value, so a single
  unfiltered read returns only rules of that one status. Page rules exist as
  `active` or `disabled`, take precedence over configuration rules, and legacy
  page rules support an SSL setting action.
- A 404 from the entry-point read is not an answer. Cloudflare's published schema
  for `GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint` documents only a
  generic 4XX failure, and the live API returns 404 both for a missing entrypoint
  ruleset and for some authorization failures.
- Token metadata is probably unreadable by the token under test.
  `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups` are
  tagged `API Tokens Read`, a user-scoped permission, and a zone-scoped token
  carries no user-scoped permissions. `GET /user/tokens/verify` is callable with
  the token itself and returns only that token's `id` and `status`.
- Redaction has a small surface. `docs/runbooks/cloudflare.md` already publishes
  zone ID `8b31c6f0d9a24e7f5c08b2ad61e97f43`, account ID
  `2f7e04c9b1a8d3562e90f4c7a8d1b30e`, and all five DNS record IDs. Committing
  those values discloses nothing new.
- An untracked root-level `preflight.sh` from CH-002 exists; it is untracked and
  not ignored, so `git add -A` or `git add .` would stage it. It is a useful
  shape reference — `curl --fail-with-body -sS`, `jq -e '.success == true'`
  assertions, an explicit `PASS` line — and is not seam-owned.
- Verification is local-only. CI runs no shellcheck and no markdownlint or
  prettier config applies to `docs/**`. `shellcheck`, `jq`, `terraform`, `aws`,
  and curl 8.7.1 are present locally. `scripts/kill-ports-test.sh` establishes an
  offline self-test pattern — temp dir, `lsof`/`ps` shimmed as fake executables
  in a `fake_bin` directory prepended to `PATH`, exit codes and output asserted
  with no live dependency — and no job in `.github/`, `package.json`, or
  `affected.mjs` references `*-test.sh`.
- `curl` reads `~/.curlrc` on startup unless `-q` is the first command-line
  option, and a curlrc can inject URLs, methods, request bodies, and redirects.
  Read-only discipline is not achievable without `-q`.

## Seam Boundary

- **Smallest slice now**: two commits. `c1` adds `scripts/cf-preflight-inventory.sh`
  and `scripts/cf-preflight-inventory-test.sh`. The operator then runs the
  committed script once against zone `relayhq.io`. `c2` adds
  `docs/runbooks/cloudflare-strict-ssl-preflight.md` carrying the transcribed
  baseline and the machine-checkable verdict block.
- **Checklist coverage**: CH-004, partial — the preflight decision gate only.
- **Explicit non-scope**: the hostname-scoped configuration rule, its
  `cloudflare_ruleset` and SSL-mode Terraform, its tfvars gate and prod apply
  (seam 0005); any `terraform` invocation, plan-file authorization gate, or use
  of the Locked Decision 6 digest-bound apply procedure; importing the existing
  entry-point ruleset into Terraform state; any zone-wide SSL mode change
  (permanently forbidden by Locked Decision 5); making
  `downloads.relayhq.io` strict-valid; CH-005 origin redirect; CH-006 ALB SG
  lockdown; the CH-007 runbook sweep beyond this baseline; the untracked root
  `preflight.sh`, which must not be staged, modified, or deleted; rotating,
  re-scoping, or creating any Cloudflare API token.
- **Why this is not smaller**: the inventory and the decision cannot be split.
  A baseline with no verdict leaves OQ-1 open and seam 0005 unplannable, and a
  verdict with no baseline is the assertion Locked Decision 5 forbids. The script
  and the record are separate commits rather than separate seams because the
  record's content is unknowable until the reviewed script has run, and the
  script alone accomplishes no checklist item.

## Tier Rationale and Gates

- **Tier evidence**: Tier 3. The committed diff is docs plus an operator helper
  and would read as Tier 1 under **Approval Tiers**, but the seam's act is
  running a production credential against a production zone. **Capability
  Routing** states that risk-flag domains including secrets force Tier 3 floors
  regardless of the router's opinion, and `prod-cloudflare-token-secret-handling`
  is exactly that flag. Locked Decision 7 defaults RL-412 to Tier 3 and admits
  Tier 2 only for a seam that *verifiably* changes no live behavior; here the
  no-change property is enforced by procedure, not by tooling, so it is asserted
  before the fact rather than verified. The declared Tier 2 in the scope is
  rejected on that basis.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before
  implementation, and that approval covers both declared slots. Reviewer approval
  of the report plus a `/discuss` human approval before the final commit and any
  push or PR. `c1` is a local-only intermediate commit sanctioned by the approved
  slot list; nothing is pushed before the report gate.
- **The human plan gate is the authorization to touch prod.** The script is
  written, reviewed, and committed at `c1` before it is pointed at the zone. The
  human approving this plan is approving the exact procedure that will run
  against `relayhq.io`, and the implementer must not run any ad-hoc Cloudflare
  call outside the committed script.
- **Risk alignment**: every row in the risk matrix below is a property of the one
  network function or of the secret handling around it. The seam is not high-tier
  because concerns were bundled; removing the token test would leave the gate
  incomplete against its own `accomplishes` sentence.

## Design Decisions

### D1 — Token source: operator stdin

- **Options considered**: read the AWS Secrets Manager copy at
  `relayhq-prod/cloudflare-api-token`; read the GitHub environment secret;
  require the operator to paste the token on stdin.
- **Approach chosen**: the script reads the token from stdin and from nowhere
  else. It takes no token argument and reads no AWS secret.
- **Rationale**: the AWS copy may not be the credential the apply uses. The
  runbook states the GitHub environment secrets are provider authentication and
  the AWS copies are not, and it does not record whether the AWS copy has been
  synchronized since it was created with a placeholder. Testing the wrong
  credential would produce a false verdict that binds a Tier 3 seam. The GitHub
  environment secret cannot be read back through any API, so the operator is the
  only path to the real value. `scripts/prod-db-dump.sh` already reads its
  secret from stdin and records why — "argv is world-readable via ps" — so this
  matches the established local convention.

### D2 — A committed helper script, not inline runbook commands

- **Options considered**: inline the curl commands in the decision record and
  have the operator paste them; add a helper script under root `scripts/`.
- **Approach chosen**: `scripts/cf-preflight-inventory.sh`, committed and
  reviewed at `c1` before it runs, plus an offline self-test.
- **Rationale**: read-only discipline is enforced by procedure, not tooling, and
  a procedure is only reviewable if it is a fixed artifact. A pasted command is
  re-typed per operator and cannot be reviewed after the fact. Three specific
  guarantees are unavailable to pasted commands: `-q` as the first curl argument
  every time, no caller-supplied URL, and a grep-able absence of mutating flags.
  Root `scripts/` already holds operator helpers of exactly this shape
  (`prod-db-dump.sh`, `analytics-smoke.sh`), and `affected.mjs` references
  `scripts/` only as `scripts/deploy-*.sh`, so a non-`deploy-` name adds no CI
  surface. The script must not be named `deploy-*`.

### D3 — Decision record location: a new file under `docs/runbooks/`

- **Options considered**: append to `docs/runbooks/cloudflare.md`; edit the plan
  document `docs/plans/2026-07-24-origin-https-hardening.md`; add a new file.
- **Approach chosen**: a new file, `docs/runbooks/cloudflare-strict-ssl-preflight.md`.
- **Rationale**: the approved plan document is immutable and its approvals are
  digest-bound, so editing it to record OQ-1's answer would stale the master
  plan's approvals for no gain. `docs/runbooks/cloudflare.md` is the CH-007
  runbook sweep's target and holds standing mutating procedures ("Purging
  cache", "Token rotation", "DNS record rotation"); a one-shot read-only decision
  record sitting between them is easy to misread as a repeatable operation and
  would collide with the sweep. A new path under `docs/` matches no `affected.mjs`
  reason and is the single path seam 0005 reads.

### D4 — Proving the write grant: attempt, then accept `unproven`

- **Options considered**: resolve the token's effective grant from
  `GET /user/tokens/{token_id}` plus `GET /user/tokens/permission_groups`; run a
  `terraform plan` with the full prod variable set as a faithful end-to-end test;
  accept a typed `unproven` verdict with a documented consequence.
- **Approach chosen**: `GET /user/tokens/verify` first as a liveness check, then
  one attempt at the metadata reads. If the metadata reads fail, the verdict is
  `write_grant: unproven` and the gate still closes. No `terraform` command runs
  in this seam.
- **Rationale**: the metadata endpoints are tagged `API Tokens Read`, a
  user-scoped permission, and a zone-scoped token carries no user-scoped
  permissions, so their failure is the *expected* outcome and must not be treated
  as a seam failure. The Terraform route is excluded twice over: it requires a
  `cloudflare_ruleset` resource to plan against, and the boundary declares any
  added or changed `infra/*.tf` resource as reviewer-detected scope excess; and
  it produces a plan file, which Locked Decision 6 classifies as a sensitive
  artifact that must not be committed or pasted. A `plan` also issues reads, not
  writes, so it would not actually prove `Config Settings Write` even at that
  cost. The residual consequence of `unproven` is bounded and non-mutating: seam
  0005's apply fails with an authorization error rather than half-applying, and
  Locked Decision 6's digest-bound apply is the containment. `unproven` therefore
  obliges seam 0005 to open with an out-of-band operator confirmation of the
  token's permissions, recorded as its first step; minting or re-scoping a token
  is out of scope here.

### D5 — Disambiguating the entry-point 404

- **Options considered**: treat 404 as "no entrypoint" and proceed to
  create-fresh; treat any 404 as blocked; disambiguate with a second read that
  requires the same permission group.
- **Approach chosen**: disambiguate. The script issues the phase entry-point read
  and, when it returns 404, a second zone-ruleset read that is tagged with the
  same `Config Settings Read` permission group (the list counterpart of
  `POST /zones/{zone_id}/rulesets`). A 200 on the second read proves the token
  holds `Config Settings Read` for the zone, which makes the 404 mean "no
  entrypoint". A non-200 on the second read means the token's read grant is
  unproven and the 404 is uninterpretable.
- **Rationale**: the live API returns 404 both for a missing entrypoint and for
  some authorization failures, so a bare 404 cannot distinguish create-fresh from
  a permission problem. Guessing create-fresh on an authorization 404 would send
  seam 0005 to create a ruleset into a phase that already holds one, and a zone
  holds at most one entry-point ruleset per phase — the clobber path. If the
  disambiguating read is unavailable under the API version in use, the
  implementer records `entrypoint_state: unknown` and the blocked branch; it does
  not substitute a different call.

### D6 — Page rules read twice, by explicit status

- **Options considered**: one unfiltered read; two reads, `status=active` and
  `status=disabled`.
- **Approach chosen**: two reads, both transcribed into the baseline.
- **Rationale**: the `status` filter defaults to a single status value, so one
  read silently omits an entire class of live objects from the rollback baseline.
  Page rules take precedence over configuration rules and legacy page rules
  support an SSL setting action, so an omitted page rule is exactly the object
  that would silently defeat seam 0005's hostname-scoped rule. A `disabled` rule
  matters too: it can be re-enabled by an operator during the change window.

### D7 — Transcribe evidence, never commit raw responses

- **Options considered**: commit the raw JSON responses as evidence files; commit
  a transcribed, field-selected baseline.
- **Approach chosen**: raw responses are written only under a `mktemp -d`
  directory outside the repository working tree and are never staged. The
  decision record carries a transcribed baseline with the fields named in
  Proposed Code Changes.
- **Rationale**: a raw body contains fields nobody reviewed, which makes
  disclosure the default rather than a decision. Transcription forces per-field
  review at capture time. The script must refuse to write response bodies inside
  the checkout, so `git add -A` cannot stage them even by accident.

### D8 — Redaction rules, decided before capture

- **Commit-allowed**: zone ID, account ID, DNS record IDs, record names, record
  types, and proxied flags — `docs/runbooks/cloudflare.md` already publishes the
  IDs and the DNS ownership table, so committing them discloses nothing new.
- **Commit-allowed**: ruleset id, ruleset `kind`/`name`/`phase`, and each rule's
  id, `action`, `expression`, description, enabled flag, and
  `action_parameters`; page rule targets, actions, and status; the zone SSL mode
  value. Seam 0005 must reproduce every existing rule verbatim, so withholding
  this text would defeat the baseline's only purpose.
- **Commit-forbidden**: the token value; the token `id` and `status` returned by
  `GET /user/tokens/verify`; any `Authorization` header; any raw response file;
  any Terraform plan file or excerpt. The token id is the handle the
  token-management endpoints take, so it belongs with credential metadata, and
  nothing downstream needs it. The record states `token_id: <redacted>`.
- **Commit-forbidden**: DNS record `content` values. The baseline needs which
  records are proxied, not where they point, and non-proxied records' content
  would disclose origin addresses that Cloudflare otherwise hides.

### D9 — Two commit slots

- **Options considered**: one commit containing script and record; two slots.
- **Approach chosen**: `commit_slots: 2`, with the prod run between them.
- **Rationale**: the artifact pointed at production must be the reviewed
  artifact. Committing the script first fixes its content by digest before the
  operator runs it, so the report can state which exact script produced the
  evidence. One commit would mean the script that ran and the script that was
  reviewed are related only by assertion. Two slots also give the blocked branch
  a clean stopping point: `c1` stands on its own if the run yields
  `decision: blocked`.

## Proposed Code Changes

### `scripts/cf-preflight-inventory.sh` (new) — CH-004

Operator-run, GET-only inventory of zone `relayhq.io`. Follows the local
operator-helper shape: docstring header, `set -euo pipefail`, usage block, and
the fail-closed assertion style of the CH-002 preflight —
`curl --fail-with-body -sS`, `jq -e '.success == true'`, an explicit `PASS` line.

Contract:

```
usage: cf-preflight-inventory.sh            # token on stdin, no arguments
stdin: the Cloudflare API token under test, one line
stdout: one `key=value` line per verdict field, then PASS or FAIL: <reason>
exit:  0 = every question answered (including decision=blocked with a stated reason)
       non-zero = the procedure could not complete; no verdict may be transcribed
```

Invariants the implementer must preserve, each individually checkable:

- **One network function.** `cf_get()` is the only place `curl` appears. It takes
  a path, never a full URL, and joins it to a constant base plus the zone ID.
  The script accepts no URL from the caller.
- **`-q` is the first curl argument, always.** Without it `curl` reads
  `~/.curlrc`, which can inject URLs, methods, request bodies, and redirects —
  the one configuration that can turn this script into a mutating one.
- **No mutating flag anywhere in the file**: no `-X`, `--request`, `-d`,
  `--data*`, `-T`, `--upload-file`. Verified by grep, not by reading.
- **The token never reaches argv.** It is read from stdin into a shell variable
  and handed to curl through a file created under `umask 077` in a `mktemp -d`
  directory removed by an `EXIT` trap, or through a curl config on stdin; either
  satisfies the contract. `set -x` is forbidden and the token is never echoed.
- **No response body is written inside the repository working tree.** All capture
  goes to the `mktemp -d` directory, whose path is printed on the last line.
- **`--fail-with-body`** is required: the entry-point 404 is a typed expected
  outcome whose body is needed, not an error to be swallowed.

Reads issued, in order. Exact endpoint paths for the zone-settings and DNS-record
reads are not fixed by this plan; the implementer resolves them from Cloudflare's
published API reference and records the verbatim URL of every call in the
decision record. The constraints are fixed: GET only, one zone, no query
parameter other than the page-rules `status` filter and pagination.

1. `GET /user/tokens/verify` — liveness. Non-success ⇒ `token_state: invalid`,
   `FAIL:`, and **no zone read is attempted**.
2. `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups` —
   attempted once. Success ⇒ evaluate whether the policies grant
   `Config Settings Write` on this zone and set `write_grant` accordingly.
   Failure ⇒ `write_grant: unproven`, which is not an error (D4).
3. `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint` — the
   OQ-1 read.
4. On 404 only: the zone-ruleset list read, per D5.
5. The zone SSL mode read — the value is transcribed verbatim and never changed.
6. The zone DNS records list — name, type, proxied flag, and id per record;
   `content` is dropped at capture per D8. Expect the four proxied records `app`,
   `api`, `metrics`, `staging`, plus `downloads.relayhq.io`; a divergence from
   that set is a finding to record, not an error.
7. `GET /zones/{zone_id}/pagerules?status=active` and
   `GET /zones/{zone_id}/pagerules?status=disabled` — per D6.

Branch table, evaluated after the reads and printed as the verdict:

| Entry-point read | Disambiguating read | `entrypoint_state` | `decision` |
| --- | --- | --- | --- |
| 200 with ≥1 rule | not issued | `present` | `import-and-preserve` |
| 200 with 0 rules | not issued | `present` | `import-and-preserve` |
| 404 | 200 | `absent` | `create-fresh` |
| 404 | non-200 | `unknown` | `blocked` |
| other non-200 | not issued | `unknown` | `blocked` |

A ruleset that exists with zero rules still resolves to import: a zone holds at
most one entry-point ruleset per phase, so create-fresh would target an occupied
slot.

### `scripts/cf-preflight-inventory-test.sh` (new) — CH-004

Offline self-test, following `scripts/kill-ports-test.sh`: temp dir, `curl` and
`jq` shimmed as fake executables in a `fake_bin` directory prepended to `PATH`,
canned JSON fixtures, exit codes and output asserted with no live dependency. No
job in `.github/`, `package.json`, or `affected.mjs` references `*-test.sh`, so
this adds no CI surface. The `curl` shim records every invocation's argv so the
argument-level invariants are assertable.

### `docs/runbooks/cloudflare-strict-ssl-preflight.md` (new) — CH-004

The durable decision record. Four parts:

1. **Procedure** — how the script is run, the token source (D1), and the verbatim
   URL of every call the run issued.
2. **Baseline** — the transcribed inventory under D8's field rules: proxied
   records; the zone SSL mode value; the entry-point ruleset's id, `kind`,
   `name`, `phase`, and every rule verbatim; both page-rule status sets, with any
   rule carrying an SSL setting action called out explicitly.
3. **Verdict** — a fenced block with these exact keys, one per line, so it is
   greppable:

```yaml
entrypoint_state: present | absent | unknown
ruleset_id: <id> | null
existing_rule_count: <n>
decision: create-fresh | import-and-preserve | blocked
token_state: valid | invalid
write_grant: proven | unproven
page_rule_ssl_conflict: none | present
captured_at: YYYY-MM-DD
```

4. **What this binds** — the obligations each branch places on seam 0005:
   - `import-and-preserve` ⇒ seam 0005 imports
     `zones/<zone_id>/<ruleset_id>` and transcribes every rule in the baseline
     into configuration before adding its own, because Terraform manages every
     rule of a ruleset it declares and a rule omitted from configuration is
     deleted on apply.
   - `create-fresh` ⇒ seam 0005 declares `cloudflare_ruleset` with the required
     `kind`, `name`, and `phase`, and a `rules` list holding only the
     hostname-scoped rule with `action_parameters.ssl = "strict"`.
   - `blocked` ⇒ seam 0005 is not authorized; the named next input is a confirmed
     read grant for the zone, obtained out of band.
   - `write_grant: unproven` ⇒ seam 0005 opens with an out-of-band operator
     confirmation of the token's permissions.
   - `page_rule_ssl_conflict: present` ⇒ seam 0005 must resolve the page rule
     first, because page rules take precedence over configuration rules.
   - In every branch: `cloudflare_zone_setting` is not to be used for the zone's
     SSL mode; the flip is hostname-scoped, permanently, per Locked Decision 5.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Add the GET-only inventory script and its offline self-test; nothing has run against the zone yet | `scripts/cf-preflight-inventory.sh`, `scripts/cf-preflight-inventory-test.sh` | `shellcheck scripts/cf-preflight-inventory.sh scripts/cf-preflight-inventory-test.sh && bash scripts/cf-preflight-inventory-test.sh` |
| c2 | Add the decision record with the transcribed baseline and the typed verdict | `docs/runbooks/cloudflare-strict-ssl-preflight.md` | `bash -c 'set -e; f=docs/runbooks/cloudflare-strict-ssl-preflight.md; grep -qE "^entrypoint_state: (present\|absent\|unknown)$" "$f"; grep -qE "^decision: (create-fresh\|import-and-preserve\|blocked)$" "$f"; grep -qE "^write_grant: (proven\|unproven)$" "$f"; ! grep -qiE "authorization:\|bearer " "$f"'` |

## Production Deploy Safety

- No path under `infra/` is added or changed, so the `deploy-web` and `infra`
  reasons at `scripts/affected.mjs:119-136` do not fire and the merge to `main`
  triggers no staging deploy. This is the seam's primary deploy-safety property
  and the reviewer should check it as a diff-level fact.
- No `terraform` command runs. No plan file is produced, so Locked Decision 6's
  sensitive-artifact rule has nothing to bind in this seam.
- Staging is by explicit path only: `git add scripts/cf-preflight-inventory.sh`,
  `git add scripts/cf-preflight-inventory-test.sh`, `git add docs/runbooks/cloudflare-strict-ssl-preflight.md`.
  `git add -A` and `git add .` are forbidden for the whole seam because they
  would stage the untracked root `preflight.sh`. `git add -f` is forbidden
  because it overrides the `.gitignore:7` ignore of `.seams/`.
- Branch from `origin/main`; the PR targets `main` (base PR #455 merged). Nothing
  is pushed or published before the Tier 3 report gate; `c1` is local-only.

## Test Plan

Offline self-test cases in `scripts/cf-preflight-inventory-test.sh`, by name and
expected outcome:

- `entrypoint_absent_read_ok` — entry-point 404, disambiguating read 200; exit 0,
  `entrypoint_state=absent`, `decision=create-fresh`.
- `entrypoint_present_with_rules` — entry-point 200 with two rules; exit 0,
  `decision=import-and-preserve`, `existing_rule_count=2`.
- `entrypoint_present_zero_rules` — entry-point 200 with an empty rules list;
  exit 0, `decision=import-and-preserve`.
- `both_reads_404` — exit 0 with `entrypoint_state=unknown`,
  `decision=blocked`, and a `FAIL:` reason line naming the ambiguity.
- `token_verify_fails` — exit non-zero, `token_state=invalid`, and the curl shim
  log contains no `/zones/` URL.
- `token_metadata_forbidden` — metadata reads return 403; exit 0,
  `write_grant=unproven`, and the zone reads still ran.
- `page_rules_both_statuses_read` — the shim log contains one request with
  `status=active` and one with `status=disabled`.
- `page_rule_with_ssl_action` — a page rule carrying an SSL setting action in
  either status set yields `page_rule_ssl_conflict=present`.
- `curl_always_quiet` — every recorded curl invocation has `-q` as its first
  argument.
- `no_mutating_flags` — a grep over the script source finds no `-X`,
  `--request`, `-d`, `--data`, `-T`, or `--upload-file`.
- `no_capture_inside_repo` — the shim log shows no output path inside the
  checkout.

Verification commands:

```
shellcheck scripts/cf-preflight-inventory.sh scripts/cf-preflight-inventory-test.sh
bash scripts/cf-preflight-inventory-test.sh
git status --porcelain            # must still show `?? preflight.sh`
git diff --cached --name-only     # must contain no path under infra/
git diff --check && git diff --cached --check
```

Slow-path verification: none exists for this seam and none should be invented.
The verifier must not run the inventory script against the zone; the prod run is
a single operator execution under the Tier 3 plan approval, and a second run
would double the live-zone exposure for no added confidence. The verifier's scope
is the offline self-test, shellcheck, the staging checks above, and the redaction
rules in D8 read against the committed record.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A curlrc injects a method or body because `-q` was omitted | A mutating call against the production zone; outage-level | Agent must check instructions | Addressed — `-q` first is a pinned invariant, asserted by `curl_always_quiet` |
| A bare 404 on the entry-point read is read as "no entrypoint" | Seam 0005 creates into an occupied phase slot and clobbers the zone's single entry-point ruleset | Agent must confirm with user | Addressed — D5 disambiguation; `unknown` routes to `blocked` |
| Page rules read once, so `disabled` rules are invisible | The rollback baseline is incomplete, and a re-enabled page rule silently overrides seam 0005's configuration rule | Agent may decide | Addressed — D6 two reads, `page_rule_ssl_conflict` in the verdict |
| The token is tested from the AWS copy rather than the credential the apply uses | A `proven` verdict for the wrong credential binds a Tier 3 seam | Agent must confirm with user | Addressed — D1 stdin only |
| The token reaches argv or a repo file | Production credential disclosed to any local process or to git history | Agent must check instructions | Addressed — stdin, `umask 077` temp file, `EXIT` trap, no `set -x` |
| `git add -A` stages the untracked root `preflight.sh` | Scope excess in a Tier 3 seam; a CH-002 leftover enters history unreviewed | Agent may decide | Addressed — explicit-path staging only |
| A raw response body is committed | Unreviewed fields, possibly including origin addresses, are published | Agent may decide | Addressed — D7 capture outside the tree, D8 field rules |
| `write_grant` cannot be proven non-mutatively | Seam 0005's apply fails on authorization | Agent must confirm with user | Addressed — `unproven` is a legal terminal verdict; consequence is a non-mutating 403 bounded by Locked Decision 6 |
| The run yields `blocked` | CH-004 does not complete in this seam | Agent must ask user what to do | Open question — pre-authorized branch; the record names the required out-of-band input and seam 0005 stays unplanned |
| An `infra/` file is touched to make a Terraform test possible | `deploy-web` fires on merge and a staging plan+apply runs; boundary breach | Agent must confirm with user | Addressed — no `terraform` in this seam; `git diff --cached --name-only` check |

## Dependencies

- Seam 0003 committed.
- Human `/discuss` approval of this plan before implementation — it is the
  authorization to run against the production zone.
- An operator holding the value of the GitHub environment secret
  `PROD_CLOUDFLARE_API_TOKEN`, supplied out of band, available to paste on stdin.
- `c1` committed before the prod run, so the evidence names a fixed script.
