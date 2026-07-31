---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "CH-004 preflight decision gate: zone inventory, ruleset decision, token capability test"
tier: 3
tier_rationale: "Tier 3 per Locked Decision 7's RL-412 default and the secrets-domain routing floor on prod-cloudflare-token-secret-handling: a prod credential is exercised against the live zone with read-only discipline enforced by procedure only, and the output binds Tier 3 seam 0005."
commit_slots: 1
checklist_ids: ["CH-004"]
branch: "seam/rl-412-0004-ch-004-preflight-gate"
pr_strategy: "independent seam PRs to main"
seam_pr_shape: independent_pr
merge_strategy: "Independent to main — branch from origin/main, PR targets main (base PR #455 merged)"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "Plans the read-only preflight that Locked Decision 5 requires before any strict-mode mechanics are chosen: it pins the inventory procedure, the token capability test, the redaction rules, and the pre-authorized decision branches so OQ-1's answer cannot force a re-plan."
summary: "Capture the relayhq.io proxied-record, SSL-mode, ruleset, and page-rule baseline; lock create-fresh vs import-and-preserve on that evidence; prove or disprove the prod token's Config Settings Write grant — all without a single mutating call."
key_points:
  - "Every zone interaction is a GET; the only token test is the token's own verify/policy self-read, with a pinned non-API fallback — the terraform-plan and probe-PUT options are rejected in Design Decisions."
  - "Both OQ-1 outcomes are pre-authorized: rulesets-list-before-entrypoint ordering disambiguates the API's 404, and each branch locks a named decision for seam 0005."
  - "The deliverable is one CI-inert doc under docs/runbooks/; redaction rules and secret-handling contracts are pinned before capture."
depends_on: ["0003"]
expected_files: ["docs/runbooks/rl-412-ch-004-preflight-decision-gate.md"]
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

Front matter above is the skim index. Sections below are the full reviewable
body.

## Human Summary

Before we can safely turn on strict origin encryption for the relay
production domain, we need a snapshot of what is already configured on that
domain and proof that our automation credential can actually make the later
change. This seam takes that snapshot — which addresses are proxied, what
encryption mode is set today, what rules and legacy page rules already exist —
using only read operations, then records a binding decision: whether the
later change builds a fresh rule container or must import and preserve an
existing one. It also tests, without changing anything, whether the
production credential holds the permission the later change needs. Nothing
about the live service changes; the output is a single durable document.

**Tier 3 detail**: the risky act is exercising the production Cloudflare API
token against the live `relayhq.io` zone, with read-only discipline enforced
only by the written procedure. The one Proposed Code Changes entry carrying
it is `docs/runbooks/rl-412-ch-004-preflight-decision-gate.md` (the whole
file: procedure, evidence, decision record). Blast radius: the repo diff is
one document; live traffic to the zone is GET-only; no stored data, DNS
record, ruleset, page rule, or SSL setting changes. All Terraform, all zone
mutations, and the strict-mode rule itself are out of scope (seam 0005).

## Discovery Summary

- The page-rules list (`GET /zones/{zone_id}/pagerules`) defaults its
  `status` filter to a single value, so one unfiltered read silently omits
  either `active` or `disabled` rules; page rules take precedence over
  configuration rules and legacy page rules can carry an SSL action, so a
  missed rule could override seam 0005's configuration rule.
- The phase entrypoint read
  (`GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint`) returns 404
  both for a missing entrypoint ruleset and for some authorization failures,
  so a bare 404 cannot answer OQ-1.
- `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups`
  are tagged `API Tokens Read`, a user-scoped permission a zone-scoped token
  does not carry — the token under test may be unable to read its own
  policies.
- GitHub environment secrets cannot be read back through any API; the only
  retrievable copy of the token is the AWS Secrets Manager entry
  `relayhq-prod/cloudflare-api-token`, which was created with a single-space
  placeholder and has no recorded synchronization since.
- `scripts/affected.mjs:119-136` routes any changed file under `infra/` into
  the `deploy-web` reason, which on merge to `main` triggers the staging
  plan + apply; `scripts/affected.mjs:150-165` matches nothing under
  `docs/**`, so a doc-only diff triggers no CI reason at all.
- `curl` reads `~/.curlrc` unless `-q` is the first option, and a curlrc can
  inject URLs, methods, and request bodies — a mutation vector in a
  nominally read-only procedure.
- An untracked root `preflight.sh` (CH-002 leftover, explicitly not
  seam-owned) would be staged by `git add -A` or `git add .`.
- `aws sts get-caller-identity` on this checkout already returns the prod
  account admin (`arn:aws:iam::731408225964:user/admin`), so the Secrets
  Manager read needs no additional access.

## Seam Boundary

- **Smallest slice now**: one commit adding
  `docs/runbooks/rl-412-ch-004-preflight-decision-gate.md`, containing the
  read-only inventory procedure, the token capability test, the redacted
  evidence, the rollback baseline, and the decision record. Live
  interaction is limited to GET/list calls against zone
  `8b31c6f0d9a24e7f5c08b2ad61e97f43` and the token self-verify chain.
- **Checklist coverage**: CH-004, partial — the decision-gate half only.
- **Explicit non-scope**: the configuration rule Terraform, its tfvars gate,
  and its prod apply (seam 0005); any `terraform apply` or Locked Decision 6
  digest-bound procedure; importing the existing entry-point ruleset into
  Terraform state; any zone-wide SSL change (permanently forbidden by Locked
  Decision 5); `downloads.relayhq.io` strict-validity; CH-005/CH-006 and the
  full CH-007 sweep; touching, staging, or deleting the untracked
  `preflight.sh`; rotating, re-scoping, or creating any Cloudflare token.
- **Why this is not smaller**: the inventory and the token test share one
  credential-handling session and the decision record is meaningless without
  both; splitting them would either commit a decision without its deciding
  evidence or duplicate the prod-secret handling across two seams.

## Tier Rationale and Gates

- **Tier evidence**: final tier is 3, overriding the scope's provisional 2.
  Three facts compound: (1) `prod-cloudflare-token-secret-handling` is a
  secrets-domain flag, so Tier 3 routing floors apply regardless of the
  declared tier; (2) Locked Decision 7 defaults RL-412 to Tier 3 and the
  Tier 2 argument — "verifiably changes no live behavior" — holds for the
  diff but not for the execution, whose read-only discipline is enforced by
  procedure, not tooling, against a zone where an accidental mutation is
  outage-level; (3) the decision record binds the mechanics of Tier 3 seam
  0005, so a human must stand behind it.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before any prod API call is made; report-reviewer approval plus a
  `/discuss` human report approval before the commit. The human report
  approval is what "completes" the decision gate in Locked Decision 5's
  sense — the create-vs-import decision and the token verdict are not
  locked until that record exists.
- **Risk alignment**: every matrix row below is either a mutation-prevention
  contract or a decision-correctness contract; none arises from bundling
  independent concerns, so no split is indicated.

## Design Decisions

### D1: Token write-permission test — policy self-read chain, not terraform plan, not a probe write

- **Options considered**:
  (a) `GET /user/tokens/verify` then `GET /user/tokens/{token_id}` with the
  token itself, mapping policy permission-group ids via
  `GET /user/tokens/permission_groups`;
  (b) `terraform plan` with the full prod variable set;
  (c) a deliberately invalid `PUT` to the phase entrypoint, reading 403 as
  "lacks" and 400 as "holds".
- **Approach chosen**: (a), with a pinned non-API fallback (D2) for the
  expected case where it cannot resolve.
- **Rationale**: (b) is not a faithful test — `terraform plan` exercises
  provider reads, so it can succeed while `Config Settings Write` is absent,
  and it produces a plan file that Locked Decision 6 classifies as a
  sensitive artifact that must not be committed or pasted; it loses on both
  faithfulness and secret handling. (c) is forbidden by the boundary ("no
  create, update, or delete against the zone"), depends on an
  authorization-vs-validation ordering the Context Pack does not establish,
  and an accidentally valid body would mutate the single entry-point
  ruleset — the exact outage-level clobber this seam exists to prevent.
  (a) is the only path that is definitively non-mutating and, when it
  resolves, definitively answers the question: the token's `policies`
  either include the `Config Settings Write` permission group scoped to
  zone `relayhq.io` or they do not.

### D2: Fallback when the token cannot self-read its policies — operator dashboard transcription, fail closed

- **Options considered**: (a) treat proven `Config Settings Read` (via the
  rulesets list succeeding) as sufficient and let seam 0005 discover write
  capability at apply time; (b) operator reads the token's policy in the
  Cloudflare dashboard and transcribes it into the evidence; (c) leave the
  verdict open and close the gate anyway.
- **Approach chosen**: (b), and if the operator cannot perform it the gate
  stays open — outcome `WRITE-UNPROVEN`, seam 0005 blocked.
- **Rationale**: the Context Pack states a token holding Read does not
  necessarily hold Write, so (a) converts this seam's core question into a
  seam-0005 apply-time failure, defeating the decision gate. (c)
  contradicts the scope's `accomplishes` ("confirmed by test to carry or to
  lack"). Dashboard inspection is non-mutating, uses no zone API call, and
  produces checkable evidence; the scope only forbids rotating, re-scoping,
  or creating tokens, not reading their configuration.

### D3: Token value source — the AWS Secrets Manager copy, with staleness handled by decision rule

- **Options considered**: (a) `aws secretsmanager get-secret-value` on
  `relayhq-prod/cloudflare-api-token`; (b) a temporary GitHub Actions
  workflow that runs the test inside the environment holding
  `PROD_CLOUDFLARE_API_TOKEN`; (c) operator pastes the token from records.
- **Approach chosen**: (a). The evidence must record the tested token's `id`
  from `GET /user/tokens/verify` and an explicit residual-risk line: the
  GitHub environment secret cannot be read back through any API, so
  AWS-copy ↔ GitHub-secret equivalence is unproven; the runbook's rotation
  procedure updates both together, which is supporting but not conclusive.
  Decision rule for staleness: if `verify` fails, or the retrieved value is
  the documented single-space placeholder (detected before any API call by a
  whitespace-only check), the outcome is `TOKEN-COPY-STALE`, the gate stays
  open, and out-of-band operator synchronization is required — not
  performed by this seam.
- **Rationale**: (b) adds a workflow file to a seam whose reviewable promise
  is a docs-only diff, and runs adjacent to the deploy workflow that
  performs plan + apply — an unacceptable surface for a read-only gate. (c)
  is unverifiable provenance. (a) is a read of an existing secret by an
  identity already confirmed as prod admin, and its one failure mode is
  itself a finding the gate must surface.

### D4: OQ-1 disambiguation — rulesets list before entrypoint read

- **Options considered**: (a) entrypoint GET alone; (b)
  `GET /zones/{zone_id}/rulesets` (the read counterpart of the
  pack-documented `POST /zones/{zone_id}/rulesets` collection path) first,
  entrypoint GET second.
- **Approach chosen**: (b), ordered.
- **Rationale**: the entrypoint read's 404 is ambiguous between "no
  entrypoint ruleset" and "not authorized". The rulesets list succeeding
  proves `Config Settings Read` is effective on the zone; only then does a
  subsequent entrypoint 404 mean the ruleset genuinely does not exist. If
  the list itself fails, the outcome is `READ-UNPROVEN`: no OQ-1 answer, no
  branch locked, gate stays open. (a) admits a silent
  authorization-failure-read-as-absence, which would lock create-fresh and
  set seam 0005 up to clobber an existing entry-point ruleset.

### D5: Decision branches pre-authorized

Both OQ-1 outcomes are authorized by this plan, so neither forces a re-plan:

- **Branch A — entrypoint ruleset exists** (rulesets list shows a
  `http_config_settings`-phase ruleset, or the entrypoint GET returns 200):
  decision locked is **import-and-preserve**. Evidence must capture the
  ruleset `id` and its complete `rules` array verbatim, because Terraform
  manages every rule of a ruleset it declares and deletes any rule omitted
  from configuration — seam 0005 must declare every captured rule. The
  import itself (state mutation) stays in seam 0005 per the non-scope.
- **Branch B — no entrypoint ruleset** (list succeeds with no
  `http_config_settings`-phase entry, and the entrypoint GET returns 404
  after D4's read-authorization proof): decision locked is
  **create-fresh** — a zone holds at most one entry-point ruleset per
  phase, and none exists to preserve.
- **Branch C — evidence insufficient** (`READ-UNPROVEN`, `TOKEN-COPY-STALE`,
  or contradictory results): no decision is locked; the gate stays open with
  the captured partial evidence and the blocking condition named.

### D6: Procedure location — inline commands in a new runbook doc, no helper script

- **Options considered**: (a) a helper script under `scripts/`; (b)
  numbered inline commands in
  `docs/runbooks/rl-412-ch-004-preflight-decision-gate.md`.
- **Approach chosen**: (b).
- **Rationale**: CI runs no shellcheck and `affected.mjs` matches `scripts/`
  only as `scripts/deploy-*.sh`, so a script would ship ungoverned by any
  check while inviting reuse against other zones or tokens; the untracked
  `preflight.sh` leftover is existing evidence that one-shot operator
  scripts drift out of governance. Inline commands keep every byte of the
  procedure inside the reviewed PR diff, which is the only enforcement
  surface a by-procedure read-only discipline has. `docs/**` matches no
  `affected.mjs` reason, so the deliverable is CI-inert by construction.

### D7: Redaction rules, pinned before capture

- **Committable**: zone id, account id, DNS record ids, record names, and
  proxied flags (all already published in `docs/runbooks/cloudflare.md`);
  the ruleset id and its full rules JSON (required verbatim for Branch A);
  page-rule ids, targets, statuses, and actions; the zone's current SSL
  mode value; the tested token's `id` and `status` (metadata, not a
  credential); the AWS secret name (already in the runbook).
- **Redacted in committed evidence**: DNS record *content* — origin IPs and
  ALB hostnames — replaced with `REDACTED-ORIGIN`; any token value; any
  `Authorization` header material.
- **Ephemeral only**: raw unredacted API responses live in a `mktemp -d`
  working directory outside the repo and are deleted when transcription is
  done; the record ids in the committed evidence allow any future read-only
  re-query, so durability is not lost.
- **Rationale**: everything committable is either already public in the repo
  or required verbatim for the rollback baseline and the Branch A contract;
  origin addresses behind proxied records are the one inventory datum whose
  publication would newly weaken the origin, and the token value is the one
  absolute secret.

## Proposed Code Changes

One file, one domain (docs/evidence). Advances CH-004 (decision-gate half).

**`docs/runbooks/rl-412-ch-004-preflight-decision-gate.md`** (new) — required
sections, in order:

1. **Preconditions**: operator-run, never CI; verify
   `aws sts get-caller-identity` returns
   `arn:aws:iam::731408225964:user/admin`; create the `mktemp -d` working
   directory; confirm this plan's human approval is recorded before any API
   call.
2. **Secret-handling contract** (binding on every command): the token is
   read from `relayhq-prod/cloudflare-api-token` into the environment via
   command substitution; the token never appears in argv — the repo's own
   `scripts/prod-db-dump.sh` pins the precedent, "argv is world-readable via
   ps" — so the `Authorization` header is passed to curl via file or stdin,
   never as a literal `-H` argument; any file carrying the header lives in
   the mktemp dir with mode 0600 and is removed by a `trap` on exit; the
   whitespace-only placeholder check (D3) runs before any network call.
3. **Read-only contract** (binding on every command): every curl invocation
   begins with `-q` as the first option (the `~/.curlrc` injection vector
   can otherwise rewrite methods and bodies), followed by
   `-sS --fail-with-body`, with `jq -e` assertions and an explicit
   `PASS`/`FAIL` line per step — the fail-closed pattern CH-002's DNS-token
   preflight established; only GET verbs are permitted; for the two reads
   whose exact paths the implementer takes from Cloudflare's API reference
   (DNS records list, zone SSL setting), the implementer confirms the
   documented verb is GET before running; any `FAIL` stops the procedure
   with the gate open.
4. **Inventory steps** (each with expected result and captured artifact):
   - I1 — DNS records list (GET): capture all records; assert the proxied
     set matches the runbook table (`app`, `api`, `metrics`, `staging`,
     `downloads`); a mismatch is recorded as a finding, not a gate-blocker.
   - I2 — zone SSL setting (GET): capture the current zone-wide SSL mode as
     the rollback baseline value; this seam never writes it and seam 0005
     never may (Locked Decision 5).
   - I3 — `GET /zones/{zone_id}/rulesets`: capture the full list; establishes
     read authorization per D4.
   - I4 — `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint`:
     interpreted only after I3 succeeds; 200 ⇒ capture full ruleset JSON;
     404 ⇒ Branch B evidence.
   - I5/I6 — `GET /zones/{zone_id}/pagerules?status=active` and
     `?status=disabled`: both queries are mandatory because the endpoint's
     `status` filter defaults to a single value; any page rule carrying an
     SSL action that matches a proxied hostname must be flagged in the
     decision record as a seam 0005 consideration, because page rules take
     precedence over configuration rules.
5. **Token capability test**: T1 — `GET /user/tokens/verify` with the token
   under test (returns `id`, `status`); T2 — `GET /user/tokens/{token_id}`
   with the same token; T3 — on T2 success, map policy permission-group ids
   via `GET /user/tokens/permission_groups` and record whether
   `Config Settings Write` is granted on zone `relayhq.io`; on T2
   authorization failure, execute D2's dashboard fallback.
6. **Outcome table**: the exhaustive verdicts — `WRITE-PROVEN`,
   `WRITE-LACKING` (gate closes; seam 0005 blocked on out-of-band operator
   re-scope), `WRITE-UNPROVEN` (gate open), `TOKEN-COPY-STALE` (gate open),
   `READ-UNPROVEN` (gate open) — each with the evidence line that selects
   it.
7. **Redacted evidence**: transcribed per D7.
8. **Rollback baseline**: proxied-record inventory (redacted), current SSL
   mode, complete ruleset surface, complete page-rule surface.
9. **Decision record**: the locked branch (A or B) with its selecting
   evidence, the token verdict, the D3 residual risk, and the explicit list
   of what seam 0005 inherits (Branch A: the ruleset id and the
   must-declare-every-rule obligation; Branch B: create-fresh with no
   import).

Git hygiene contract for the commit: stage with
`git add docs/runbooks/rl-412-ch-004-preflight-decision-gate.md` only —
never `git add -A` or `git add .`, which would stage the untracked,
non-seam-owned `preflight.sh`.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Add CH-004 preflight decision-gate runbook: procedure, redacted evidence, rollback baseline, decision record | `docs/runbooks/rl-412-ch-004-preflight-decision-gate.md` | `test "$(git diff --name-only origin/main...HEAD)" = "docs/runbooks/rl-412-ch-004-preflight-decision-gate.md"` |

## Production Deploy Safety

The diff touches only `docs/runbooks/`, which matches no reason in
`scripts/affected.mjs` — no CI workflow runs on this PR. Nothing under
`infra/` may change: `scripts/affected.mjs:119-136` routes any `infra/` file
into `deploy-web`, which on merge to `main` triggers the staging plan +
apply. The c1 verification command proves the single-file diff, which
encloses both guarantees. No terraform command is run by this seam; the live
zone receives GET traffic only.

## Test Plan

No application tests exist to write — the deliverable is evidence, so
verification is diff discipline and leak checking:

- `test "$(git diff --name-only origin/main...HEAD)" = "docs/runbooks/rl-412-ch-004-preflight-decision-gate.md"`
  — expected: exit 0; proves the docs-only, infra-untouched, single-file
  promise in one assertion.
- `git status --porcelain | grep -x '?? preflight.sh'` — expected: exit 0;
  proves the CH-002 leftover remains untracked and unstaged.
- `grep -Ec '[A-Za-z0-9_-]{40}' docs/runbooks/rl-412-ch-004-preflight-decision-gate.md`
  — expected: 0; screens the committed evidence for token-length strings
  (the reviewer adjudicates any hit against D7's committable list).
- Report reviewer confirms every command block in the committed doc starts
  curl with `-q` and contains no verb other than GET, and that the decision
  record cites the specific evidence line selecting its branch.
- Slow-path verification: not recommended — there is no build, test suite,
  or deploy surface for a docs-only diff; the meaningful verification is
  the human report gate over the evidence itself.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| `~/.curlrc` rewrites a GET into a mutating request | Outage-level mutation of the prod zone | Agent may decide | Addressed — `-q` first on every curl (Proposed Code Changes §3) |
| Single-status page-rule read hides an SSL-action rule | Seam 0005's configuration rule silently overridden in prod | Agent may decide | Addressed — mandatory dual-status queries I5/I6 |
| Entrypoint 404 read as absence when it was an auth failure | Create-fresh locked wrongly; 0005 clobbers the existing entry-point ruleset | Agent may decide | Addressed — D4 ordering; `READ-UNPROVEN` keeps the gate open |
| AWS token copy is not the GitHub environment secret | Capability verdict describes the wrong credential | Agent must confirm with user | Addressed — D3 residual-risk line is mandatory in the decision record; human report gate sees it |
| Retrieved secret is the single-space placeholder | Verify fails and could be misread as token-lacking | Agent may decide | Addressed — pre-network whitespace check maps to `TOKEN-COPY-STALE`, not `WRITE-LACKING` |
| Token value leaks via argv, disk, or committed evidence | Prod credential exposure | Agent may decide | Addressed — secret-handling contract §2 plus the grep leak screen |
| Write permission unprovable by any API path | Gate cannot close on API evidence alone | Agent must confirm with user | Addressed — D2 dashboard fallback; otherwise gate stays open, 0005 blocked |
| Branch A evidence captures an incomplete rules array | Terraform deletes omitted rules on 0005's apply | Agent must confirm with user | Addressed — verbatim full-JSON capture required; human report gate approves the baseline |
| `git add -A` stages the untracked `preflight.sh` | Non-seam-owned file enters the seam commit | Agent may decide | Addressed — explicit-path staging contract plus c1 verification |

## Dependencies

- Seam 0003 committed (front-matter `depends_on`).
- This plan's `/discuss` human approval recorded before any prod API call is
  made — the procedure's Preconditions section enforces the check.
- Operator AWS access to the prod account (already evidenced:
  `aws sts get-caller-identity` returns the prod admin identity).
- For D2's fallback only: an operator with Cloudflare dashboard access to
  the token's policy view.
