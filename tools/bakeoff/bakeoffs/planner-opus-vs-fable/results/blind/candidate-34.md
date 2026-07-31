---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "CH-004 Cloudflare preflight decision gate"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the seam runs a production API token against the live prod zone, and its read-only guarantee is procedural rather than tool-enforced, so the human plan gate is the only control that authorizes the run."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "feat/rl412-ch004-cf-preflight-gate"
pr_strategy: "independent seam PRs to main"
seam_pr_shape: independent_pr
merge_strategy: "Independent to main — branch from origin/main, PR targets main; base PR #455 is merged."
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "CH-004 is split so that the evidence deciding the strict-mode mechanics exists before those mechanics are planned. Locked Decision 5 requires the preflight to be a completed decision gate, and OQ-1 blocks seam 0005 until the zone's http_config_settings entry-point ruleset is known to exist or not. This seam produces the read-only capture procedure, the committed rollback baseline, and the create-fresh vs import-and-preserve decision record that binds 0005."
summary: "Capture the relayhq.io proxied-record, SSL-mode, ruleset and page-rule baseline read-only, then commit the create-fresh vs import-and-preserve decision and the prod token's proven capability envelope."
key_points:
  - "Two slots: the reviewed read-only script lands before it is ever run against prod, then the operator's projected output becomes the committed decision record."
  - "Three pre-authorized outcomes — create-fresh, import-and-preserve, blocked — so no zone state can force a re-plan."
  - "No infra/** path is touched, so scripts/affected.mjs:119-136 never routes this seam into deploy-web or infra."
depends_on: ["0003"]
expected_files:
  - scripts/cf-zone-preflight.sh
  - scripts/cf-zone-preflight-test.sh
  - docs/evidence/2026-07-24-rl412-ch004-cf-preflight.md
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

# Seam Plan: 0004 - CH-004 Cloudflare preflight decision gate

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

This seam takes a complete, read-only picture of what is currently configured on
the production `relayhq.io` zone, and writes down the one decision that picture
determines: whether the upcoming hostname-scoped strict-SSL rule must be built
fresh or must adopt an existing rule set without destroying what is already
there. It also tests what the production Cloudflare token is actually allowed to
do, and records the answer.

This is needed now because the strict-mode mechanics cannot be designed before
the evidence exists; the open question about the zone's existing rule set blocks
the next seam entirely. Nothing about the zone changes and no user or operator
sees any behavior difference — the observable output is a committed evidence
document and a small operator script.

**Tier 3 detail.** The risky action is not a code change: it is an operator
executing the production Cloudflare API token against the live production zone,
with read-only behavior guaranteed by the script's contents rather than by any
tool that could block a write. The Proposed Code Changes entry carrying it is
`scripts/cf-zone-preflight.sh`, specifically its request-construction contract.
Blast radius if that contract is wrong: a mutating call against the prod zone,
which the scope calls outage-level. Nothing in `infra/**` is touched, no
Terraform runs, no Cloudflare object is created, updated, or deleted, and no
SSL mode value is sent to the zone in any form.

## Discovery Summary

- The runbook already publishes the zone ID `8b31c6f0d9a24e7f5c08b2ad61e97f43`,
  the account ID `2f7e04c9b1a8d3562e90f4c7a8d1b30e`, and all five DNS record
  IDs. Redaction of those identifiers would be theater; the redaction rule below
  is therefore about token material and origin addresses, not about IDs.
- The token that actually authenticates the prod apply is the GitHub environment
  secret `PROD_CLOUDFLARE_API_TOKEN`, and GitHub environment secrets cannot be
  read back through any API. No automated path to the authoritative token value
  exists, so the live run is necessarily operator-driven.
- The AWS Secrets Manager copy at `relayhq-prod/cloudflare-api-token` was created
  with a single-space placeholder and the runbook does not record whether it has
  been synchronized. It is therefore unusable as the token under test.
- `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups` are
  tagged `API Tokens Read`, a user-scoped permission, and a zone-scoped token
  carries no user-scoped permissions. Policy introspection of the token under
  test cannot be assumed to work, so the plan does not depend on it.
- `GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint` returns 404 both for
  a missing entry-point ruleset and for some authorization failures. A bare 404
  is not evidence of absence, and this is the single most dangerous ambiguity in
  the seam.
- `GET /zones/{zone_id}/pagerules` takes a `status` filter that defaults to one
  status value, so one unfiltered call cannot enumerate the page-rule surface
  the scope requires as a rollback baseline.
- `curl` reads `~/.curlrc` unless `-q` is the first command-line option, and a
  curlrc can inject URLs, methods, request bodies, and redirects. Without `-q`,
  a script containing only GET calls is not a read-only script.
- `scripts/affected.mjs:150-165` references `scripts/` only as
  `scripts/deploy-*.sh`, and matches nothing under `docs/**`. A new
  `scripts/cf-zone-preflight.sh` and new docs files trigger no CI reason.
- `scripts/kill-ports-test.sh` establishes an in-repo precedent for offline
  self-tests that shim executables into a `fake_bin` directory prepended to
  `PATH`, and no job in `.github/`, `package.json`, or `affected.mjs` references
  `*-test.sh`. That precedent makes the branch logic testable without the zone.
- The untracked root-level `preflight.sh` from CH-002 is untracked but not
  ignored, so `git add -A` or `git add .` would stage it. `.gitignore:7` ignores
  `.seams/`, and `git add -f` would override that ignore.

## Seam Boundary

- **Smallest slice now**: two commits. `c1` adds a reviewed read-only capture
  script and its offline self-test. `c2` adds the evidence document holding the
  captured baseline plus the locked create-fresh / import-and-preserve /
  blocked decision, and one cross-reference line in
  `docs/runbooks/cloudflare.md`.
- **Checklist coverage**: CH-004, preflight portion only. The seam does not
  finish CH-004.
- **Explicit non-scope**: the hostname-scoped configuration rule, its
  `cloudflare_ruleset` Terraform, its tfvars gate, and its prod apply, all of
  which belong to seam 0005; any `terraform apply` or plan-file authorization
  gate; importing the existing entry-point ruleset into Terraform state; any
  zone-wide SSL mode change, permanently forbidden by Locked Decision 5; making
  `downloads.relayhq.io` strict-valid; CH-005 origin redirect; CH-006 ALB SG
  lockdown; the CH-007 runbook sweep beyond the one cross-reference line;
  rotating, re-scoping, or creating any Cloudflare API token; and the untracked
  root-level `preflight.sh`, which must not be staged, modified, or deleted.
- **Why this is not smaller**: capture and decision cannot be split. Splitting
  them would commit a baseline with no decision attached, and would require a
  second execution of the prod token against the live zone to close the gate —
  doubling the exposure that `live-prod-zone-inspection` and
  `prod-cloudflare-token-secret-handling` exist to bound. The two commit slots
  already separate the reviewable halves without a second live run.

## Tier Rationale and Gates

- **Tier evidence**: the committed diff is docs plus two unreferenced shell
  files, which is Tier 1 shaped by **Approval Tiers**. The tier is set by the
  riskiest surface of the seam, not by the diff. That surface is an operator
  executing `PROD_CLOUDFLARE_API_TOKEN` against the live production zone under
  a read-only guarantee that no tool enforces. Locked Decision 7 permits a Tier
  2 argument only where a seam "verifiably changes no live behavior"; here the
  verification is the script text and a human reading it, which is exactly what
  the Tier 3 plan gate provides. The seam's output additionally binds a later
  Tier 3 seam, so an error here propagates past its own review.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before
  implementation, and that approval covers the declared two-slot list. Reporter
  and report-reviewer approval plus a `/discuss` human approval before the final
  commit and any publication. Slot `c1` is a local-only work product sanctioned
  by the approved slot list. The human plan approval is also the authorization
  for the operator to run the script against prod; no live call is made before
  it.
- **Risk alignment**: every row in the risk matrix is a property of the one
  concern this seam has — reading production without writing to it, and writing
  down what was read without leaking it. No independent concerns are bundled, so
  there is nothing to split out.

## Design Decisions

### Final tier: 3, not the provisionally scoped 2

- **Options considered**: (a) Tier 2 as provisionally scoped, on the grounds
  that every zone interaction is a read and the diff is evidence; (b) Tier 3.
- **Approach chosen**: Tier 3, `requires_human_approval: true`.
- **Rationale**: the scope's own flag `read-only-discipline-enforced-by-procedure-not-by-tooling`
  is the refutation of (a). Locked Decision 7's Tier 2 escape hatch requires the
  no-live-behavior-change property to be *verifiable*; nothing in this repo
  verifies it, since CI runs no shellcheck and there is no proxy or policy layer
  between the script and the zone. The only available verifier is a human
  reading the request-construction contract before the token is used, which is
  the Tier 3 plan gate. The secrets-domain flag
  `prod-cloudflare-token-secret-handling` independently applies Tier 3 routing
  floors, so Tier 2 would in practice buy no gate reduction while removing the
  one control that matters.

### A committed script, not inline runbook commands

- **Options considered**: (a) inline the commands in the evidence document or
  the runbook, and have the operator paste them; (b) commit a reviewed script
  under `scripts/`; (c) reuse or extend the untracked root `preflight.sh`.
- **Approach chosen**: (b), `scripts/cf-zone-preflight.sh`.
- **Rationale**: (c) is forbidden — the scope names the untracked `preflight.sh`
  as not seam-owned and instructs that it not be staged, modified, or deleted.
  (a) fails the seam's central control: when the read-only guarantee is
  procedural, the reviewed artifact and the executed artifact must be the same
  bytes, and pasted command blocks are edited in flight with no review of what
  actually ran. A committed script is diffable by the reviewer, greppable by the
  method allow-list check, testable offline against the
  `scripts/kill-ports-test.sh` precedent, and re-runnable for the freshness
  re-check that 0005 needs. Its cost is one new file in `scripts/`, which
  `scripts/affected.mjs:150-165` does not match because the file is not named
  `deploy-*.sh`.

### The script writes no files; it prints projected JSON to stdout

- **Options considered**: (a) the script writes captured JSON to an output path;
  (b) the script prints a projected JSON document to stdout only.
- **Approach chosen**: (b).
- **Rationale**: (a) creates a way for a raw API response to land in the working
  tree and be swept up by a careless `git add`, in a repo where an untracked
  root-level file already sits waiting for exactly that mistake. With (b) the
  only path from API response to disk runs through the operator, and no
  intermediate file with unredacted content exists to be committed.

### Redaction by projection, not by post-hoc scrubbing

- **Options considered**: (a) capture raw responses, then scrub before commit;
  (b) project each response through `jq` to a fixed key set, so unredacted
  content never leaves the process.
- **Approach chosen**: (b).
- **Rationale**: (a) is unsafe in a git repo — a scrubbed file whose earlier
  content reached an earlier commit is not redacted, and the scrub is a manual
  step with no failing check behind it. (b) makes the redaction a property of
  the reviewed script rather than of operator diligence. The grep gate in the
  Test Plan is then a backstop against a projection bug, not the primary control.

The committable / non-committable split is pinned as follows.

Committable, because the runbook already publishes the identifiers and the rest
is configuration state the rollback baseline needs: zone ID, account ID, DNS
record IDs, record names, record type, `proxied` flag, zone SSL mode value,
ruleset ID, ruleset `kind`, `name`, `phase`, every rule's identifier, `action`,
`expression`, `action_parameters`, enabled flag, description, and position;
page-rule ID, targets, actions, status, and priority; HTTP status codes; the
API envelope's `success` value and any error `code` and `message`.

Never committable: the token value in any form; the `id` and `status` payload of
`GET /user/tokens/verify`, which is token metadata identifying the credential;
any raw unprojected response body; DNS record `content`, redacted to
`<redacted-origin>` because Cloudflare proxying exists to conceal origin
addresses and the ALB security-group lockdown is still open work under CH-006;
and any Terraform plan file, plan path content, or pasted plan output, per
Locked Decision 6.

### `-q` first on every curl invocation, enforced by an allow-list grep

- **Options considered**: (a) rely on the script containing only GET calls;
  (b) require `-q` as the first option of every invocation and add a static
  check that no mutating verb or body flag appears anywhere in the file.
- **Approach chosen**: (b).
- **Rationale**: (a) is false. A `~/.curlrc` on the operator's machine can
  inject URLs, methods, request bodies, and redirects, so a script of pure GETs
  can issue a POST against the zone without a single mutating token in its
  source. `-q` must be first or it does not suppress the file. The static check
  exists because the human gate approves source text, and a text-level assertion
  is the only thing that keeps a later edit inside the approved contract.

### Token capability: prove Read, record Write as unproven, and bind 0005

- **Options considered**: (a) verify the token, read its policies via
  `GET /user/tokens/{token_id}`, and resolve the grant against
  `GET /user/tokens/permission_groups`; (b) run `terraform plan` with the full
  prod variable set as a faithful end-to-end capability test; (c) attempt a
  write and reverse it; (d) prove `Config Settings Read` positively, establish
  that policy introspection is unavailable, and record `Config Settings Write`
  as unprovable by any non-mutating means.
- **Approach chosen**: (d).
- **Rationale**: (a) cannot be relied on, because both introspection endpoints
  are tagged `API Tokens Read`, a user-scoped permission that a zone-scoped
  token does not carry; `GET /user/tokens/verify` is callable with the token
  itself but returns only `id` and `status`, which does not resolve an effective
  per-zone grant. (b) does not test what it claims: a Terraform plan exercises
  read operations, so it demonstrates `Config Settings Read` and nothing more,
  while producing a sensitive plan file that Locked Decision 6 forbids
  committing or pasting, and while risking a change under `infra/`, which
  `scripts/affected.mjs:119-136` routes into both `deploy-web` and `infra` CI
  reasons whose merge to `main` triggers a staging deploy plan and apply. (c) is
  a mutation and is out of bounds. (d) is the honest result: the read
  operations are tagged `Config Settings Read` and the write operations
  `PUT /zones/{zone_id}/rulesets/phases/{phase}/entrypoint` and
  `POST /zones/{zone_id}/rulesets` are tagged `Config Settings Write`, and
  holding Read does not imply holding Write. The gate therefore records the
  Write question as unresolved-by-construction and converts it into a binding
  constraint on 0005 rather than a guess: 0005 must be structured so the ruleset
  write is the only mutating operation in its apply, so that a `Config Settings
  Write` denial fails that apply having changed nothing else, and a denial is
  handled as an out-of-band token action rather than as a 0005 finding. The
  scope's "carries (or lacks)" requirement is satisfied by a tested, recorded
  outcome in which "lacks" includes "not demonstrable without mutating".

### 404 on the phase entrypoint is not evidence of absence

- **Options considered**: (a) treat a 404 from
  `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint` as
  "no entry-point ruleset exists"; (b) require an independent proof that the
  token holds `Config Settings Read` on this zone before a 404 may be read as
  absence.
- **Approach chosen**: (b).
- **Rationale**: the published schema documents only a generic 4XX failure, and
  the live API returns 404 both for a missing entrypoint and for some
  authorization failures. Under (a) an authorization failure would be recorded
  as absence, 0005 would choose create-fresh, and a create against a zone that
  already holds an entry-point ruleset for that phase runs straight into the
  `single-entry-point-ruleset-clobber-risk-downstream` flag, since a zone holds
  at most one entry-point ruleset per phase. The proof required by (b) is a
  200 from a zone-scoped ruleset read other than the phase entrypoint; those
  read operations carry the same `Config Settings Read` tag, so a 200 from one
  and a 404 from the other isolates the 404 to absence. If the proving read does
  not return 200, the run is inconclusive and the gate fails closed.

### Page rules are read once per status value

- **Approach chosen**: two explicit reads of `GET /zones/{zone_id}/pagerules`,
  one with `status=active` and one with `status=disabled`, both recorded.
- **Rationale**: only reasonable approach, because the endpoint's `status`
  filter defaults to a single status value and a single unfiltered read returns
  only rules of that one status — which would leave the "complete existing
  page-rule surface" the scope demands as a rollback baseline silently partial.
  Both statuses matter downstream: page rules take precedence over configuration
  rules and legacy page rules support an SSL setting action, so an active one
  can override 0005's rule today and a disabled one can override it the moment
  someone re-enables it.

### Evidence lives in `docs/`, and the approved plan document is not edited

- **Options considered**: (a) write the decision record under `.seams/RL-412/`;
  (b) append it to `docs/runbooks/cloudflare.md`; (c) a new dated document under
  `docs/evidence/` plus one cross-reference line in the runbook; (d) tick OQ-1
  in `docs/plans/2026-07-24-origin-https-hardening.md`.
- **Approach chosen**: (c).
- **Rationale**: (a) is not durable in the repo, because `.gitignore:7` ignores
  `.seams/` and the only way to commit there is `git add -f`, which this plan
  forbids for staging-discipline reasons. (b) buries a point-in-time baseline
  inside the document an operator reads during an incident, and the runbook
  already carries "Purging cache" and "DNS record rotation" sections whose
  procedures must stay findable. (d) is prohibited by the artifact rules: the
  approved plan document is immutable and approval records bind its SHA-256
  digest, so editing it would stale both approvals and route the plan back to
  review. OQ-1's resolution is therefore recorded in the evidence document and
  traced through the seam's `checklist_ids` and ledger records. The single
  cross-reference line in the runbook exists so the baseline is reachable from
  the document an operator actually opens; the rest of the runbook sweep stays
  with CH-007.

## Proposed Code Changes

### `scripts/cf-zone-preflight.sh` (new) — advances CH-004

Operator-run read-only capture. Follows the conventions already present in root
`scripts/`: docstring header, `set -euo pipefail`, usage block, and the secret
read from stdin rather than argv, matching `prod-db-dump.sh` and its comment
that "argv is world-readable via ps".

Pinned contract:

- The API token is read from stdin. The token must never appear in argv, in
  shell history, in any file outside a mode-0600 temporary file removed by an
  `EXIT` trap, or in any output stream. The implementer may satisfy this with
  curl's configuration-from-stdin mechanism or with a 0600 header file plus a
  trap; both are acceptable, nothing else is.
- Every curl invocation begins with `-q` as its first option, and uses
  `--fail-with-body -sS`. Every response is asserted with `jq -e '.success == true'`
  before use, matching the fail-closed assertion style already used by CH-002's
  operator probe.
- Only GET requests are issued. No `-X` with a mutating verb, no `-d`, no
  `--data*`, no `--upload-file`, no request to `purge_cache`, and no request
  carrying any SSL-mode value.
- The zone ID defaults to `8b31c6f0d9a24e7f5c08b2ad61e97f43` and is overridable
  by argument. The account ID is not used.
- Two of the request paths are fixed here because their semantics are
  load-bearing:
  `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint`, and
  `GET /zones/{zone_id}/pagerules` called twice, once with `status=active` and
  once with `status=disabled`. The remaining reads — proxied DNS record
  inventory, zone SSL mode, and the ruleset read used as the `Config Settings
  Read` proof — use their documented GET endpoints, which the implementer
  resolves from Cloudflare's published API reference. The method allow-list
  above is what makes that resolution safe, not the specific paths.
- Output is a single JSON document on stdout, projected field by field with
  `jq`. Nothing is written to disk. The projection is the redaction mechanism,
  so the key set is fixed:

```json
{
  "captured_at_utc": "<ISO-8601>",
  "zone_id": "<zone id>",
  "ssl_mode": "<zone ssl mode value>",
  "dns_records": [{ "id": "", "name": "", "type": "", "proxied": true, "content": "<redacted-origin>" }],
  "page_rules_active": [{ "id": "", "targets": [], "actions": [], "status": "active", "priority": 0 }],
  "page_rules_disabled": [{ "id": "", "targets": [], "actions": [], "status": "disabled", "priority": 0 }],
  "entrypoint": {
    "state": "present|absent|inconclusive",
    "ruleset_id": "",
    "kind": "", "name": "", "phase": "http_config_settings",
    "rules": [{ "id": "", "action": "", "expression": "", "action_parameters": {}, "enabled": true, "description": "", "position": 0 }]
  },
  "token": { "verify_ok": true, "read_probe": "pass|fail", "write_probe": "unprovable" },
  "decision": "create_fresh|import_and_preserve|blocked"
}
```

- Branch and exit-code contract, asserted by the offline self-test:
  - Ruleset read proof returns 200 and the phase entrypoint returns 200 ⇒
    `entrypoint.state = "present"`, `decision = "import_and_preserve"`, final
    line `PASS import_and_preserve`, exit `0`.
  - Ruleset read proof returns 200 and the phase entrypoint returns 404 ⇒
    `entrypoint.state = "absent"`, `decision = "create_fresh"`, final line
    `PASS create_fresh`, exit `0`.
  - Ruleset read proof does not return 200, or any other read fails its
    `.success == true` assertion ⇒ `entrypoint.state = "inconclusive"`,
    `decision = "blocked"`, final line `BLOCKED <reason>`, exit `3`.
  - Missing or empty stdin token, or a bad argument ⇒ usage message, exit `2`.
  - Any other unexpected failure ⇒ exit `1`.
- `token.verify_ok` is derived from `GET /user/tokens/verify`, which is callable
  with the token under test. The returned `id` and `status` are consumed and
  discarded; only the boolean is emitted. `token.write_probe` is the constant
  `"unprovable"`, because no non-mutating proof of `Config Settings Write`
  exists.

### `scripts/cf-zone-preflight-test.sh` (new) — advances CH-004

Offline self-test, modelled on `scripts/kill-ports-test.sh`: build a temp dir,
shim `curl` and `jq`-adjacent inputs as fake executables in a `fake_bin`
directory prepended to `PATH`, feed canned response fixtures, and assert exit
codes and projected output with no live dependency. Required cases, one per
branch: present, absent, inconclusive-via-failed-read-proof, missing-token
usage error, and a redaction case asserting that a fixture DNS `content` value
never appears in stdout. No job in `.github/`, `package.json`, or
`affected.mjs` references `*-test.sh`, so this file is CI-inert by construction.

### `docs/evidence/2026-07-24-rl412-ch004-cf-preflight.md` (new) — advances CH-004

The durable decision record and rollback baseline. Required sections, in order:

1. **Capture metadata** — UTC timestamp of the run, who ran it, and
   `token.verify_ok`. The token's `id` is not recorded.
2. **Zone baseline** — current SSL mode value, stated as the value to restore.
3. **Proxied record inventory** — one row per record with ID, name, type, and
   `proxied`, with origin content redacted. The five records the runbook's DNS
   ownership table names — `app`, `api`, `metrics`, `staging`, and
   `downloads.relayhq.io` — are cross-checked against the capture, and any
   divergence is written down as a blocking finding for 0005 rather than
   silently reconciled.
4. **Page-rule surface** — the active list and the disabled list, both complete.
   Any page rule carrying an SSL action against a hostname in the proxied set is
   called out explicitly as a precedence hazard for 0005.
5. **Entry-point ruleset for `http_config_settings`** — present with its full
   rule list, or proven absent with the 200 from the read proof cited as the
   proof, or inconclusive.
6. **Token capability** — `Config Settings Read` proven or not proven;
   `Config Settings Write` recorded as not demonstrable non-mutatively, with the
   `API Tokens Read` scoping reason stated.
7. **Decision** — exactly one of create-fresh, import-and-preserve, or blocked,
   with the single evidence line that determines it quoted.
8. **Constraints binding seam 0005** — the import target string form
   `zones/<zone_id>/<ruleset_id>` when the decision is import-and-preserve; the
   rule-completeness constraint; the sole-mutating-operation constraint from the
   token decision above; and the freshness contract below.
9. **Caveats** — that the tested token is the value the operator attests is the
   GitHub environment secret, that GitHub environment secrets cannot be read
   back through any API, and that the AWS Secrets Manager copy at
   `relayhq-prod/cloudflare-api-token` was created as a single-space placeholder
   with no recorded synchronization, so this seam makes no claim about it.

Two contracts the document must state as rules, not as prose:

- **Rule-completeness contract (import-and-preserve only).** Terraform manages
  every rule of a ruleset it declares, and a rule omitted from configuration is
  deleted on apply. Section 5's rule list is therefore the authoritative
  transcription source for 0005, and 0005 may not apply until every listed rule
  is present in configuration.
- **Freshness contract.** The baseline is point-in-time. Before 0005's apply,
  `scripts/cf-zone-preflight.sh` is re-run and its projected output diffed
  against section 5 and section 4. Any difference invalidates the decision and
  re-opens this gate.

### `docs/runbooks/cloudflare.md` (edit) — advances CH-004

One cross-reference line pointing to the evidence document, added so the
baseline is reachable from the runbook an operator opens during an incident.
No existing section is rewritten; the remainder of the runbook sweep is CH-007.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Read-only capture script and its offline self-test, committed before any live run | `scripts/cf-zone-preflight.sh`, `scripts/cf-zone-preflight-test.sh` | `shellcheck scripts/cf-zone-preflight.sh scripts/cf-zone-preflight-test.sh && bash scripts/cf-zone-preflight-test.sh && ! grep -nEi -- '(-X *(POST\|PUT\|PATCH\|DELETE)\|--data\|--upload-file\|purge_cache)' scripts/cf-zone-preflight.sh` |
| c2 | Committed decision record, rollback baseline, and runbook cross-reference | `docs/evidence/2026-07-24-rl412-ch004-cf-preflight.md`, `docs/runbooks/cloudflare.md` | `bash scripts/cf-zone-preflight-test.sh && ! grep -qEi '(bearer\|authorization:\|[A-Za-z0-9_-]{40,})' docs/evidence/2026-07-24-rl412-ch004-cf-preflight.md` |

The `c2` pattern threshold is 40 characters because the two identifiers the
runbook publishes are 32 characters long, so a longer opaque run is token-shaped
rather than ID-shaped.

## Production Deploy Safety

No path under `infra/` is touched, so `scripts/affected.mjs:119-136` never
routes this seam into the `deploy-web` or `infra` CI reasons, and merging to
`main` triggers no staging plan or apply. The new `scripts/` files are not named
`deploy-*.sh`, so they are not deploy inputs under
`scripts/affected.mjs:150-165`, and nothing under `docs/**` is matched by the
docs lint reason. No `terraform` command runs in this seam. No Cloudflare object
is created, updated, or deleted, and no SSL mode value is sent to the zone.

Staging discipline, which is part of deploy safety here because of what sits in
the working tree: stage only the four declared paths by explicit path. `git add -A`
and `git add .` are forbidden because the untracked root-level `preflight.sh`
would be staged, and it is not seam-owned. `git add -f` is forbidden because it
would override `.gitignore:7`. `git status --porcelain` is checked before each
commit and `preflight.sh` must still be listed as untracked.

Branch from `origin/main` and target `main`; base PR #455 is merged. Slot `c1`
is local-only until the Tier 3 report gate; nothing is pushed before it.

## Test Plan

The project verification commands in **Verification Policy** are for a Rust
workspace and do not apply to this repo's seam; the smallest loop giving
meaningful confidence here is static analysis plus the offline self-test, since
the live path cannot be exercised in verification without doing the very thing
the gate is about.

Tests to add, with expected outcomes:

- `scripts/cf-zone-preflight-test.sh::present` — entrypoint read returns a
  ruleset and the read proof returns 200; expects `decision`
  `import_and_preserve`, exit `0`, and every fixture rule present in the
  projected `entrypoint.rules`.
- `::absent` — read proof returns 200 and entrypoint returns 404; expects
  `decision` `create_fresh` and exit `0`.
- `::inconclusive` — read proof fails and entrypoint returns 404; expects
  `decision` `blocked`, a `BLOCKED` final line, and exit `3`. This is the case
  that must not silently become `create_fresh`.
- `::page_rules_both_statuses` — fixtures differ between `status=active` and
  `status=disabled`; expects both lists populated independently.
- `::usage` — no token on stdin; expects the usage block and exit `2`.
- `::redaction` — a fixture DNS `content` value and a fixture token string;
  expects neither to appear anywhere in stdout.

Verification to run:

- `shellcheck scripts/cf-zone-preflight.sh scripts/cf-zone-preflight-test.sh` —
  shellcheck is available locally and CI runs none, so this is the only lint the
  script will ever get.
- `bash scripts/cf-zone-preflight-test.sh`.
- The method allow-list grep and the `-q`-is-first grep over
  `scripts/cf-zone-preflight.sh`.
- The evidence-document redaction grep from slot `c2`.
- `git status --porcelain` before each commit, asserting the untracked root
  `preflight.sh` is still untracked and unmodified.
- `seams matter --check` on this plan.

Slow-path verification is not recommended and no equivalent exists here. The
one execution that would exercise the real path is the operator's live run,
which is the seam's product and is gated by the Tier 3 human approval, not by
verification.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A `~/.curlrc` on the operator's machine injects a method, body, or redirect into a "read-only" call | A mutating request reaches the prod zone; scope calls this outage-level | Agent must check instructions | Addressed — `-q` first on every invocation, method allow-list grep, offline self-test |
| A bare 404 from the phase entrypoint is recorded as absence when it was an authorization failure | 0005 chooses create-fresh against a zone that already holds an entry-point ruleset for that phase, clobbering it | Agent must confirm with user | Addressed — absence requires a 200 from an independent zone-ruleset read; otherwise `blocked` |
| A single unfiltered `pagerules` read returns only one status | The rollback baseline is silently partial and a page rule with an SSL action overrides 0005's rule, now or on re-enable | Agent may decide | Addressed — two explicit reads, both recorded, SSL-action rules flagged |
| An import-and-preserve transcription misses a rule | Terraform deletes the omitted rule on 0005's apply | Agent must confirm with user | Addressed — full rule list captured with position, rule-completeness contract written into the evidence document |
| `git add -A` or `git add .` stages the untracked root `preflight.sh` | Scope excess on a file the scope explicitly excludes from seam ownership | Agent may decide | Addressed — explicit-path staging, `git add -f` forbidden, porcelain check before each commit |
| The token value, its `id`, or an origin address reaches a commit | Credential or origin exposure that persists in git history | Agent must check instructions | Addressed — projection-by-construction, no file writes by the script, redaction grep gate |
| `Config Settings Write` cannot be proven without mutating | 0005's apply fails at the ruleset write | Agent must confirm with user | Open question — recorded as unprovable, converted into 0005's sole-mutating-operation constraint; token re-scope is an out-of-band operator action |
| The tested token differs from the GitHub environment secret the deploy workflow actually uses | The capability record describes a credential that never applies anything | Agent must ask user what to do | Deferred to CH-007 — GitHub environment secrets cannot be read back through any API, so the operator's attestation and the placeholder-origin caveat are recorded instead |
| The baseline goes stale between this seam and 0005's apply | 0005 preserves rules that no longer exist or clobbers rules added since capture | Agent may decide | Addressed — freshness contract requires a re-run and diff immediately before 0005's apply |
| The proxied-record set diverges from the runbook's DNS ownership table | 0005's hostname-scoped expression targets the wrong set | Agent must confirm with user | Addressed — cross-check is a required evidence section and divergence is a blocking finding |

## Dependencies

- Seam `0003` committed.
- Tier 3 human plan approval recorded; it is also the authorization for the live
  run against the prod zone.
- An operator holding the `PROD_CLOUDFLARE_API_TOKEN` value out of band, since
  GitHub environment secrets cannot be read back through any API.
- `shellcheck`, `jq`, and `curl` available locally, which the environment
  confirms.
