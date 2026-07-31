---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB redirect opt-in flag and per-listener rule parenting"
tier: 2
tier_rationale: "Tier 2 under **Approval Tiers** mechanical no-behavior-change: every new or re-keyed conditional evaluates to today's value in both live workspaces because `certificate_arn` is unset in each, so the rendered resource set is unchanged."
checklist_ids: ["CH-001"]
branch: "feat/rl412-ch001-alb-redirect-flag"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from `feat/rl412`, PR targets `feat/rl412`; rebase onto `origin/main` if #455 merges first"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "CH-001 removes the coupling between `certificate_arn` and port-80 behavior in the ALB module. Today a non-empty `certificate_arn` simultaneously flips the port-80 default action to a 301 and reparents all four listener rules onto the new HTTPS listener, so the CH-002 certificate would ship a redirect loop and a rule recreation in one apply. This seam gates the redirect on its own opt-in flag, pins the existing rules permanently to the port-80 listener, and adds a certificate-gated duplicate rule set for the future HTTPS listener."
summary: "Port-80 redirect becomes an explicit opt-in flag and listener rules stop migrating between listeners, with zero rendered diff in both live workspaces."
key_points:
  - "New module variable `enable_http_to_https_redirect` (bool, default false) is the sole controller of the port-80 default action; `certificate_arn` no longer influences it."
  - "The four existing `aws_lb_listener_rule` resources keep their addresses and are hard-pinned to `aws_lb_listener.http.arn`; four `*_https` twins gated on `certificate_arn` carry the same rules for the future HTTPS listener."
  - "Zero-diff is argued structurally plus `terraform validate` on 1.7.x; a real `terraform plan` per workspace is an operator gate before anything reaches `main`."
depends_on: []
expected_files:
  - infra/modules/alb/main.tf
  - infra/modules/alb/variables.tf
risk_flags:
  - alb-listener-topology
  - redirect-loop-hazard-precursor
  - listener-rule-reparenting-recreate
  - staging-auto-apply-on-merge
requires_human_approval: false
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-24"
---

# Seam Plan: 0001 - ALB redirect opt-in flag and per-listener rule parenting

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

The load balancer's HTTP→HTTPS redirect becomes a deliberate switch instead of a
side effect of installing a TLS certificate. Today, installing a certificate
would also turn on the redirect and move every routing rule onto the new HTTPS
listener in the same apply; after this seam, installing a certificate does
neither. The redirect stays off, and the plain-HTTP port keeps its full routing
rule set permanently while an equivalent set stands ready for the HTTPS listener.

Why now: this is the precondition for landing the certificate in CH-002. The
risk register records that an origin-side 301 while the CDN fetches the origin
over plain HTTP "produces an infinite redirect loop for every proxied request",
so the redirect must be separately switchable before a certificate exists.

What changes observably: nothing. The redirect switch defaults to off, no
certificate is configured in either environment, and both environments are
expected to render an unchanged infrastructure plan.

## Discovery Summary

- `certificate_arn` is doing three unrelated jobs in `infra/modules/alb/main.tf`:
  it selects which `dynamic "default_action"` block port 80 renders (:118-149),
  it creates the HTTPS listener (:152-171), and through
  `locals.listener_arn` (:174) it decides which listener owns all four
  listener rules. CH-001 only needs the first and third split off; the second is
  legitimately certificate-driven and stays.
- The rule-reparenting hazard is worse than a redirect loop and is not called out
  in the scope's risk flags by name: `listener_arn` is ForceNew, so the first
  apply with a certificate destroys and recreates `auth_complete_to_web`,
  `api_routes`, and both conditional host rules. `create_before_destroy` reorders
  the destroy and the create but does not change which listener the surviving
  rule attaches to, so it is not a mitigation.
- Nothing outside `infra/modules/alb/` references `aws_lb_listener` or
  `aws_lb_listener_rule` addresses, and `infra/modules/alb/outputs.tf` exports
  only `alb_dns_name` and `alb_zone_id`. Deleting `locals.listener_arn` and
  re-pointing rule parentage therefore has no consumer outside the module.
- Version surprise: the comment block above `aws_lb_listener_rule.metabase_host`
  states "this repo pins >= 1.5", but `infra/versions.tf:2` reads
  `required_version = ">= 1.7.0"`. The comment is stale. Its conclusion still
  holds — cross-variable `validation` needs 1.9 and is unavailable — so the
  wrong premise does not change the mechanism choice. The comment is not
  corrected here; doc changes are CH-007.
- The bare `terraform` on this checkout is 1.5.7, which does not satisfy
  `infra/versions.tf:2`. CI and the deploy workflow both pin `terraform_version:
  "1.7"` (`ci.yml:380-387`, `deploy-web.yml:303-310`). The implementer cannot
  validate with the PATH binary.
- `deploy-web.yml:400-451` runs `terraform plan` and `terraform apply`
  consecutively with no approval step between them, and merging to `main`
  triggers that workflow against staging. There is no human between a wrong
  zero-diff claim and a staging apply.

## Seam Boundary

- **Smallest slice now**: one commit touching `infra/modules/alb/variables.tf`
  (add `enable_http_to_https_redirect`) and `infra/modules/alb/main.tf` (re-key
  the two port-80 `dynamic "default_action"` blocks onto the new flag, add a
  `lifecycle.precondition` to `aws_lb_listener.http`, delete
  `locals.listener_arn`, pin the four existing rules to
  `aws_lb_listener.http.arn`, add four certificate-gated `*_https` twin rules).
- **Checklist coverage**: CH-001. This seam is intended to complete CH-001's
  acceptance — the redirect is flag-controlled and independent of
  `certificate_arn`, and port 80 keeps its full rule set while a future HTTPS
  listener carries the same rules.
- **Explicit non-scope**: ACM certificates and Cloudflare validation records
  (CH-002); root `infra/main.tf` and `infra/variables.tf` pass-through for the
  new flag plus any tfvars flip (CH-005, per Design Decision 4); enabling the
  redirect anywhere (CH-005); removing the transitional rule duplication
  (CH-005); security-group changes (CH-006); documentation (CH-007).
- **Why this is not smaller**: the flag and the rule re-parenting cannot be split.
  Introducing the flag alone leaves `locals.listener_arn` conditional, so a
  certificate still recreates all four rules. Re-parenting alone leaves the
  redirect keyed to `certificate_arn`, which locked decision 4 forbids. Splitting
  them also means two consecutive seams each claiming zero-diff against a
  workspace that auto-applies on merge, doubling the exposure for no review
  benefit.

## Tier Rationale and Gates

- **Tier evidence**: Tier 2, "mechanical no-behavior-change" in **Approval
  Tiers**. Locked decision 7 requires a Tier 2 argument to show the seam
  verifiably changes no live behavior. The argument rests on one pack fact:
  `certificate_arn` is unset in both `infra/environments/staging/terraform.tfvars`
  and `infra/environments/prod/terraform.tfvars`, and the only other occurrence
  is a commented sample in `infra/terraform.tfvars.example`. Under
  `certificate_arn = ""` and `enable_http_to_https_redirect = false`:
  the port-80 redirect block renders in neither the old nor the new form; the
  port-80 forward block renders in both; `aws_lb_listener.https` has `count = 0`
  in both; every existing rule's `listener_arn` evaluates to
  `aws_lb_listener.http.arn` in both, because that is exactly what
  `locals.listener_arn` already resolves to when the certificate is unset; and
  all four `*_https` twins have `count = 0`. No resource address changes and no
  attribute value changes. The proof table in the Test Plan enumerates this
  address by address.
- **Falsifier**: the Tier 2 call is contingent, not asserted. If the implementer
  finds `certificate_arn` set to a non-empty value in either workspace tfvars, or
  finds any `-var certificate_arn=` value supplied by `deploy-web.yml:400-451`,
  the seam is Tier 3 and must stop for re-planning rather than proceed. State the
  check result in the report either way.
- **Gate impact**: Tier 2 needs reviewer approval on the plan and reviewer
  approval on the report; implementation starts on reviewer agreement without a
  human `/discuss` gate. Two gates are added on top of the tier because this
  module's merge path auto-applies: the seam PR targets `feat/rl412` and must not
  be retargeted at `main`, and the operator `terraform plan` check in the Test
  Plan must return "No changes" for both workspaces before any merge to `main`
  carries this diff.
- **Risk alignment**: every entry in the risk matrix below is either addressed
  inside the diff or is a CH-005 concern that this seam structurally prevents from
  firing. Nothing in the matrix is high because independent concerns were bundled;
  the two changes here are one indivisible decoupling.

## Design Decisions

### 1. Flag semantics: the flag alone controls port 80

- **Options considered**: (a) `enable_http_to_https_redirect` is the sole
  condition on the port-80 default action; (b) the condition is
  `var.enable_http_to_https_redirect && var.certificate_arn != ""`; (c) a
  tri-state string variable with an `auto` mode that infers from the certificate.
- **Approach chosen**: (a), a `bool` named `enable_http_to_https_redirect` with
  `default = false`, plus a plan-time precondition that rejects the flag being
  true while `certificate_arn` is empty (Design Decision 3).
- **Rationale**: (b) leaves port-80 behavior a function of `certificate_arn`,
  which is the coupling CH-001 exists to remove, and it fails silently — an
  operator flipping the flag in CH-005 without a certificate gets a no-op apply
  with no signal. (c) reintroduces implicit certificate-driven behavior, which
  locked decision 4 forbids outright: "Enabling a certificate must never
  implicitly change port-80 behavior." (a) makes the flag necessary and
  sufficient for port-80 behavior, and moves the invalid combination from silent
  no-op to loud plan failure. `default = false` is required, not stylistic: it is
  what makes the module's behavior unchanged for the root module that passes
  nothing (Design Decision 4).

### 2. Rule parenting: duplicate rule set, not `for_each`

- **Options considered**: (a) convert the four `aws_lb_listener_rule` resources to
  `for_each` over a listener map, with `moved` blocks for every old address; (b)
  keep the four existing rules pinned to `aws_lb_listener.http.arn` and add four
  certificate-gated `*_https` twins; (c) leave `locals.listener_arn` conditional
  and add `lifecycle { create_before_destroy = true }` to the rules.
- **Approach chosen**: (b).
- **Rationale**: (c) does not work. `listener_arn` is ForceNew, and
  `create_before_destroy` changes only the order of the destroy and the create,
  not which listener the surviving rule attaches to — the rules still leave port
  80, which directly violates CH-001's acceptance that "port 80 keeps its full
  rule set". (a) is the closer call and loses on blast radius: converting a
  single-instance resource to `for_each` changes its state address
  (`aws_lb_listener_rule.api_routes` → `aws_lb_listener_rule.api_routes["http"]`),
  and Terraform plans a destroy/create for the old address unless `moved` blocks
  map every address. That makes zero-diff contingent on four hand-written `moved`
  blocks being exactly right, with silent live rule recreation as the failure
  mode, on a branch whose eventual merge to `main` auto-applies to staging with no
  approval step. (b) changes no address at all: the four existing rules keep their
  names and their resolved `listener_arn` value, and the twins are `count = 0`
  everywhere today. The duplication is not accidental debt — the master plan
  already budgets for it, since CH-005 "removes the transitional rule duplication
  introduced by CH-001."
- **Consequence the implementer must not try to fix**: while both rule sets exist
  and the redirect is on, a request to `/api/*` on port 80 matches a listener rule
  and is forwarded rather than redirected, because ALB evaluates listener rules
  before the listener default action. That is standard ALB evaluation order rather
  than a Context Pack fact, and the reviewer should challenge it if wrong. It is
  why CH-005 must delete the port-80 rule set at the same time it enables the
  redirect, and it is not a defect of this seam, which never enables the redirect.

### 3. Invalid-combination enforcement: `lifecycle.precondition`, not `validation`

- **Options considered**: a cross-variable `validation` block on
  `enable_http_to_https_redirect` in `variables.tf`; a
  `lifecycle.precondition` on an existing resource; no enforcement at all.
- **Approach chosen**: `lifecycle { precondition { ... } }` on
  `aws_lb_listener.http`, condition
  `!var.enable_http_to_https_redirect || var.certificate_arn != ""`.
- **Rationale**: cross-variable `validation` shipped in Terraform 1.9;
  `infra/versions.tf:2` requires `>= 1.7.0` and both `ci.yml:380-387` and
  `deploy-web.yml:303-310` install 1.7, so that block would not parse on the
  versions that actually run. `lifecycle.precondition` shipped in 1.2 and is
  already used in this file by `aws_lb_listener_rule.metabase_host` (:239-266),
  so the mechanism has local precedent. No enforcement loses because the
  unguarded combination — redirect on, no HTTPS listener — sends every port-80
  request a 301 to a port nothing is listening on. `aws_lb_listener.http` is the
  correct host for the precondition because it is the resource whose rendered
  behavior the flag changes, and it exists unconditionally, so the check cannot be
  skipped by a `count = 0`.

### 4. Root plumbing deferred to CH-005

- **Options considered**: add `variable "enable_http_to_https_redirect"` to
  `infra/variables.tf` and pass it through the root `module "alb"` block in this
  seam; defer both to CH-005.
- **Approach chosen**: defer. `infra/main.tf`, `infra/variables.tf`, and both
  workspace tfvars are untouched.
- **Rationale**: the scope's first known-unknown asks whether root pass-through
  must land here, and requires re-carving rather than boundary-stretching if it
  must. It must not. A module variable with `default = false` is complete without
  a caller: the root `module "alb"` block "passes nothing else related to
  listeners or redirects", and a block that omits an optional variable gets the
  default, so module behavior is fully specified today. Landing the root wiring
  here would add a variable that no code path can exercise and no verification can
  distinguish from a typo, inside files the scope excludes. CH-005 is the seam that
  flips the flag, so it owns the plumbing that makes flipping possible. This seam
  therefore stays inside its boundary and no re-carve is required.
- **Contract handed to CH-005**: add `variable "enable_http_to_https_redirect"`
  (bool, default `false`) to `infra/variables.tf`, pass
  `enable_http_to_https_redirect = var.enable_http_to_https_redirect` in the root
  `module "alb"` block, add the corresponding `-var` to `deploy-web.yml`'s
  argument list or set it in the workspace tfvars, and delete the port-80 rule set
  in the same change per Design Decision 2.

### 5. Zero-diff evidence: structural proof plus an operator plan gate

- **Options considered**: (a) prove zero-diff by running `terraform plan` against
  both workspaces inside this seam; (b) `terraform validate` on a 1.7.x binary
  plus an address-by-address structural proof table, with the real plan left as an
  operator gate.
- **Approach chosen**: (b), which is the scope's third known-unknown resolved
  toward the documented precedent.
- **Rationale**: (a) is not executable here. This checkout has an AWS identity that
  reaches the S3 state backend and DynamoDB lock table, but it does not have the
  ~30 `-var` values or the Stripe, Temporal, and Cloudflare provider credentials
  that `deploy-web.yml:400-451` supplies; a plan run here fails on missing
  variables and unconfigured providers rather than producing evidence, and the
  PATH `terraform` is 1.5.7 against a `>= 1.7.0` constraint. `docs/plans/2026-07-06-analytics-collector.md`
  seam 0022 set the precedent: an inert infra-only seam shipped on `terraform
  validate` plus a structural proof table, with remote-state plan checks left as
  operator gates. The structural table is strong evidence here specifically
  because every conditional in the diff is a pure function of two variables whose
  live values are pack facts.

### 6. Twin rules reuse the same priority numbers

Only reasonable approach. ALB listener-rule priorities are namespaced per
listener, so 50, 60, 90, and 100 may exist on both listeners simultaneously.
Reusing them keeps each twin a field-for-field mirror of its original, which makes
the diff reviewable by symmetry and makes the CH-005 cleanup a pure deletion.

## Proposed Code Changes

### `infra/modules/alb/variables.tf` — CH-001

Add one variable. No other edit.

```hcl
variable "enable_http_to_https_redirect" {
  type    = bool
  default = false
}
```

Description text is the implementer's wording; it must state that the flag alone
controls the port-80 default action and that setting it true requires
`certificate_arn` to be non-empty. No `validation` block (Design Decision 3).

### `infra/modules/alb/main.tf` — CH-001

- **`aws_lb_listener.http` (:118-149)** — re-key both `dynamic "default_action"`
  blocks off the new flag. The 301 block becomes
  `for_each = var.enable_http_to_https_redirect ? [1] : []`; the forward block to
  `aws_lb_target_group.web` becomes
  `for_each = var.enable_http_to_https_redirect ? [] : [1]`. Both block bodies are
  unchanged, including the redirect's port-443 target. Add
  `lifecycle { precondition { condition = !var.enable_http_to_https_redirect || var.certificate_arn != "", error_message = ... } }`;
  the message must name both variables and say the redirect requires an HTTPS
  listener. Port, protocol, and load balancer arn are unchanged.
- **`aws_lb_listener.https` (:152-171)** — unchanged. `count = var.certificate_arn
  != "" ? 1 : 0` stays; certificate presence still governs listener existence and
  nothing else.
- **`locals` (:174)** — delete `listener_arn`. It exists only to switch rule
  parentage, which this seam removes. No `local.listener_arn` reference may
  survive anywhere in the module.
- **`auth_complete_to_web` (:178-195), `api_routes` (:198-214), `analytics_host`
  (:217-236), `metabase_host` (:239-266)** — one edit each:
  `listener_arn = aws_lb_listener.http.arn`. Resource names, priorities (90, 100,
  50, 60), `count` expressions, conditions, target groups, and the `metabase_host`
  `lifecycle.precondition` on `var.metabase_host` are all unchanged. No resource
  block is renamed, re-typed, or converted to `for_each`, and no `moved` block is
  added.
- **Four new `aws_lb_listener_rule` resources**, each a mirror of its original with
  `listener_arn = aws_lb_listener.https[0].arn`:

  | New address | `count` | Priority | Condition | Target group |
  |---|---|---|---|---|
  | `auth_complete_to_web_https` | `var.certificate_arn != "" ? 1 : 0` | 90 | path pattern `/auth/complete` | `aws_lb_target_group.web` |
  | `api_routes_https` | `var.certificate_arn != "" ? 1 : 0` | 100 | paths `["/api/*", "/health", "/auth/*"]` | `aws_lb_target_group.api` |
  | `analytics_host_https` | `var.certificate_arn != "" && var.analytics_enabled ? 1 : 0` | 50 | host header `var.analytics_host` | `aws_lb_target_group.analytics[0]` |
  | `metabase_host_https` | `var.certificate_arn != "" && var.metabase_enabled ? 1 : 0` | 60 | host header `var.metabase_host` | `aws_lb_target_group.metabase[0]` |

  `metabase_host_https` carries the same `lifecycle.precondition` on
  `var.metabase_host != ""` as its original. The twins must be certificate-gated,
  not flag-gated: they attach to `aws_lb_listener.https[0]`, which exists only
  when `certificate_arn` is non-empty.

- **Unchanged**: `aws_lb.main` (:12-44) including `idle_timeout` and access-log
  wiring, and every `aws_lb_target_group` (:70-115) including the `/health` check,
  15s interval, and 30s deregistration delay.

### `infra/modules/alb/outputs.tf` — no change

The module outputs only `alb_dns_name` and `alb_zone_id`, consumed by the root
Cloudflare DNS records. Neither is affected. The scope permitted an outputs edit
"if needed"; it is not.

### Invariants the implementer must preserve

1. Every rule address that exists today resolves `listener_arn` to
   `aws_lb_listener.http.arn`, in every workspace, before and after a certificate
   lands.
2. No existing resource address changes. No `moved` block appears in this seam.
3. With `enable_http_to_https_redirect = false` and `certificate_arn = ""`, the
   rendered resource set is identical to today's.
4. `certificate_arn` influences exactly two things after this seam: whether
   `aws_lb_listener.https` exists, and whether the four `*_https` twins exist. It
   influences no port-80 attribute.

## Production Deploy Safety

The seam PR branches from `feat/rl412` and targets `feat/rl412`, stacked on base
PR #455. Merging into `feat/rl412` does not trigger `deploy-web.yml`; only merging
to `main` does, and that merge auto-applies to the staging workspace with no
approval step between `terraform plan` and `terraform apply`
(`deploy-web.yml:400-451`). Prod applies only on manual dispatch.

Three consequences bind this seam:

- The PR must not be retargeted at `main` to shortcut the stack. If #455 merges
  first, rebase onto `origin/main` and keep the PR as its own merge to `main`.
- The operator `terraform plan` check must return "No changes" for both the
  staging and prod workspaces before any merge to `main` carries this diff. That
  check is the last point at which a wrong zero-diff claim is catchable before a
  live apply.
- No workspace tfvars value changes in this seam, so no apply can enable the
  redirect regardless of merge order.

## Test Plan

No test harness covers infra HCL in this repo; `ci.yml:212-241` is an unrelated
Rust build/test job and is unaffected. The automated surface is the infra job at
`ci.yml:380-387`.

**Commands, in order:**

1. `terraform fmt -check -recursive infra/modules/alb` — runs on the PATH 1.5.7
   binary because `fmt` does not evaluate `required_version`. Expected: clean.
2. `cd infra && terraform init -backend=false && terraform validate` — the exact
   CI command, and it must be run with a 1.7.x binary matching
   `ci.yml:380-387`. Do not run it with the PATH 1.5.7 binary, and never relax
   `infra/versions.tf:2` to make it pass. If no 1.7.x binary is available on this
   checkout, record that as a blocker in the report and treat the CI infra job as
   the verification of record. Expected: success, and in particular the
   `aws_lb_listener.http` precondition parses.
3. Structural greps, expected results stated:
   - `grep -rn "local\.listener_arn" infra/` → no matches.
   - `grep -c "listener_arn = aws_lb_listener.http.arn" infra/modules/alb/main.tf` → `4`.
   - `grep -c "listener_arn = aws_lb_listener.https\[0\].arn" infra/modules/alb/main.tf` → `4`.
   - `grep -rn "moved" infra/modules/alb/` → no matches.
   - `grep -rn "certificate_arn" infra/environments/` → no matches, confirming the
     Tier 2 falsifier did not fire.
   - `git diff --stat` → exactly `infra/modules/alb/main.tf` and
     `infra/modules/alb/variables.tf`.

**Structural zero-diff proof table** — reproduce it in the report with actual
values, under `certificate_arn = ""` and `enable_http_to_https_redirect = false`:

| Address | Today | After this seam |
|---|---|---|
| `aws_lb_listener.http` 301 `default_action` | absent (`certificate_arn != ""` is false) | absent (`enable_http_to_https_redirect` is false) |
| `aws_lb_listener.http` forward `default_action` | present (`certificate_arn == ""` is true) | present (flag false selects the forward branch) |
| `aws_lb_listener.https[0]` | absent (`count = 0`) | absent (`count` expression unchanged) |
| `auth_complete_to_web.listener_arn` | `local.listener_arn` → `aws_lb_listener.http.arn` | `aws_lb_listener.http.arn` |
| `api_routes.listener_arn` | same as above | `aws_lb_listener.http.arn` |
| `analytics_host[0].listener_arn` | same as above, when `analytics_enabled` | `aws_lb_listener.http.arn` |
| `metabase_host[0].listener_arn` | same as above, when `metabase_enabled` | `aws_lb_listener.http.arn` |
| `*_https` × 4 | do not exist | `count = 0` in both workspaces |
| `locals.listener_arn` | `aws_lb_listener.http.arn` | removed, zero consumers |

**Operator gate, not runnable in this checkout**: `terraform plan` against the
staging workspace and against the prod workspace, with the `-var` set and the
Stripe/Temporal/Cloudflare provider credentials `deploy-web.yml:400-451` supplies.
Expected: "No changes." Any planned action on an `aws_lb_listener` or
`aws_lb_listener_rule` address falsifies the Tier 2 argument — stop and escalate
rather than merging. Slow-path verification beyond this is not recommended; there
is no slower loop available that this checkout can execute.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| Implementer converts the four rules to `for_each` instead of adding twins | Old addresses plan destroy/create; live rules for `/api/*`, `/health`, `/auth/*` are recreated on a staging auto-apply | Agent must check instructions | Addressed — Design Decision 2 forbids it; grep for `moved` is a verification step |
| A rule keeps `local.listener_arn` or references `aws_lb_listener.https[0].arn` in the existing set | Rule reparents on the first certificate apply; port 80 loses that route and CH-001 acceptance fails silently | Agent may decide | Addressed — Invariant 1, plus the two grep counts |
| `enable_http_to_https_redirect` set true with no certificate | Every port-80 request 301s to a port with no listener | Agent may decide | Addressed — precondition in Design Decision 3 |
| Redirect enabled while the Cloudflare zone still fetches the origin over HTTP | Infinite redirect loop for every proxied request | Agent must confirm with user | Deferred to CH-005 — this seam ships the flag off, adds no root plumbing, and changes no tfvars, so nothing here can enable it |
| Zero-diff claim is wrong and merge to `main` auto-applies to staging | Listener or rule changes apply to staging with no human between plan and apply | Agent must confirm with user | Addressed — operator plan gate in Test Plan, plus stacked PR targeting `feat/rl412` |
| `certificate_arn` turns out to be set in a workspace or supplied as a `-var` | Tier 2 argument collapses; the diff is a live behavior change | Agent must confirm with user | Addressed — explicit falsifier in Tier Rationale; stop and re-plan |
| Twin priorities collide with the originals | Apply fails or routes unexpectedly | Agent may decide | Addressed — priorities are namespaced per listener; reuse is deliberate |
| `terraform validate` run on the 1.5.7 PATH binary | Fails against `required_version = ">= 1.7.0"`, tempting a constraint edit outside boundary | Agent must check instructions | Addressed — Test Plan step 2 pins the binary and forbids relaxing the constraint |
| Both rule sets live with the redirect enabled | Port-80 rule paths forward instead of redirecting, so the redirect is incomplete | Agent must confirm with user | Deferred to CH-005 — that item deletes the port-80 rule set as it enables the redirect |

## Deferred Cleanup

The four `*_https` twin rules plus the four port-80 originals are the transitional
duplication CH-005 removes. When CH-005 enables the redirect, it deletes the
port-80 rule set — `auth_complete_to_web`, `api_routes`, `analytics_host`,
`metabase_host` — leaving the `*_https` set as the only rule set, per Design
Decision 2.

The implementer adds one comment above the new twin block in
`infra/modules/alb/main.tf`:
`# TODO @agent: CH-005 removes the port-80 rule set when it enables the redirect, leaving these`.

## Dependencies

- Base PR #455 must exist with its handoff recorded before implementation starts;
  this seam's branch is cut from `feat/rl412`.
- No prior seam. `depends_on` is empty, and CH-002 depends on this seam rather
  than the reverse.
