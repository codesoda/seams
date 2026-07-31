---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "CH-004 preflight decision gate: zone baseline, ruleset decision, token capability check"
tier: 3
tier_rationale: "Tier 3 per Locked Decision 7 default and the secrets-domain routing floor: the seam handles PROD_CLOUDFLARE_API_TOKEN and executes against the live production zone, with read-only discipline enforced only by procedure."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "rl-412-0004-ch004-preflight-gate"
pr_strategy: "independent seam PRs to main"
seam_pr_shape: independent_pr
merge_strategy: "Independent to main — branch from origin/main, PR targets main (base PR #455 merged)"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "CH-004 is split so the deciding evidence exists before any strict-mode mechanics are chosen: this seam is the preflight gate that answers OQ-1 and binds seam 0005's create-vs-import choice, which would otherwise be approved blind."
summary: "Read-only inventory of zone relayhq.io, a non-mutating capability test of the prod Cloudflare token, and a durable rollback baseline plus create-fresh vs. import-and-preserve decision record."
key_points:
  - "Every zone interaction is a GET; the sole permission test is policy enumeration with a dashboard fallback — terraform plan is rejected as the test vehicle."
  - "Both OQ-1 outcomes (entrypoint ruleset present or absent) are pre-authorized decision branches, so neither result forces a re-plan."
  - "Redaction rules are pinned before capture: token value never committed, proxied record values digest-redacted, ruleset JSON committed verbatim."
depends_on: ["0003"]
expected_files:
  - scripts/cloudflare-preflight-rl412.sh
  - scripts/cloudflare-preflight-rl412-test.sh
  - docs/runbooks/rl412-ch004-preflight-baseline.md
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
created_at: "2026-07-25"
---

# Seam Plan: 0004 - CH-004 preflight decision gate

Front matter above is the skim index. `task_kind` is `evidence_synthesis`: the
deliverable is a read-only inventory procedure plus a durable decision record,
not application code.

## Human Summary

Before we can safely turn on strict SSL for our production hostnames, we need
to know exactly what the Cloudflare zone looks like today and whether our
deployment credential is even allowed to make the change. This seam takes that
snapshot: which records are proxied, what SSL mode is active, what rules and
page rules already exist, and whether the production token carries the needed
write permission. On that evidence it locks the one open decision — build the
rule container fresh, or import and preserve the existing one — so the
follow-on change is planned against facts instead of guesses. Nothing
user-visible changes; nothing in Cloudflare is modified.

Tier 3 specifics: the risky act is executing read-only API calls against the
live production zone using the production Cloudflare token, carried by
`scripts/cloudflare-preflight-rl412.sh`. Blast radius if the procedure is
followed: zero mutation — no Cloudflare object changes, no Terraform runs, no
SSL mode reaches the zone. The seam's output binds seam 0005's Tier 3
create-vs-import choice; the strict-mode Terraform itself is out of scope.

## Discovery Summary

- OQ-1 is genuinely open: nothing in the pack records whether the zone has an
  `http_config_settings` entry-point ruleset. The published schema for
  `GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint` documents only a
  generic 4XX, and the live API returns 404 both for a missing entrypoint and
  for some authorization failures — a naive single read cannot answer OQ-1.
- The page-rules list (`GET /zones/{zone_id}/pagerules`) filters by a single
  `status` value by default; one unfiltered read silently omits either
  `active` or `disabled` rules. Page rules outrank configuration rules and
  legacy page rules can carry an SSL action, so a missed disabled rule is
  decision-relevant.
- The token the seam 0005 apply will actually use is the GitHub environment
  secret `PROD_CLOUDFLARE_API_TOKEN`, which cannot be read back through any
  API. The only readable copy is `relayhq-prod/cloudflare-api-token` in AWS
  Secrets Manager — created with a single-space placeholder and populated out
  of band, with no record of synchronization since.
- Zone-ruleset reads require `Config Settings Read`; the writes seam 0005
  needs (`PUT .../phases/{phase}/entrypoint`, `POST /zones/{zone_id}/rulesets`)
  require `Config Settings Write`. Read success proves nothing about Write.
  `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups` are
  tagged `API Tokens Read`, a user-scoped permission a zone-scoped token does
  not carry.
- `curl` reads `~/.curlrc` unless `-q` is the first option, and a curlrc can
  inject methods and request bodies — a direct threat to a read-only-by-GET
  discipline.
- `scripts/affected.mjs:150-165` matches nothing under `docs/**`, and under
  `scripts/` matches only `scripts/deploy-*.sh`; `scripts/affected.mjs:119-136`
  routes any `infra/` change into deploy CI. So docs plus non-`deploy-*`
  scripts merge with zero CI side effects, and `infra/` must not be touched.
- An untracked root `preflight.sh` from CH-002 sits in the worktree; it is not
  ignored, so `git add -A` or `git add .` would stage it into this seam.

## Seam Boundary

- **Smallest slice now**: two commits. c1 adds the read-only inventory script,
  its offline self-test, and the evidence-document skeleton with the redaction
  rules and decision-branch table. c2, after the operator runs the procedure
  against the live zone, adds the captured baseline and the completed decision
  record.
- **Checklist coverage**: CH-004, preflight portion only.
- **Explicit non-scope**: the `cloudflare_ruleset` / SSL strict Terraform, its
  tfvars gate, and the prod apply (seam 0005); any `terraform apply` or
  Locked Decision 6 digest-bound apply procedure; importing the entry-point
  ruleset into state; any zone-wide SSL change (permanently forbidden by
  Locked Decision 5); `downloads.relayhq.io` strict-validity; CH-005, CH-006,
  and the CH-007 sweep beyond this baseline; the untracked root `preflight.sh`
  (not staged, modified, or deleted); rotating, re-scoping, or creating any
  Cloudflare token.
- **Why this is not smaller**: the decision record is worthless without the
  inventory it is decided from, and the inventory procedure must be reviewed
  before it touches the production zone — one seam, two slots, with the human
  gate ahead of the first live call.

## Tier Rationale and Gates

- **Tier evidence**: Locked Decision 7 defaults RL-412 to Tier 3. The Tier 2
  argument — the committed diff is docs plus scripts and changes no live
  behavior — fails on execution: the seam runs a production secret against the
  live zone, and read-only discipline is enforced by procedure, not tooling
  (`read-only-discipline-enforced-by-procedure-not-by-tooling`). The
  `prod-cloudflare-token-secret-handling` flag is secrets-domain, so Tier 3
  routing floors apply regardless of the declared provisional tier. Final
  tier: 3.
- **Gate impact**: reviewer approval plus `/discuss` human plan approval
  before implementation — and implementation includes the first live API
  call, so no production request is made before the human gate. Report
  requires report-reviewer approval plus `/discuss` human approval before the
  final commit (c2). Human plan approval covers both declared slots.
- **Risk alignment**: the matrix is dominated by mutation-by-accident and
  secret-leak scenarios, both outage-level or credential-level, matching Tier
  3. No independent concerns are bundled; splitting further would put the
  live-zone execution in a seam with no reviewed procedure.

## Design Decisions

### D1: Final tier 3, not the provisional 2

Options: keep provisional Tier 2; raise to Tier 3. Chosen: Tier 3. Rationale
in Tier Rationale and Gates; recorded here because the scope delegated the
final call to the planner.

### D2: Token write-permission test — policy enumeration with dashboard fallback; terraform plan rejected

- **Options considered**: (a) `terraform plan` with the full prod variable
  set; (b) `GET /user/tokens/verify` plus policy enumeration via
  `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups`,
  with a Cloudflare-dashboard permission inspection as fallback.
- **Approach chosen**: (b).
- **Rationale**: `terraform plan` exercises only provider reads, so a token
  holding `Config Settings Read` but lacking `Config Settings Write` still
  plans cleanly — plan cannot prove the permission seam 0005 needs. It also
  produces a plan file, which Locked Decision 6 classes as a sensitive
  artifact that must not be committed or pasted, adding handling burden for
  zero proof. Path (b) is fully non-mutating and targets the actual grant:
  `GET /user/tokens/verify`, called with the prod token itself, returns that
  token's `id` and `status`; `GET /user/tokens/{token_id}` returns its
  `policies` (permission-group ids, resources, effect), resolvable against
  `GET /user/tokens/permission_groups` to a Config Settings Write verdict for
  zone `relayhq.io`. The two policy endpoints are `API Tokens Read`
  (user-scoped), which the prod token — if zone-scoped — will not carry, so
  the procedure pins three attempts in order: (1) policy read with the prod
  token itself (may succeed if the token is user-inclusive); (2) policy read
  of the prod token's id using an *existing* operator user token that holds
  `API Tokens Read`, if one exists (using an existing token is not the
  forbidden rotate/re-scope/create); (3) operator inspects the token's
  permission groups in the Cloudflare dashboard — non-mutating, no API token
  required — matching the dashboard entry to the id returned by verify. If
  all three are unavailable, the verdict is recorded as
  `unprovable-non-mutatively` and the gate fails closed (see D7 branch C').

### D3: The tested credential is the AWS Secrets Manager copy, with sync risk recorded

- **Options considered**: test the GitHub environment secret; test the AWS
  Secrets Manager copy at `relayhq-prod/cloudflare-api-token`.
- **Approach chosen**: the AWS copy, obtained via the Secrets Manager
  read call (the checkout's AWS identity is already the prod account:
  `arn:aws:iam::731408225964:user/admin`).
- **Rationale**: GitHub environment secrets cannot be read back through any
  API, so the AWS copy is the only testable artifact. Because the runbook
  records the AWS secret's placeholder origin and no synchronization since,
  byte-equality with the GitHub secret is unprovable; the decision record
  must therefore (i) name the tested artifact explicitly, (ii) record the
  verify `status` — a `success: false` or non-active status means the AWS
  copy is stale and the gate fails with "out-of-band operator sync required"
  (fixing it is non-scope), and (iii) carry the residual-risk line that seam
  0005's apply uses the GitHub secret, not the tested copy.

### D4: Helper script in `scripts/`, not inline runbook commands

- **Options considered**: commands inline in the evidence doc; a helper
  script `scripts/cloudflare-preflight-rl412.sh`.
- **Approach chosen**: the script, plus an offline self-test.
- **Rationale**: the read-only discipline is procedural, so it should live in
  one reviewable, greppable artifact rather than be re-typed per command; the
  repo's operator-helper pattern is established by `scripts/prod-db-dump.sh`
  (docstring header, `set -euo pipefail`, usage block, secret via stdin
  because "argv is world-readable via ps"). `affected.mjs` matches only
  `scripts/deploy-*.sh` under `scripts/`, so the name — which must not start
  with `deploy-` — triggers no CI. Inline commands lose because each manual
  retype is a fresh chance to omit `-q` or fat-finger a method.

### D5: Evidence location and redaction rules (pinned before capture)

Evidence and decision record live in one committed file,
`docs/runbooks/rl412-ch004-preflight-baseline.md` — `docs/**` matches nothing
in `affected.mjs`, so merging it triggers no CI. Redaction rules:

- **Token value**: never written to any file, log, or argv. Committed record
  carries the verify `status`, the token id truncated to its first 6
  characters, and the test timestamp.
- **Zone id, account id, DNS record ids**: committable — all are already
  published in `docs/runbooks/cloudflare.md`, so committing adds no exposure.
- **Proxied DNS record values**: redacted to `sha256:<digest>` of the value.
  Committing origin addresses would leak what the proxy hides; the digest
  still detects drift against the baseline, and restoration never comes from
  this doc — the records are Terraform-managed (the runbook's `terraform
  import` recipes cover them).
- **Entry-point ruleset JSON**: committed **verbatim** (id, every rule's
  `action`, `expression`, `action_parameters`, order). This is the one place
  fidelity is the safety mechanism: Terraform deletes any rule omitted from a
  declared ruleset, so the complete rule list is seam 0005's
  clobber-prevention baseline. Rule expressions reference public zone
  hostnames already published in the runbook.
- **Page rules, SSL mode value**: committed verbatim; nothing sensitive.
- **Raw API responses**: captured to an operator temp directory outside the
  worktree, curated into the doc, then deleted. Nothing raw is committed and
  nothing is written under `.seams/` (ignored, and `git add -f` overrides
  ignores).

### D6: Page-rule surface requires two reads

Only reasonable approach: `GET /zones/{zone_id}/pagerules` defaults to a
single `status` value, and rules have status `active` or `disabled`, so the
complete surface requires exactly two reads, `status=active` and
`status=disabled`. Pinned because a single read looks complete and is not.

### D7: OQ-1 disambiguation rule and pre-authorized decision branches

The entrypoint read's 404 is ambiguous (missing entrypoint vs. some
authorization failures), so the procedure pins list-before-entrypoint:

1. `GET` the zone rulesets list (a zone-ruleset read, same
   `Config Settings Read` tag as the entrypoint read).
2. `GET /zones/8b31c6f0d9a24e7f5c08b2ad61e97f43/rulesets/phases/http_config_settings/entrypoint`.

A 404 from step 2 counts as "absent" **only** when step 1 returned 200; step
1's body is itself primary OQ-1 evidence, since a zone holds at most one
entry-point ruleset per phase and it would appear in the list. Pre-authorized
branches (both approved with this plan, so neither outcome forces a re-plan):

- **Branch A — absent** (list 200, no `http_config_settings` zone ruleset,
  entrypoint 404): decision record locks **create-fresh**. Seam 0005 authors
  a new `cloudflare_ruleset` (`kind`, `name`, `phase` required) carrying only
  the hostname-scoped rule; no import.
- **Branch B — present** (entrypoint 200): decision record locks
  **import-and-preserve**. The verbatim ruleset JSON is captured per D5; seam
  0005 must declare every existing rule plus the new one and import via
  `terraform import cloudflare_ruleset.<name>
  'zones/<zone_id>/<ruleset_id>'` — the import itself is seam 0005's state
  mutation, not this seam's.
- **Branch C — indeterminate** (list read fails, or verify fails per D3, or
  the write-permission verdict is `proven-lacking` or
  `unprovable-non-mutatively` per D2): the gate **fails closed**. No decision
  is locked, the record states the failing step and verdict, remediation is
  out-of-band operator action, and seam 0005 stays blocked.

### D8: curl hardening contract

Only reasonable approach given the pack's curlrc fact. Every curl invocation
in the script: `-q` as the **first** option (a curlrc can inject methods and
bodies — the one local vector that turns this procedure mutating),
`--fail-with-body -sS`, responses asserted with `jq -e` fail-closed, matching
the fail-closed probe shape CH-002's preflight established. The token must
never appear in any process argv — not the script's and not curl's — so the
Authorization header is delivered via curl config read from stdin or a
mode-0600 header file, never `-H "Authorization: ..."` on the command line;
the exact mechanism is the implementer's, the no-argv invariant is not. The
script contains no `-X`/`--request`, no `--data*`, `--form`, or
`--upload-file` in any form — enforced by the c1 verification grep.

## Proposed Code Changes

**`scripts/cloudflare-preflight-rl412.sh`** (new; advances CH-004). Operator
helper in the `prod-db-dump.sh` shape: docstring header, `set -euo pipefail`,
usage block; token read from stdin into a variable (argv is world-readable
via ps). Contract, in order, all fail-closed per D8:

1. `GET /user/tokens/verify` with the token under test → assert success,
   capture `id` and `status` (D3).
2. Zone rulesets list read → OQ-1 primary evidence (D7).
3. Phase entrypoint read for `http_config_settings` → 404 interpreted per D7.
4. Zone DNS records list read → proxied-record inventory; expected proxied
   set from the runbook: `app`, `api`, `metrics`, `staging`,
   `downloads.relayhq.io`; values digest-redacted on output (D5).
5. Zone SSL setting read → current SSL mode value.
6. Page rules read twice, `status=active` then `status=disabled` (D6).
7. Token policy enumeration attempts per D2 (attempt 3, the dashboard
   inspection, is a printed operator instruction, not an API call).
8. Print a single explicit `PASS`/`FAIL` line plus the branch (A/B/C).

The script performs no write of any kind, invokes no terraform, and never
calls the runbook's documented `POST /zones/{zone_id}/purge_cache`.

**`scripts/cloudflare-preflight-rl412-test.sh`** (new; advances CH-004).
Offline self-test in the `scripts/kill-ports-test.sh` pattern: temp dir,
`fake_bin` curl shim prepended to `PATH`, no live dependency. Asserts:
missing stdin token aborts nonzero; shimmed non-success verify → `FAIL` and
nonzero exit; shimmed happy-path fixtures → `PASS` with correct branch;
static self-check that the script contains no forbidden method/data flags.
No CI job references `*-test.sh`, so this adds no CI surface.

**`docs/runbooks/rl412-ch004-preflight-baseline.md`** (new; advances CH-004).
c1 commits the skeleton: redaction rules (D5), the branch table (D7), and the
required decision-record fields. c2 completes it with captured evidence.
Required fields, all mandatory for c2:

- `Decision:` `create-fresh` | `import-and-preserve` | `FAILED-CLOSED`
- OQ-1 answer with HTTP evidence: list status, entrypoint status, ruleset id
  when present; Branch B: verbatim ruleset JSON.
- Current zone SSL mode value.
- Proxied-record table: name, type, record id, proxied flag, value digest.
- Page rules under both statuses, any SSL-setting actions flagged (they
  outrank configuration rules — direct input to seam 0005).
- Token section: tested artifact (`relayhq-prod/cloudflare-api-token`),
  verify status, truncated id, write-permission verdict
  (`proven-held` | `proven-lacking` | `unprovable-non-mutatively`), method
  used (D2 attempt number), and the D3 residual-sync-risk line.
- Run timestamp (UTC) and operator identity.

**Git hygiene (binds the implementer)**: stage the three expected files by
explicit path only; `git add -A` / `git add .` are forbidden — they would
stage the untracked root `preflight.sh`, which a reviewer reads as scope
excess. No file under `infra/` is created or modified.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Reviewed procedure before any live call: inventory script, offline self-test, evidence-doc skeleton | `scripts/cloudflare-preflight-rl412.sh`, `scripts/cloudflare-preflight-rl412-test.sh`, `docs/runbooks/rl412-ch004-preflight-baseline.md` | `shellcheck scripts/cloudflare-preflight-rl412.sh && ! grep -nE -- '--request|--data|--form|--upload-file|-X ' scripts/cloudflare-preflight-rl412.sh && bash scripts/cloudflare-preflight-rl412-test.sh` |
| c2 | Captured baseline and completed decision record after the operator run | `docs/runbooks/rl412-ch004-preflight-baseline.md` | `grep -q '^Decision:' docs/runbooks/rl412-ch004-preflight-baseline.md && ! grep -qiE 'authorization: *bearer' docs/runbooks/rl412-ch004-preflight-baseline.md` |

## Production Deploy Safety

No path under `infra/` changes, so neither the `deploy-web` nor the `infra`
CI reason fires (`scripts/affected.mjs:119-136`) and merging to `main`
triggers no staging plan/apply. `docs/**` matches nothing in the docs-lint
list and the new scripts do not match `scripts/deploy-*.sh`
(`scripts/affected.mjs:150-165`), so the seam's merge is CI-inert. No
terraform command runs in this seam; `infra/.terraform.lock.hcl` is
untouched. A reviewer detects scope excess by exactly the boundary's tests:
any `infra/*.tf` diff, any mutated Cloudflare object, or any strict SSL mode
reaching the zone.

## Test Plan

- `scripts/cloudflare-preflight-rl412-test.sh` — offline, shimmed-curl
  self-test; expected outcomes per Proposed Code Changes (abort on missing
  token, fail-closed on non-success verify, correct PASS/branch output,
  forbidden-flag static check).
- Slot verification commands as pinned in Planned Commits (shellcheck and
  the forbidden-method grep for c1; decision-line presence and
  bearer-leak grep for c2). CI runs none of these — no shellcheck in CI, no
  lint on `docs/**`, no `*-test.sh` references — so the slot commands are the
  entire verification surface and must pass locally.
- Slow-path verification: not applicable; there is no deploy path to
  exercise, and inventing one would violate the read-only boundary.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| A `~/.curlrc` injects a method or body into an inventory call | A "read-only" run mutates the prod zone — outage-level | Agent may decide | Addressed — `-q` first option on every invocation, no `-X`/`--data*` anywhere, enforced by c1 grep |
| Entrypoint 404 caused by auth failure is read as "absent" | Branch A chosen falsely; seam 0005 creates/PUTs the phase entrypoint and clobbers existing rules (one entrypoint per phase; Terraform deletes undeclared rules) | Agent may decide | Addressed — D7 list-first rule; 404 counts as absent only after a 200 list |
| Single-status page-rule read misses disabled SSL-action rules | Incomplete baseline; a re-enabled page rule later overrides seam 0005's configuration rule | Agent may decide | Addressed — D6 two-read requirement |
| AWS Secrets Manager copy is not the GitHub environment secret | Capability verdict describes the wrong credential; seam 0005's apply fails or over-succeeds at auth | Agent must confirm with user | Addressed as recorded residual — D3 requires the tested-artifact line and sync-risk statement in the decision record; equality is unprovable by API |
| Write permission unprovable non-mutatively (zone-scoped token, no operator `API Tokens Read` token, no dashboard access) | Gate cannot confirm the permission seam 0005 needs | Agent must confirm with user | Addressed — D2/D7 branch C fails closed with verdict `unprovable-non-mutatively`; remediation is out-of-band |
| Token value leaks into argv, evidence doc, or logs | Prod credential exposure | Agent may decide | Addressed — stdin intake, no-argv invariant (D8), D5 redaction, c2 bearer grep |
| Untracked root `preflight.sh` gets staged | Scope excess finding; seam ships a non-seam-owned file | Agent may decide | Addressed — explicit-path staging only, `git add -A`/`.` forbidden |
| Evidence doc leaks origin addresses behind proxied records | Origin exposure defeats the proxy | Agent may decide | Addressed — D5 digest redaction; restoration authority stays with Terraform |

## Dependencies

- Seam 0003 committed (`depends_on: ["0003"]`); base PR #455 merged, branch
  from `origin/main`.
- Tier 3 human plan approval recorded **before** any live API call —
  execution is implementation.
- Operator session with prod AWS access (present on this checkout:
  `arn:aws:iam::731408225964:user/admin`) to read the Secrets Manager copy.
- For D2 attempts 2-3: an existing operator user token with `API Tokens
  Read`, or Cloudflare dashboard access; absence routes to branch C, not to
  token creation.
