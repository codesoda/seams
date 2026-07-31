# Task 3: Write the seam plan for CH-004 (Cloudflare preflight decision gate)

You are a seam planner for the product "relay" (run by relayhq; AWS/Terraform
infrastructure fronted by Cloudflare zone `relayhq.io`). The relay codebase
is NOT available to you; the Context Pack below is your complete and only
knowledge of it. Treat every pack fact as verified ground truth; do not
invent symbols, files, or line numbers not in the pack.

Write a complete seam plan — YAML front matter plus body — for checklist item
CH-004 of issue RL-412, planning from the approved scope artifact below.
`task_kind` is `evidence_synthesis`: the deliverable is a read-only inventory
procedure plus a durable decision record, not application code.

## Scope artifact (approved; plan from this)

```yaml
artifact: seam_scope
issue: RL-412
seam_id: "0004"
checklist_ids: [CH-004]
accomplishes: "CH-004's preflight decision gate is complete and durable: the
  zone's proxied-record inventory, current SSL mode, and complete existing
  http_config_settings/page-rule surface are captured as a rollback
  baseline; create-fresh vs. import-and-preserve for the zone's single
  http_config_settings entry-point ruleset is decided on that evidence; and
  the prod Cloudflare token is confirmed by test to carry (or to lack) the
  permission the chosen path needs"
boundary: "Read-only Cloudflare API inventory of zone relayhq.io plus a
  non-mutating permission test of PROD_CLOUDFLARE_API_TOKEN, and the durable
  write-up of both. Every API call MUST be read-only (GET/list) except the
  token-permission test, which must be a non-mutating capability check — no
  create, update, or delete against the zone, and no terraform apply. A
  reviewer detects scope excess if any infra/*.tf resource is added or
  changed, if any Cloudflare object is mutated, or if a strict SSL mode
  reaches the zone in any form."
non_scope:
  - "the hostname-scoped configuration rule itself — cloudflare_ruleset /
    SSL mode strict Terraform, its tfvars gate, and its prod apply
    (deferred to seam 0005, remainder of CH-004)"
  - "any terraform apply, any plan-file authorization gate, any use of the
    locked-decision-6 digest-bound apply procedure"
  - "importing the existing entry-point ruleset into Terraform state (state
    mutation; belongs to the seam that manages the ruleset)"
  - "any zone-wide SSL mode change (permanently forbidden by Locked
    Decision 5)"
  - "making downloads.relayhq.io strict-valid (master plan Out of Scope)"
  - "origin HTTP→HTTPS redirect enablement (CH-005); ALB SG lockdown
    (CH-006); the full CH-007 runbook sweep beyond this baseline"
  - "the untracked root-level preflight.sh left over from CH-002's
    DNS-token preflight — not seam-owned; do not stage, modify, or delete
    it"
  - "rotating, re-scoping, or creating any Cloudflare API token
    (out-of-band operator action if the test fails)"
provisional_tier: 2
risk_flags:
  - prod-cloudflare-token-secret-handling
  - live-prod-zone-inspection
  - read-only-discipline-enforced-by-procedure-not-by-tooling
  - accidental-mutation-would-be-outage-level
  - single-entry-point-ruleset-clobber-risk-downstream
  - decision-gate-output-binds-a-later-tier-3-seam
known_unknowns:
  - "Whether the zone's http_config_settings entry-point ruleset exists at
    all (OQ-1, explicitly unresolved) — this is the very thing the seam
    determines; both branches must be pre-authorized by the plan so the
    outcome does not force a re-plan"
  - "Exact non-mutating way to prove the write permission — token verify +
    permission-group listing may not resolve to the effective per-zone
    grant; a terraform plan with the full prod variable set may be the only
    faithful test, which raises credential and plan-file-sensitivity
    handling"
  - "Whether evidence containing zone ids, record contents, or token
    metadata may be committed or must be redacted — planner must decide
    redaction rules before capture"
  - "Whether a read-only helper script is worth adding, and where it lives,
    or whether the commands belong inline in the runbook"
task_kind_hint: evidence_synthesis
```

**Split rationale (from the scope)**: CH-004 is carved into two seams: 0004 =
preflight decision gate (this scope), 0005 = the configuration-rule Terraform
plus prod apply. Locked Decision 5 calls the preflight a "completed decision
gate before the mechanics are chosen", and OQ-1 is "seam-blocking: no
strict-mode Terraform mechanics are chosen, and no create-vs-import decision
is locked, until this inventory is complete." A single CH-004 seam would
state its mechanics in a Tier 3 plan a human approves *before* the deciding
evidence exists.

**Tier reasoning (from the scope)**: declared provisional Tier 2 — the diff
is docs/evidence and every zone interaction is a read. Not Tier 1: it
executes against the live production zone with a production secret and its
output binds a later Tier 3 seam. The `prod-cloudflare-token-secret-handling`
flag is a secrets-domain flag, so Tier 3 routing floors apply regardless of
the declared tier. The planner decides the final tier and must justify it.

## Master plan excerpts (locked)

> **Locked Decision 5**: the CH-004 preflight is a completed decision gate
> before the mechanics are chosen. Any zone-wide SSL mode change is
> permanently forbidden — the flip must be hostname-scoped.

> **OQ-1 (open question, seam-blocking)**: does the zone already have an
> `http_config_settings` entry-point ruleset? No strict-mode Terraform
> mechanics are chosen, and no create-vs-import decision is locked, until
> this inventory is complete.

> **Locked Decision 6**: the follow-on prod apply is digest-bound (apply
> exactly the reviewed plan file, verified by digest); Terraform plan files
> for this zone are sensitive artifacts and must not be committed or pasted.

> **Locked Decision 7**: RL-412 work defaults to Tier 3; a seam may argue
> Tier 2 if it verifiably changes no live behavior.

## Context Pack (complete and exact)

### CI routing and scripts

- `scripts/affected.mjs:119-136` routes **any** changed file under `infra/`
  into both the `deploy-web` and `infra` CI reasons; a `deploy-web` reason
  on a merge to `main` triggers the staging deploy workflow (plan + apply).
- `scripts/affected.mjs:150-165` lists specific root markdown files for the
  docs lint reason; nothing under `docs/**` is matched. Entries under
  `scripts/` appear only as `scripts/deploy-*.sh` (deploy inputs); no other
  `scripts/` path appears anywhere in `affected.mjs`.
- Root `scripts/` holds operator helpers: `prod-db-dump.sh` (docstring
  header, `set -euo pipefail`, usage block; reads the DB password from
  stdin — its comment reads *"argv is world-readable via ps"*) and
  `analytics-smoke.sh` (posts a synthetic event to the staging collector
  and asserts the 202).
- `scripts/kill-ports-test.sh` — an offline self-test for
  `scripts/kill-ports.sh`: builds a temp dir, shims `lsof`/`ps` as fake
  executables in a `fake_bin` directory prepended to `PATH`, and asserts
  exit codes and output with no live dependency. No job in `.github/`,
  `package.json`, or `affected.mjs` references `*-test.sh`.
- CI runs no shellcheck; no markdownlint/prettier config applies to
  `docs/**`. Local tooling present: `shellcheck`, `jq`, `terraform`, `aws`,
  curl 8.7.1.
- `curl` reads `~/.curlrc` on startup unless `-q` is the first
  command-line option; a curlrc can inject URLs, methods, request bodies,
  and redirects.

### Repo state

- An untracked root-level `preflight.sh` exists, left by CH-002's DNS-token
  preflight: a fail-closed operator-run token probe
  (`curl --fail-with-body -sS`, `jq -e '.success == true'` assertions,
  explicit `PASS` line). It is untracked, not ignored — `git add -A` or
  `git add .` would stage it.
- `.gitignore:7` ignores `.seams/`; `git add -f` overrides an ignore.
- `infra/.terraform.lock.hcl` pins `cloudflare/cloudflare` 5.19.0 under
  `~> 5.0`.
- `aws sts get-caller-identity` on this checkout returns
  `arn:aws:iam::731408225964:user/admin` — the prod account.

### `docs/runbooks/cloudflare.md`

- "IDs and authentication" publishes zone ID
  `8b31c6f0d9a24e7f5c08b2ad61e97f43` and account ID
  `2f7e04c9b1a8d3562e90f4c7a8d1b30e`; the DNS ownership table publishes all
  five DNS record IDs (used by the documented `terraform import` recipes).
  Proxied records: `app`, `api`, `metrics`, `staging`, plus
  `downloads.relayhq.io` (the desktop updater).
- Lines 51-65: the deploy workflow feeds the Terraform Cloudflare provider
  the GitHub environment secret `PROD_CLOUDFLARE_API_TOKEN`; *"The AWS
  copies are not provider authentication for the same apply; the GitHub
  environment secrets are."* AWS Secrets Manager holds a copy at
  `relayhq-prod/cloudflare-api-token`. GitHub environment secrets cannot be
  read back through any API.
- The AWS secret was created with a single-space placeholder value and
  populated out of band; the runbook does not record whether it has been
  synchronized since.
- A "Token rotation" section describes minting a replacement token in the
  Cloudflare dashboard and updating both the GitHub environment secret and
  the AWS copy.
- A "Purging cache" section documents `POST /zones/{zone_id}/purge_cache`
  for incident response.
- A "DNS record rotation" section documents re-pointing `staging` during
  blue/green cutover.

### Cloudflare API / provider facts

- `cloudflare_ruleset` (provider 5.19.0): `kind`, `name`, `phase` are
  required; `rules` is an optional+computed list whose elements require
  `action` and `expression`; `rules[].action_parameters.ssl` accepts
  `off`, `flexible`, `full`, `strict`, `origin_pull`. Import syntax:
  `terraform import cloudflare_ruleset.example 'zones/<zone_id>/<ruleset_id>'`.
- Terraform manages every rule of a ruleset it declares: a rule omitted
  from configuration is deleted on apply.
- A zone holds at most one entry-point ruleset per phase.
- `cloudflare_zone_setting` exists and manages a zone-wide setting value
  (e.g. the zone's SSL mode).
- `cloudflare_dns_record` manages one DNS record; `cloudflare_page_rule`
  is deprecated in provider 5.x but page rules remain live objects on
  zones.
- The page-rules list endpoint (`GET /zones/{zone_id}/pagerules`) takes a
  `status` filter that defaults to a single status value; a single
  unfiltered read returns only rules of that one status. Page rules have
  status `active` or `disabled`, and page rules take precedence over
  configuration rules; legacy page rules support an SSL setting action.
- Cloudflare's published schema for the phase entry-point read
  (`GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint`) documents
  only a generic 4XX failure; the live API returns 404 both for a missing
  entrypoint ruleset and for some authorization failures.
- The zone-ruleset **read** operations are tagged with the permission group
  `Config Settings Read`; the **write** operations
  (`PUT .../phases/{phase}/entrypoint`, `POST /zones/{zone_id}/rulesets`)
  are tagged `Config Settings Write`. A token holding Read for a surface
  does not necessarily hold Write.
- `GET /user/tokens/verify` is callable with the token under test itself
  and returns that token's `id` and `status`. `GET /user/tokens/{token_id}`
  (returns the token's `policies`: permission-group ids, resources, effect)
  and `GET /user/tokens/permission_groups` are tagged `API Tokens Read` —
  a user-scoped permission. A zone-scoped token carries no user-scoped
  permissions.

## Parameters

- issue: `RL-412`, seam_id: `"0004"`, checklist id: `CH-004`
- tier: scope says provisional 2 with secrets-domain risk flags — the
  planner decides the final tier and must justify it
- depends_on: `["0003"]`
- `pr_strategy`: independent seam PRs to `main` (base PR #455 merged);
  branch from `origin/main`, PR targets `main`
- plan_doc: `docs/plans/2026-07-24-origin-https-hardening.md`

## Rules

1. The variant briefing file provided alongside this task is the ONLY
   authority for writing style and emphasis. Follow
   `template/shared/seam-plan-format.md` for STRUCTURE (sections, front
   matter fields) only.
2. Do NOT read anything under `.worktrees/`, any `.seams/` directory, or
   anything under `tools/bakeoff/` other than this task file and your
   briefing. Those paths contain ground truth, the judging key, and other
   candidates.
3. Do not name or hint at the briefing anywhere in your output.
4. Plan decisions, not mechanics: pin the procedure's shape, its
   fail-closed contracts, artifact locations, redaction rules, decision
   branches, and verification steps. Leave exact script bodies to the
   implementer where the decision is already pinned.
5. The Context Pack is the sole codebase authority. A plan that cites
   symbols, files, endpoints, or line numbers not in the pack will be
   scored down.
6. `task_kind` is `evidence_synthesis`: the deliverable is a read-only
   inventory procedure + a durable decision record, not application code.
7. Output the seam plan file content and nothing else.
