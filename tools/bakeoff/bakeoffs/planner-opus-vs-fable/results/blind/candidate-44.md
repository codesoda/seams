---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "Cloudflare preflight decision gate for CH-004"
tier: 3
tier_rationale: "Tier 3 per Locked Decision 7's RL-412 default and the secrets-domain routing floor attached to prod-cloudflare-token-secret-handling: the procedure exercises a prod credential against the live zone and its output binds Tier 3 seam 0005."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "rl-412/0004-ch-004-preflight-gate"
pr_strategy: "independent seam PRs to main"
seam_pr_shape: independent_pr
merge_strategy: "Independent to main — branch from origin/main, PR targets main (base PR #455 merged)"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "CH-004's strict-mode mechanics cannot be chosen until OQ-1 is answered and the token's write capability is proven or disproven; this seam exists to produce that deciding evidence as a committed, reviewable artifact so seam 0005 plans from facts instead of guesses."
summary: "Read-only inventory of zone relayhq.io plus a non-mutating prod-token capability test, ending in a committed decision record that locks create-fresh vs import-and-preserve for the http_config_settings entry-point ruleset."
key_points:
  - "A GET-only inventory script with an offline self-test is committed and reviewed before it ever touches the prod zone."
  - "Both OQ-1 outcomes are pre-authorized with fixed decision rules, so neither result forces a re-plan."
  - "Token gate is fail-closed: any indeterminate permission result records as FAIL and blocks seam 0005 until out-of-band rotation."
depends_on: ["0003"]
expected_files:
  - scripts/cf-preflight-ch004.sh
  - scripts/cf-preflight-ch004-test.sh
  - docs/evidence/rl-412-ch004/DECISION.md
  - docs/evidence/rl-412-ch004/token-verify.json
  - docs/evidence/rl-412-ch004/token-policies.json
  - docs/evidence/rl-412-ch004/dns-records.json
  - docs/evidence/rl-412-ch004/ssl-setting.json
  - docs/evidence/rl-412-ch004/pagerules-active.json
  - docs/evidence/rl-412-ch004/pagerules-disabled.json
  - docs/evidence/rl-412-ch004/rulesets-list.json
  - docs/evidence/rl-412-ch004/entrypoint-http-config-settings.json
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

# Seam Plan: 0004 - Cloudflare preflight decision gate for CH-004

Front matter above is the skim index. Sections below are the full reviewable
body.

## Human Summary

Before we can safely turn on strict origin encryption for our web addresses,
we need to know exactly what the live Cloudflare configuration looks like
today and whether our deployment credential is even allowed to make that
change. This seam takes a careful read-only snapshot of the production zone,
tests the credential without changing anything, and writes both down as a
permanent record. That record answers the open question blocking CH-004 —
does a configuration ruleset already exist — and locks the decision of
whether the next seam creates one fresh or imports and preserves the
existing one. Nothing user-visible changes; the zone is only read.

Tier 3 specifics: the risky act is running a production Cloudflare
credential against the live `relayhq.io` zone, carried by
`scripts/cf-preflight-ch004.sh` in Proposed Code Changes. Intended blast
radius is zero zone changes; the hazard is a scripting mistake issuing a
mutating call, contained by a GET-only script contract and an offline
self-test that runs before any prod contact. All Terraform, all zone
mutation, and all seam 0005 mechanics are out of scope.

## Discovery Summary

- `scripts/affected.mjs:119-136` routes any `infra/` change into
  `deploy-web` + `infra` reasons, and `deploy-web` on merge to `main`
  triggers the staging deploy workflow. This seam therefore must not touch
  `infra/` at all.
- `scripts/affected.mjs:150-165` matches nothing under `docs/**` and only
  `scripts/deploy-*.sh` under `scripts/`. New files at
  `docs/evidence/rl-412-ch004/` and `scripts/cf-preflight-ch004*.sh` fire
  no CI reason.
- `docs/runbooks/cloudflare.md` already publishes the zone ID
  `8b31c6f0d9a24e7f5c08b2ad61e97f43`, the account ID, and all five DNS
  record IDs. Those identifiers are already in-repo and need no redaction.
- The AWS Secrets Manager copy at `relayhq-prod/cloudflare-api-token` was
  created with a single-space placeholder and populated out of band, with
  no recorded sync since. Any token test must gate on the placeholder and
  must state which token instance it actually tested.
- GitHub environment secrets cannot be read back through any API, so
  `PROD_CLOUDFLARE_API_TOKEN` as CI sees it is untestable outside CI; the
  AWS copy is the only operator-reachable instance.
- `GET /zones/{zone_id}/pagerules` defaults to a single status value, so
  one unfiltered read silently drops rules of the other status.
- The phase entry-point read returns 404 both for a missing entrypoint
  ruleset and for some authorization failures, so a 404 alone can never
  answer OQ-1.
- `curl` reads `~/.curlrc` unless `-q` is the first option, and a curlrc
  can inject methods and bodies — a nominal GET could mutate.
- An untracked root-level `preflight.sh` from CH-002 exists and is not
  ignored; `git add -A` or `git add .` would stage it.
- `scripts/prod-db-dump.sh` (secret via stdin, "argv is world-readable via
  ps") and `scripts/kill-ports-test.sh` (offline `fake_bin` PATH-shim
  self-test) are the in-repo patterns this seam's script and test follow.
- `aws sts get-caller-identity` returns the prod account admin on this
  checkout, so the Secrets Manager read is feasible from the operator seat.

## Seam Boundary

- **Smallest slice now**: two commits. c1 adds the GET-only inventory
  script and its offline self-test. c2, after the operator run, adds the
  redacted evidence captures and `DECISION.md` recording the rollback
  baseline, the OQ-1 answer, the locked create-vs-import decision, and the
  token-gate outcome.
- **Checklist coverage**: CH-004, partial — the decision-gate half only.
- **Explicit non-scope**: everything the scope artifact lists — the
  configuration rule Terraform and its prod apply (seam 0005), any
  `terraform apply` or plan-file gate, importing the existing ruleset into
  state, any zone-wide SSL change (Locked Decision 5), any strict mode
  reaching the zone, `downloads.relayhq.io` strict-validity, CH-005/006/007
  work, token rotation or creation, and the untracked root `preflight.sh`.
- **Why this is not smaller**: the decision cannot lock without the full
  inventory, and the token gate is meaningless without knowing which
  branch's permission it must prove; splitting inventory from decision
  would put the deciding evidence and the decision record in different
  review units and re-create the re-plan hazard OQ-1 warns about.

## Tier Rationale and Gates

- **Tier evidence**: Locked Decision 7 defaults RL-412 to Tier 3. The
  Tier 2 escape ("verifiably changes no live behavior") fails here: the
  read-only guarantee is procedural, not structural, execution uses a prod
  credential against the live zone, and the scope states the secrets-domain
  flag imposes a Tier 3 routing floor regardless of the declared tier.
  The scope's provisional Tier 2 is therefore overridden to Tier 3.
- **Gate impact**: plan-reviewer approval plus a `/discuss` human plan
  approval before implementation, covering both declared slots; the human
  approval of this plan is the explicit authorization to run the script
  against the prod zone between c1 and c2. Report-reviewer approval plus a
  `/discuss` human approval before the final c2 commit.
- **Risk alignment**: every matrix row below is a prod-credential or
  prod-zone hazard of one coherent activity; nothing is bundled, so no
  split lowers the tier.

## Design Decisions

### D1. Script with offline self-test, not inline runbook commands

- **Options**: (a) commands inline in the decision record for the operator
  to paste; (b) a committed script `scripts/cf-preflight-ch004.sh` plus an
  offline self-test.
- **Chosen**: (b).
- **Rationale**: the scope flags read-only discipline as
  procedure-enforced; a script whose entire body contains only GET calls,
  verified by a self-test before any prod contact, converts that procedure
  into tooling. Pasted commands re-expose every curlrc, argv, and typo
  hazard per invocation. The repo already holds both patterns:
  `prod-db-dump.sh` for secret-handling shape and `kill-ports-test.sh` for
  a no-live-dependency self-test, and `affected.mjs` proves neither file
  can trigger CI.

### D2. Two commit slots: script lands before prod contact

- **Options**: one commit carrying script and evidence together; two slots
  with the script committed first.
- **Chosen**: two slots.
- **Rationale**: with one commit, the exact bytes that ran against prod are
  unreviewable until after they ran. With c1 recorded first, the reviewed
  and human-approved script exists at a known SHA before the zone is
  touched, and `DECISION.md` can cite that SHA as capture provenance.

### D3. Evidence lives committed under `docs/evidence/`, not `.seams/`

- **Options**: `.seams/RL-412/` working files; committed
  `docs/evidence/rl-412-ch004/`.
- **Chosen**: `docs/evidence/rl-412-ch004/`.
- **Rationale**: `.gitignore:7` ignores `.seams/`, so evidence there is
  not durable and forcing it in would need `git add -f`. The scope demands
  a durable rollback baseline that a later seam and its reviewers can
  read; `docs/**` is committed, matches no `affected.mjs` reason, and has
  no lint config applied.

### D4. OQ-1 is answered by the rulesets collection read, never by the entrypoint 404

- **Options**: (a) treat entrypoint-read 404 as "no ruleset"; (b) treat
  the zone rulesets collection read as authoritative and the entrypoint
  read as corroboration only.
- **Chosen**: (b).
- **Rationale**: the pack states the live API returns 404 both for a
  missing entrypoint and for some authorization failures, so (a) can
  convert a permission problem into a false "create-fresh" decision, which
  downstream means clobbering or colliding with a real ruleset — the exact
  `single-entry-point-ruleset-clobber-risk-downstream` flag. The zone
  rulesets collection read is one of the zone-ruleset read operations the
  pack tags `Config Settings Read`; the pack documents its collection path
  via `POST /zones/{zone_id}/rulesets`, and the GET on that path is the
  list read. Decision rules are pinned in Proposed Code Changes.

### D5. Token capability test: fail-closed ladder; terraform plan and write-probe rejected

- **Options**: (a) `GET /user/tokens/verify` plus token policy read;
  (b) `terraform plan` with the full prod variable set; (c) a
  deliberately-malformed call to a write endpoint to discriminate 403 from
  400.
- **Chosen**: (a) as a ladder, with an explicit INDETERMINATE→FAIL rule.
- **Rationale**: (b) is rejected because a plan performs only reads, so it
  cannot prove `Config Settings Write` — the permission seam 0005 needs on
  either branch — while creating a sensitive plan file that Locked
  Decision 6 forbids committing or pasting. (c) is rejected because the
  boundary requires a non-mutating capability check with no create, update,
  or delete against the zone, this API's error semantics are demonstrably
  unreliable on this very surface (the 404 ambiguity), and a bug in the
  "malformed" body is an outage-level mutation. (a) is genuinely
  non-mutating; its known weakness — `GET /user/tokens/{token_id}` is
  tagged `API Tokens Read`, a user-scoped permission a zone-scoped token
  does not carry — is handled by pinning the denial outcome: policy read
  denied means the gate records FAIL, not PASS, and names the out-of-band
  remedy. A gate that can honestly answer "lacks / cannot prove" satisfies
  the scope's "carry (or to lack)" contract without ever risking the zone.

### D6. The tested instance is the AWS Secrets Manager copy, with the identity caveat recorded

- **Options**: test the GitHub environment secret; test the AWS copy.
- **Chosen**: the AWS copy, `relayhq-prod/cloudflare-api-token`.
- **Rationale**: GitHub environment secrets cannot be read back through
  any API, so the CI-visible instance is unreachable from the operator
  seat, and adding a CI workflow to test it is a larger change than this
  evidence seam warrants. The runbook's Token rotation section updates
  both copies together, which is the only procedure binding their
  identity. `DECISION.md` must therefore state that the tested token is
  the AWS copy, that identity with the GitHub secret rests on the rotation
  procedure, and that any FAIL remediation is a rotation that rewrites
  both copies — after which the caveat closes itself. The script gates
  hard on the placeholder: a value that is empty or the single-space
  placeholder is an immediate fail-closed exit before any Cloudflare call.

### D7. Redaction rules

- **Options**: commit raw captures; redact everything; targeted redaction.
- **Chosen**: targeted redaction, pinned as follows.
- **Rationale and rules**: zone ID, account ID, and DNS record IDs are
  already published in `docs/runbooks/cloudflare.md`, so they commit
  as-is. The token value never appears in any file, any process argv, or
  any echoed output; token `id` and `status` from `/user/tokens/verify`
  commit as-is because they cannot authenticate. DNS record `content`
  values are the one novel disclosure — proxied records exist to hide
  origin addresses — so each `content` field in `dns-records.json` is
  replaced with `redacted:sha256:<first-8-hex>` before write, keeping
  drift detectable without disclosure. Page rule bodies and ruleset bodies
  commit in full; they are configuration, not secrets, and the full rule
  list is the clobber-prevention baseline seam 0005 depends on. No
  response headers and no request lines are ever captured.

### D8. Pinned pre-authorized decision branches for create-vs-import

Only one reasonable shape: the scope requires both OQ-1 outcomes
pre-authorized so neither forces a re-plan. The branch rules are pinned in
Proposed Code Changes under `DECISION.md`; the deciding facts are pack
facts — a zone holds at most one entry-point ruleset per phase, and
Terraform deletes any rule omitted from a declared ruleset's configuration
— so EXISTS compels import-and-preserve and ABSENT compels create-fresh,
with no discretionary middle.

## Proposed Code Changes

### `scripts/cf-preflight-ch004.sh` (new) — c1, advances CH-004

Operator-run, fail-closed, GET-only inventory and token gate. Contract:

- Shape per `scripts/prod-db-dump.sh`: docstring header, usage block,
  `set -euo pipefail`.
- Zone ID is the runbook constant `8b31c6f0d9a24e7f5c08b2ad61e97f43`.
- Token acquisition: read `relayhq-prod/cloudflare-api-token` via
  `aws secretsmanager get-secret-value` into a shell variable. Exit
  nonzero with an explicit `FAIL` line if the value is empty or the
  single-space placeholder. Invariant: the token value never appears in
  any process argv and is never written to any file; the auth header
  reaches curl by a non-argv mechanism of the implementer's choice.
- Every curl invocation begins with `-q` as the first option, then
  `--fail-with-body -sS`, per the curlrc-injection fact and the
  `preflight.sh` pattern. Every Cloudflare call is a GET; the script
  contains no other HTTP verb anywhere.
- Captures written body-only to `docs/evidence/rl-412-ch004/`, in order:
  1. `token-verify.json` — `GET /user/tokens/verify` with the token under
     test; gate `jq -e '.success == true'` and status active; record
     token `id`.
  2. `token-policies.json` — `GET /user/tokens/{token_id}`. A 200 stores
     the policies. A denial is an expected outcome, not a script failure:
     store a JSON marker `{"policy_read": "denied"}` and continue.
  3. `dns-records.json` — the zone's DNS record list read, then the D7
     `content` redaction pass before write.
  4. `ssl-setting.json` — the zone's current SSL mode setting read.
  5. `pagerules-active.json` — `GET /zones/{zone_id}/pagerules` with
     `status=active`.
  6. `pagerules-disabled.json` — same endpoint with `status=disabled`.
     Both reads are mandatory because the endpoint's status filter
     defaults to a single value.
  7. `rulesets-list.json` — GET on the `/zones/{zone_id}/rulesets`
     collection path; must be 200 or the run fails closed.
  8. `entrypoint-http-config-settings.json` —
     `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint`.
     This is the only call permitted a 404; both the status and body are
     captured either way.
- Endpoint rule for the two reads the Context Pack does not name verbatim
  (DNS record list, SSL setting): the implementer takes the path from
  Cloudflare's published API reference, the method must be GET, and the
  self-test plus plan reviewer verify no non-GET verb exists in the
  script.
- Terminal behavior: a single explicit `PASS` line only when every gate
  above is satisfied; any other path exits nonzero. On any failure,
  `DECISION.md` must not be written and no decision is locked.

### `scripts/cf-preflight-ch004-test.sh` (new) — c1, advances CH-004

Offline self-test per the `kill-ports-test.sh` pattern: temp dir, `curl`,
`aws`, and `jq`-consuming shims in a `fake_bin` directory prepended to
`PATH`, no live dependency. Asserted contracts:

- Every curl invocation the script issues starts with `-q`.
- No invocation carries a non-GET method.
- The shim token value never appears in any recorded argv or any written
  capture file.
- Placeholder secret → nonzero exit before any Cloudflare shim is called.
- Non-200 on any call except the entrypoint read → nonzero exit, no
  `PASS` line.
- Happy path → all eight captures written, `content` fields redacted in
  `dns-records.json`, exactly one `PASS` line.

No CI job references `*-test.sh`, matching the existing pattern.

### `docs/evidence/rl-412-ch004/DECISION.md` (new) — c2, advances CH-004

The durable decision record. Required sections, pinned:

- `## Capture provenance` — UTC timestamp, operator, and the c1 commit SHA
  of the script that ran.
- `## Rollback baseline` — current SSL mode value; the proxied-record
  table (`app`, `api`, `metrics`, `staging`, `downloads.relayhq.io`
  expected per the runbook, confirmed from `dns-records.json`); page rules
  of both statuses with counts; the entry-point ruleset body verbatim, or
  its attested absence citing the `rulesets-list.json` 200.
- `## OQ-1 answer` — EXISTS iff `rulesets-list.json` is a 200 response
  containing a ruleset with phase `http_config_settings`; ABSENT iff 200
  and none. The entrypoint read's 404 is never cited as proof of absence.
  If the list read was not a 200 the run already failed closed and this
  file does not exist.
- `## Create-vs-import decision` — EXISTS ⇒ import-and-preserve: record
  the ruleset ID, the full `rules` array as the preservation baseline
  (Terraform deletes omitted rules on apply), and the seam 0005 import
  string `zones/8b31c6f0d9a24e7f5c08b2ad61e97f43/<ruleset_id>`; import
  execution stays non-scope. ABSENT ⇒ create-fresh: no ID exists to
  import, and one entry-point ruleset per phase means creation cannot
  collide. No third outcome is authorized.
- `## Token gate` — outcome PASS, FAIL, or INDETERMINATE recorded as FAIL.
  PASS iff `token-policies.json` is a 200 whose policies grant the
  `Config Settings Write` permission group with allow effect over the
  zone. FAIL iff a 200 shows no such grant. Policy read denied ⇒
  INDETERMINATE ⇒ recorded as FAIL for gating, with the note that the
  successful zone-ruleset reads prove `Config Settings Read` and that
  Read does not imply Write. Every non-PASS names the remediation:
  out-of-band token rotation per the runbook's Token rotation section,
  minting a token whose permission groups are known and updating both
  copies, then re-running this gate. Seam 0005 must not start its apply
  path on a non-PASS record.
- `## Hazards for seam 0005` — any page rule carrying an SSL setting
  action, flagged explicitly because page rules take precedence over
  configuration rules and would silently override the strict rule; the
  omitted-rule deletion behavior; the one-entrypoint-per-phase constraint.
- `## Tested-instance caveat` — per D6.

### Git hygiene (both commits)

Stage by explicit path only — never `git add -A`, `git add .`, or
`git add -f`. The untracked root `preflight.sh` must appear in neither
commit; both slot verifications check this.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | GET-only inventory script + offline self-test; no prod contact | `scripts/cf-preflight-ch004.sh`, `scripts/cf-preflight-ch004-test.sh` | `bash scripts/cf-preflight-ch004-test.sh && shellcheck scripts/cf-preflight-ch004.sh && git status --porcelain \| grep -c '^A.*preflight.sh$' \| grep -qx 0` |
| c2 | Redacted evidence captures + DECISION.md from the operator run | `docs/evidence/rl-412-ch004/*.json`, `docs/evidence/rl-412-ch004/DECISION.md` | `grep -q '## OQ-1 answer' docs/evidence/rl-412-ch004/DECISION.md && grep -q '## Token gate' docs/evidence/rl-412-ch004/DECISION.md && grep -q '## Rollback baseline' docs/evidence/rl-412-ch004/DECISION.md && grep -q 'redacted:sha256:' docs/evidence/rl-412-ch004/dns-records.json` |

## Production Deploy Safety

No file under `infra/` is touched, so no `deploy-web` or `infra` CI reason
fires on merge (`scripts/affected.mjs:119-136`). `docs/**` and
`scripts/cf-preflight-ch004*.sh` match no `affected.mjs` entry, so merging
this seam triggers no workflow. No `terraform` command runs in this seam.
The live zone is touched only by the GET calls pinned above, only between
the approved c1 and c2, only by an operator acting under this plan's human
approval.

## Test Plan

- `scripts/cf-preflight-ch004-test.sh` — the offline contract assertions
  listed in Proposed Code Changes; expected outcome: all assertions pass
  with no network or credential access.
- `shellcheck scripts/cf-preflight-ch004.sh` — clean; run locally since CI
  runs no shellcheck.
- Slot verification commands as pinned in Planned Commits.
- Slow-path verification recommended: yes — the seam-e2e reviewer should
  independently confirm every HTTP verb in the committed script is GET and
  that no capture file contains the token value, because read-only
  discipline is this seam's core safety property.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Script issues a mutating call against the prod zone | Outage-level; explicit scope breach | Agent must check instructions | Addressed — GET-only contract, self-test verb assertion, e2e re-check |
| `~/.curlrc` injects a method or URL into a nominal GET | Silent mutation or exfiltration | Agent may decide | Addressed — `-q` pinned as first option on every invocation |
| Token value leaks into argv, evidence, or shell history | Prod credential exposure | Agent must check instructions | Addressed — stdin/non-argv invariant, no-capture assertion in self-test |
| Entrypoint 404 misread as "no ruleset" | False create-fresh decision; seam 0005 clobbers or collides with the real ruleset | Agent must check instructions | Addressed — D4: rulesets list read is sole authority for OQ-1 |
| Single-status pagerules read misses disabled rules | Incomplete rollback baseline; an SSL-action page rule surfaces later and overrides seam 0005's rule | Agent may decide | Addressed — dual status-filtered reads pinned |
| AWS token copy differs from the GitHub environment secret | Gate certifies a token CI never uses | Agent must confirm with user | Addressed — D6 caveat recorded in DECISION.md; human sees it at both Tier 3 gates; rotation remediation closes it |
| AWS copy still holds the placeholder | Inventory cannot run; naive script emits confusing auth failures | Agent may decide | Addressed — explicit placeholder gate, fail-closed before any Cloudflare call |
| `git add -A` stages the untracked root `preflight.sh` | Scope breach on a file this seam must not own | Agent may decide | Addressed — explicit-path staging pinned; c1 verification checks |
| Policy read denied leaves Write capability unproven | Seam 0005 apply fails late, or someone assumes PASS | Agent must confirm with user | Addressed — INDETERMINATE recorded as FAIL, remediation named, 0005 blocked on non-PASS |
| Evidence discloses origin addresses via DNS content | New information leak the proxy exists to prevent | Agent may decide | Addressed — D7 content-hash redaction |

## Dependencies

- Seam 0003 committed (`depends_on`).
- Operator seat with prod AWS credentials, confirmed available
  (`aws sts get-caller-identity` returns the prod admin).
- `relayhq-prod/cloudflare-api-token` populated with a real value; if not,
  the seam fails closed at the placeholder gate and the token-rotation
  remediation is out-of-band per non-scope.
- This plan's Tier 3 human approval, which is the authorization to execute
  the c1 script against the prod zone.
