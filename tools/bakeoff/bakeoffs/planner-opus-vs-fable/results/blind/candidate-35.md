---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "CH-004 preflight decision gate: zone inventory, OQ-1 resolution, token capability check"
tier: 3
tier_rationale: "Tier 3 because the seam handles the prod Cloudflare token (secrets-domain flag routes Tier 3 regardless of declared tier) and Locked Decision 7's Tier 2 exception requires verifiably-no-live-behavior, which procedure-enforced read-only discipline cannot verify."
checklist_ids: ["CH-004"]
branch: "seam/rl-412-0004-ch004-preflight-decision-gate"
pr_strategy: "independent seam PRs to main"
seam_pr_shape: independent_pr
merge_strategy: "Independent to main — branch from origin/main, PR targets main"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "CH-004 is split so the create-vs-import decision is made on evidence instead of being approved before the evidence exists; this seam is the evidence-and-decision half, and it must pre-authorize both OQ-1 outcomes so neither result forces a re-plan."
summary: "Captures a read-only rollback baseline of zone relayhq.io, resolves OQ-1 by pinned disambiguation rule, locks create-fresh vs import-and-preserve mechanically from that evidence, and determines by non-mutating test whether PROD_CLOUDFLARE_API_TOKEN carries Config Settings Write."
key_points:
  - "Every zone interaction is a GET; the only mutation-capable secret is handled under pinned never-on-argv, never-in-evidence rules."
  - "Both OQ-1 branches are pre-decided by rule: ruleset exists ⇒ import-and-preserve (at most one entry-point ruleset per phase); absent ⇒ create-fresh."
  - "Verification proves no infra/ diff, no unredacted token material in evidence, and inventory completeness against the runbook's published proxied-record set."
depends_on: ["0003"]
expected_files:
  - docs/runbooks/rl-412-ch004-preflight.md
  - docs/evidence/RL-412/seam-0004/dns-records.json
  - docs/evidence/RL-412/seam-0004/ssl-mode.json
  - docs/evidence/RL-412/seam-0004/pagerules-active.json
  - docs/evidence/RL-412/seam-0004/pagerules-disabled.json
  - docs/evidence/RL-412/seam-0004/rulesets-list.json
  - docs/evidence/RL-412/seam-0004/entrypoint-http-config-settings.json
  - docs/evidence/RL-412/seam-0004/token-check.md
  - docs/evidence/RL-412/seam-0004/decision-record.md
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

This seam completes the go/no-go homework before we touch how relayhq.io talks
to our servers: it writes down exactly what the zone looks like today (which
hostnames are proxied, the current SSL mode, every existing page rule and
traffic rule), decides — from that evidence, by a fixed rule — whether the next
seam creates a fresh rule container or imports the existing one, and confirms
whether our production credential can actually make the change the next seam
needs. It does this now because Locked Decision 5 requires this gate to be
complete before any strict-mode mechanics are chosen, and OQ-1 blocks seam 0005
until it is. Nothing user-visible changes; the zone is only read, and the repo
gains documentation and evidence files.

Tier 3 append: the risky element is executing live API calls against the
production zone with `PROD_CLOUDFLARE_API_TOKEN`, a credential that can also
mutate the zone; the carrying entry is the operator procedure
`docs/runbooks/rl-412-ch004-preflight.md`. Blast radius: intended change is
docs-only; the credible failure modes are token exposure or an accidental
mutating call, and both are excluded by pinned procedure contracts below (no
Terraform apply, no write verbs, no token on argv or in evidence). All zone
mutation, all Terraform, and the strict-mode rule itself are out of scope.

## Discovery Summary

- `docs/runbooks/cloudflare.md` already publishes the zone ID
  (`8b31c6f0d9a24e7f5c08b2ad61e97f43`), the account ID, and all five DNS record
  IDs. Those identifiers are therefore not secrets and need no redaction; the
  runbook's proxied set (`app`, `api`, `metrics`, `staging`,
  `downloads.relayhq.io`) is a free cross-check for inventory completeness.
- The page-rules list endpoint defaults its `status` filter to a single value;
  one unfiltered call silently omits the other status. A "complete page-rule
  surface" requires two calls: `status=active` and `status=disabled`.
- The entrypoint read (`GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint`)
  returns 404 both for a missing ruleset and for some authorization failures.
  OQ-1 cannot be answered from that call alone.
- Token self-introspection is expected to fail: `GET /user/tokens/{token_id}`
  and `GET /user/tokens/permission_groups` are tagged `API Tokens Read`, a
  user-scoped permission, and a zone-scoped token carries no user-scoped
  permissions. Only `GET /user/tokens/verify` is guaranteed callable with the
  token itself.
- The AWS Secrets Manager copy (`relayhq-prod/cloudflare-api-token`) was
  created with a single-space placeholder and the runbook does not record a
  sync since; the retrieved value must be validated before use.
- `scripts/affected.mjs:119-136` routes any `infra/` change into `deploy-web`,
  which on merge to `main` triggers the staging deploy workflow; nothing under
  `docs/**` matches any CI reason (`scripts/affected.mjs:150-165`). Docs are
  the only CI-inert home for this seam's output.
- `curl` reads `~/.curlrc` unless `-q` is the first option, and a curlrc can
  inject methods and bodies — a curlrc could turn a "read-only" call into a
  write. Local curl is 8.7.1.
- An untracked root `preflight.sh` from CH-002 sits in the worktree;
  `git add -A` / `git add .` would stage it, which the scope forbids.
- `aws sts get-caller-identity` resolves to the prod admin user, so Secrets
  Manager retrieval is available to the operator; the runbook's "Token
  rotation" section shows the operator also has Cloudflare dashboard access.
- Legacy page rules can carry an SSL setting and take precedence over
  configuration rules, so any SSL-action page rule found is a decision-relevant
  finding for seam 0005, not just baseline noise.

## Seam Boundary

- **Smallest slice now**: one commit adding the operator procedure
  (`docs/runbooks/rl-412-ch004-preflight.md`), the redacted evidence captures
  under `docs/evidence/RL-412/seam-0004/`, and the decision record. The
  procedure is executed once against the live zone before the report; every
  zone call is a GET.
- **Checklist coverage**: CH-004, preflight half only.
- **Explicit non-scope**: the configuration rule itself (`cloudflare_ruleset`,
  SSL strict Terraform, tfvars gate, prod apply — seam 0005); any
  `terraform apply` or plan-file gate (Locked Decision 6 procedure); importing
  the existing entry-point ruleset into state; any zone-wide SSL change
  (permanently forbidden by Locked Decision 5); `downloads.relayhq.io`
  strict-validity; CH-005/CH-006 and the rest of CH-007; the untracked
  `preflight.sh` (not staged, not modified, not deleted); token rotation or
  re-scoping (out-of-band operator action if the capability check fails).
- **Why this is not smaller**: the decision record is only valid over a
  same-session inventory (splitting capture from decision would let the zone
  drift between them), and the token check shares the same credential-handling
  session; splitting any of the three leaves a gate that Locked Decision 5
  would not call complete.

## Tier Rationale and Gates

- **Tier evidence**: final tier is 3. The scope declared provisional Tier 2 on
  the docs-only diff, but three facts override it: (1) the
  `prod-cloudflare-token-secret-handling` flag is secrets-domain, and
  secrets-domain flags apply Tier 3 routing floors regardless of declared
  tier; (2) Locked Decision 7 defaults RL-412 to Tier 3 and admits Tier 2 only
  for seams that *verifiably* change no live behavior — here read-only
  discipline is enforced by procedure, not tooling (its own risk flag), so the
  no-live-behavior claim is asserted, not verified; (3) the seam's output
  binds a later Tier 3 seam, so an error here silently corrupts a Tier 3
  decision.
- **Gate impact**: reviewer approval plus human `/discuss` plan approval before
  the procedure is executed against the zone; report-reviewer approval plus
  human `/discuss` approval before the final commit and any publication. The
  human plan gate is also the authorization to run live prod reads with the
  prod token — the procedure must not be executed before it.
- **Risk alignment**: every matrix row below is either a token-handling or a
  live-zone row; the tier matches. The bundle is coherent (one credential
  session, one zone snapshot), not an artifact of stacking unrelated risk.

## Design Decisions

### D1 — Where the procedure and evidence live: `docs/`

- **Options considered**: `.seams/RL-412/` alongside the plan; a helper plus
  captures under `scripts/`; `infra/` next to the Terraform; `docs/`.
- **Approach chosen**: procedure at `docs/runbooks/rl-412-ch004-preflight.md`,
  evidence and decision record under `docs/evidence/RL-412/seam-0004/`.
- **Rationale**: `.gitignore:7` ignores `.seams/`, so evidence there is not
  durable in the PR without `git add -f`, and force-adding ignored paths is
  exactly the kind of staging surprise this seam must avoid. Any `infra/` path
  triggers the `deploy-web` and `infra` CI reasons (`scripts/affected.mjs:119-136`)
  and a staging plan+apply on merge — unacceptable for a seam whose reviewer
  detects scope excess on any infra change. `docs/**` matches no CI reason
  (`scripts/affected.mjs:150-165`) and no lint config, so the commit is
  CI-inert, and `docs/runbooks/` is where the existing Cloudflare operator
  material already lives.

### D2 — Inline commands in the runbook, no helper script

- **Options considered**: a `scripts/` helper (optionally with an offline
  self-test in the `kill-ports-test.sh` shim style); inline commands in the
  runbook.
- **Approach chosen**: inline commands, one fenced command block per inventory
  step, each with its expected-output check.
- **Rationale**: the procedure runs once; a script is durable surface for a
  one-shot task. CI runs no shellcheck, so a script gets no automated safety a
  runbook lacks. The read-only guarantee is procedural, and a reviewer can
  audit "every command is a GET" far more directly across labeled inline
  blocks than through a script's control flow. The repo's own precedent for
  ad-hoc preflight scripts is the untracked root `preflight.sh` this scope has
  to route around. The self-test option loses with the script: shimming curl
  offline would test scaffolding, not the read-only property that matters.

### D3 — Token retrieval and handling contract

- **Options considered**: read the GitHub environment secret (impossible —
  environment secrets cannot be read back through any API); operator pastes
  the token interactively; retrieve the AWS Secrets Manager copy at
  `relayhq-prod/cloudflare-api-token`.
- **Approach chosen**: retrieve from AWS Secrets Manager, then validate before
  any zone call: reject a value that is empty or the single-space placeholder,
  then require `GET /user/tokens/verify` to return `success == true` and
  `result.status == "active"`. Either failure is a gate FAIL with the finding
  "AWS copy not synchronized with the GitHub environment secret"; remediation
  is the runbook's out-of-band Token rotation path, which is non-scope.
- **Rationale**: the AWS copy is the only retrievable store, and the operator
  identity is already the prod admin. The placeholder history makes
  validate-before-use mandatory: an inventory "run" against a dead token would
  read every 404 as ambiguous and could push an operator toward improvising.
  Handling contract, pinned for every command in the procedure: the token is
  read into a shell variable and written once to a `0600` header file in a
  private temp directory; every curl call is invoked as
  `curl -q --fail-with-body -sS -H @<headerfile> ...` (`-q` first, because
  `~/.curlrc` can inject methods and bodies and would silently break the
  read-only guarantee); the token never appears on any argv (the
  `prod-db-dump.sh` comment "argv is world-readable via ps" is the repo's own
  rule for this); the temp directory is deleted in the procedure's final step;
  the token value never enters any evidence file.

### D4 — OQ-1 disambiguation rule for the entrypoint 404

- **Options considered**: trust the entrypoint read alone; entrypoint read
  cross-checked against the zone rulesets list.
- **Approach chosen**: call both `GET /zones/{zone_id}/rulesets` (list) and
  `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint`.
  Decision rule: a 404 from the entrypoint read is accepted as "ruleset
  absent" only when the list read succeeded in the same session **and** the
  list contains no ruleset with phase `http_config_settings`. A 2xx entrypoint
  read is "ruleset exists"; capture its ruleset id and its complete `rules`
  list. Any other combination — list read fails, or list and entrypoint
  disagree — is a gate FAIL recorded as "OQ-1 unresolved: read authorization
  or API inconsistency", with no absence conclusion drawn.
- **Rationale**: the published schema documents only a generic 4XX and the
  live API returns 404 for both a missing entrypoint and some authorization
  failures, so the single read cannot distinguish "no ruleset" from "no
  permission". Both reads are tagged `Config Settings Read`, so a successful
  list proves the Read grant and removes the authorization explanation for the
  entrypoint 404. Trusting the single read risks answering OQ-1 "absent" when
  the truth is "unauthorized" — which would send seam 0005 down create-fresh
  against a zone that already has an entry-point ruleset, the exact clobber
  scenario the risk flags name.

### D5 — Create-fresh vs import-and-preserve is a rule, not a judgment

- **Options considered**: leave the choice to planner judgment after seeing
  the evidence; pin a mechanical decision function now.
- **Approach chosen**: pin the function. Ruleset exists ⇒
  **import-and-preserve**: seam 0005 must import
  `zones/8b31c6f0d9a24e7f5c08b2ad61e97f43/<ruleset_id>` and declare every
  captured existing rule verbatim in configuration before adding its own.
  Ruleset absent (per D4) ⇒ **create-fresh**: seam 0005 declares a new
  `cloudflare_ruleset` with `kind`, `name`, `phase = http_config_settings`.
- **Rationale**: the function is forced by two provider facts, so judgment
  adds only re-plan latency. A zone holds at most one entry-point ruleset per
  phase, so "create alongside an existing one" is not an available branch.
  Terraform manages every rule of a ruleset it declares and deletes omitted
  rules on apply, so managing an existing ruleset without transcribing its
  full rule list is the outage-level clobber; that is why the D4 capture must
  include the complete `rules` list, and why the decision record carries it as
  the rollback baseline seam 0005 transcribes from. Pinning both branches now
  is what the scope requires: either OQ-1 outcome proceeds without a re-plan.

### D6 — Non-mutating Config Settings Write test: introspection ladder with dashboard fallback, never a probe write, never terraform plan

- **Options considered**: (a) `GET /user/tokens/verify` then
  `GET /user/tokens/{token_id}` to read the token's policies; (b) a
  deliberately-invalid `PUT` to the entrypoint to distinguish 403 from 400;
  (c) `terraform plan` with the full prod variable set; (d) operator reads the
  token's permission groups in the Cloudflare dashboard.
- **Approach chosen**: ladder of (a) then (d). Step 1: `verify` yields the
  token `id` and confirms `active`. Step 2: attempt
  `GET /user/tokens/{token_id}`; if it succeeds, the policies answer the
  question directly — record whether a policy grants the `Config Settings
  Write` permission group on zone `relayhq.io` with allow effect. Step 3 (the
  expected path, since the endpoint is user-scoped and the token is
  zone-scoped): the operator opens the token in the Cloudflare dashboard —
  the same view the runbook's Token rotation section already uses — and
  transcribes its permission groups and zone resources into
  `docs/evidence/RL-412/seam-0004/token-check.md`, stating the method used.
  If neither step 2 nor step 3 can be completed, the capability question is
  recorded as UNRESOLVED and the gate FAILS; no probe of any kind is
  substituted.
- **Rationale**: (b) loses outright: a `PUT` to the phase entrypoint is a
  write verb against the single entry-point ruleset, the boundary forbids any
  update attempt, and a body that is accidentally valid replaces the ruleset —
  the one accident this seam exists to make impossible. (c) loses on three
  counts: `terraform plan` exercises reads, so a clean plan proves `Config
  Settings Read` — which the D4 inventory calls already prove for free — and
  says nothing about Write; Locked Decision 6 makes plan files for this zone
  sensitive artifacts that must not be committed or pasted, so the test's own
  evidence could not be durably recorded; and it widens prod-credential
  exposure into a full local Terraform run for no added signal. (d) is
  faithful (the dashboard shows the token's effective policies), non-mutating,
  uses no API call at all, and is already an established operator surface.
  The scope accepts either answer — the token carries the permission or it
  lacks it — so a determined "lacks Write" is a gate PASS with a finding that
  blocks seam 0005 pending out-of-band rotation, not a failure of this seam.

### D7 — Redaction rules, pinned before capture

- **Options considered**: redact everything identifier-shaped; commit raw
  captures; field-level rules.
- **Approach chosen**: field-level rules, applied to every evidence file
  before it is written into the repo:
  - **Keep**: zone ID, account ID, DNS record IDs, record names, types,
    proxied flags, TTLs — all already published in
    `docs/runbooks/cloudflare.md`, so committing them adds zero exposure.
  - **Redact**: the `content` value of every DNS record, replaced with
    `<redacted-origin>` — origin addresses behind proxied records are exactly
    what proxying conceals, and no downstream decision needs them.
  - **Redact**: the token value (never captured at all, per D3) and the token
    `id` from the verify response, replaced with `<token-id>`; keep `status`.
  - **Keep in full**: ruleset ids, complete ruleset `rules` (action,
    expression, action_parameters), and complete page-rule bodies — this is
    the rollback baseline and the import-and-preserve source of truth; a
    redacted baseline cannot be transcribed by seam 0005.
- **Rationale**: blanket redaction destroys the baseline's purpose; raw
  capture leaks origins and token metadata. The published-in-runbook test is
  the objective line between the two.

## Proposed Code Changes

All paths are new files; nothing existing is modified. Advances CH-004
(preflight half).

### `docs/runbooks/rl-412-ch004-preflight.md`

The operator procedure. Pinned contract — the implementer writes the exact
command blocks, but each of these properties is fixed:

- Ordered steps: (1) token retrieval and validation per D3; (2) inventory
  reads; (3) OQ-1 disambiguation per D4; (4) capability ladder per D6; (5)
  redaction per D7 and evidence write-out; (6) decision-record completion; (7)
  temp-file cleanup.
- Inventory reads, all against zone `8b31c6f0d9a24e7f5c08b2ad61e97f43`, all
  GET: the zone's DNS records list, filtered to proxied records and
  cross-checked against the runbook's published proxied set (`app`, `api`,
  `metrics`, `staging`, `downloads.relayhq.io`) — a mismatch is captured as a
  finding, not silently reconciled; the zone's current SSL mode setting; the
  page-rules list called exactly twice, `status=active` and `status=disabled`,
  captured as two files — a single call is a defect because the endpoint
  filters to one status by default; the zone rulesets list and the
  `http_config_settings` phase entrypoint read.
- Every API command follows the D3 curl discipline (`-q` first,
  `--fail-with-body -sS`, header file, no token on argv) and pipes through a
  `jq -e` assertion on `.success == true` in the fail-closed style the
  existing `preflight.sh` established; any assertion failure stops the
  procedure at that step.
- The procedure states its own authorization precondition: it is run once,
  by the operator, only after this plan's human `/discuss` approval is
  recorded.
- Explicit staging instruction: stage by explicit path only; `git add -A` and
  `git add .` are forbidden because they would stage the untracked root
  `preflight.sh`.
- An SSL-action scan over both page-rule captures: any page rule carrying an
  SSL setting is flagged in the decision record, because page rules take
  precedence over configuration rules and would sit above seam 0005's rule.

### `docs/evidence/RL-412/seam-0004/` (captures)

Eight files as listed in `expected_files`: five JSON captures for DNS
records, SSL mode, both page-rule statuses, and the rulesets list; one file
for the entrypoint result (the 2xx JSON body, or the recorded 404 plus the
D4 disambiguation outcome); `token-check.md` for the D6 ladder result and
method; all post-redaction per D7.

### `docs/evidence/RL-412/seam-0004/decision-record.md`

The durable decision record. Pinned schema — one section per field, no field
optional:

- Capture timestamp (UTC) and operator session note.
- OQ-1 answer (`exists` / `absent`) and the D4 rule branch that produced it.
- Ruleset id and complete rule list when it exists, or the absence proof.
- Locked decision: `create-fresh` or `import-and-preserve`, citing D5's rule
  — seam 0005 consumes this field and the baseline; the approved master plan
  is immutable, so OQ-1's resolution lives here and in the ledger, not in a
  plan-doc edit.
- Current zone SSL mode; proxied-record set and the runbook cross-check
  result; page-rule counts by status and the SSL-action flag result.
- Token capability result: `Config Settings Write` present / absent /
  UNRESOLVED, with the D6 method used; `Config Settings Read` proven by the
  successful inventory reads themselves.
- Gate verdict: PASS only when the inventory is complete, OQ-1 is resolved,
  the branch is locked, and the capability question is determined (either
  answer); otherwise FAIL with the specific unresolved item. FAIL is a valid
  seam outcome — the record documents the blocker and this seam still ships
  its evidence.

## Production Deploy Safety

Docs-only commit; no path under `infra/` or `scripts/`, so no
`scripts/affected.mjs` CI reason fires and merge to `main` triggers no deploy
workflow. No Cloudflare object is created, updated, or deleted; no
`terraform plan` or `apply` runs; no strict SSL mode reaches the zone in any
form. The one live interaction — the read-only inventory session — happens
between the human plan gate and the report, under the D3/D4/D6 contracts.

## Test Plan

Evidence-synthesis seam: verification is over the artifacts and the diff, not
a test suite.

- `git diff --stat origin/main -- infra/` — must be empty (scope-excess
  detector from the boundary).
- `git status --porcelain` — must show only the `expected_files` paths as
  added, with root `preflight.sh` still untracked and unmodified.
- `jq -e '.success == true'` against each committed JSON capture — proves the
  fail-closed assertions held end to end.
- `jq` membership check that the DNS capture's proxied names include exactly
  the runbook's published set, or that the decision record carries the
  mismatch finding.
- Both `pagerules-active.json` and `pagerules-disabled.json` exist — the
  dual-status contract held.
- `grep -RInE 'Bearer|Authorization' docs/evidence/RL-412/seam-0004/` — no
  matches; spot-check that DNS `content` fields read `<redacted-origin>` and
  the verify capture reads `<token-id>`.
- Decision record contains every pinned schema field and a PASS/FAIL verdict
  consistent with the captures.

Slow-path verification: not recommended; there is no build, deploy, or test
surface, and re-running the live inventory for verification would double prod
API sessions for no new signal.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| A curlrc-injected method or body turns a "read-only" call into a write | Outage-level zone mutation | Agent may decide | Addressed — `-q` mandatory first option on every curl (D3) |
| Token appears in argv, shell history, or evidence | Prod credential exposure | Agent may decide | Addressed — header-file discipline, redaction rules, grep verification (D3, D7) |
| Entrypoint 404 read as "absent" when it is an authorization failure | Seam 0005 goes create-fresh against an existing ruleset and clobbers it | Agent may decide | Addressed — D4 requires a successful rulesets-list read before accepting absence |
| Single page-rules call captures one status only | Baseline misses disabled rules; incomplete rollback surface | Agent may decide | Addressed — dual `status=active`/`status=disabled` calls pinned |
| Baseline omits rules of an existing ruleset | Seam 0005's Terraform deletes every omitted rule on apply | Agent may decide | Addressed — D4/D5 require the complete `rules` capture in the decision record |
| AWS secret still the single-space placeholder | Dead-token run misreads every 404; operator improvises | Agent may decide | Addressed — validate-then-verify before any zone call; FAIL with sync finding (D3) |
| Neither policy introspection nor dashboard access resolves Write | Capability question undetermined | Agent must confirm with user | Addressed — gate FAILS as UNRESOLVED; no probe write is ever substituted (D6) |
| `git add -A` stages the untracked `preflight.sh` | Scope violation on a non-owned file | Agent may decide | Addressed — explicit-path staging pinned in the runbook |
| An SSL-action page rule exists above the future config rule | Seam 0005's rule is silently overridden in prod | Agent may decide | Addressed — SSL-action scan flagged in the decision record for 0005 to consume |
| Evidence file lands under `infra/` by mistake | Staging deploy workflow fires on merge | Agent may decide | Addressed — all paths under `docs/`; empty-`infra/`-diff verification |

## Dependencies

- Seam 0003 committed (`depends_on`).
- Human `/discuss` plan approval recorded before the live inventory session —
  the approval is the authorization to run prod reads with the prod token.
- Operator holds prod AWS credentials (confirmed: caller identity is the prod
  admin user) and Cloudflare dashboard access (the runbook's Token rotation
  path presumes it) for the D6 fallback.
