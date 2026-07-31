---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "Decouple ALB port-80 redirect from certificate_arn; give each listener its own rule set"
tier: 2
tier_rationale: "Tier 2 under **Approval Tiers** 'mechanical no-behavior-change': every rendered attribute is unchanged under the live input set (certificate_arn unset in both workspaces, new flag defaults false)."
checklist_ids: ["CH-001"]
branch: "feat/rl412-ch-001-alb-redirect-flag"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from feat/rl412, PR targets feat/rl412; rebase onto origin/main if #455 merges first"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "The ALB module currently derives three separate behaviors from one input: whether port 80 redirects, whether a 443 listener exists, and which listener owns all four listener rules. That coupling means the first certificate to land would silently turn on an origin-side 301 while the Cloudflare zone still fetches over HTTP, and would simultaneously reparent every listener rule off port 80 — a ForceNew destroy/create. This seam splits the redirect onto its own opt-in flag and gives each listener its own rules, so no later seam can enable the redirect by accident."
summary: "Adds an opt-in redirect flag to the ALB module and duplicates the four listener rules onto a future HTTPS listener, leaving today's rendered configuration byte-identical."
key_points:
  - "Redirect gating moves from `var.certificate_arn != \"\"` to a new module-only bool `http_to_https_redirect_enabled`, default false."
  - "`local.listener_arn` is deleted; the four existing rules pin to `aws_lb_listener.http.arn` and four `count`-gated `_https` twins are added, so nothing reparents when a cert lands."
  - "Zero-diff is argued structurally and checked with `terraform validate` on 1.7.x; a rendered live plan is impossible in this checkout and is handed to an operator gate."
depends_on: []
expected_files:
  - infra/modules/alb/main.tf
  - infra/modules/alb/variables.tf
risk_flags: [alb-listener-topology, redirect-loop-hazard-precursor, listener-rule-reparenting-recreate, staging-auto-apply-on-merge]
requires_human_approval: false
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-31"
---

# Seam Plan: 0001 - Decouple ALB port-80 redirect from certificate_arn

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Turning on HTTPS at the load balancer and turning on the HTTP→HTTPS redirect
become two separate switches instead of one. Today they are the same switch, so
the first certificate that lands would also start redirecting plain-HTTP
traffic — and because the CDN in front of these hosts still fetches the origin
over plain HTTP, that redirect would loop forever on every proxied request.
This seam also gives the port-80 listener permanent ownership of its routing
rules, so a future HTTPS listener gets its own copies instead of stealing them.
Nothing observable changes when this ships: the redirect switch defaults to off
and no environment has a certificate configured, so the load balancer behaves
exactly as it does now. It unblocks CH-002 (certificates) by making a
certificate safe to land, and leaves CH-005 as the deliberate, human-gated
moment the redirect actually turns on.

## Discovery Summary

`var.certificate_arn` currently drives three independent behaviors from one
value. It selects which `dynamic "default_action"` block renders on
`aws_lb_listener.http` (main.tf:118-149), it counts `aws_lb_listener.https`
in or out (main.tf:152-171), and through `locals.listener_arn` (main.tf:174) it
decides which listener owns all four `aws_lb_listener_rule` resources
(main.tf:178-266).

The rule-ownership coupling is the sharper hazard of the three. `listener_arn`
on `aws_lb_listener_rule` is ForceNew, so the first non-empty `certificate_arn`
plans a destroy/create for `auth_complete_to_web`, `api_routes`, and whichever
of `analytics_host[0]` / `metabase_host[0]` exist. `create_before_destroy` does
not help — it reorders the destroy and the create without changing which
listener the survivor attaches to. During that window port 80 has no rules at
all, only its default action.

Two version facts disagree and both matter. The shared comment block above
`metabase_host` states *"Cross-variable `validation` blocks need Terraform >=
1.9; this repo pins >= 1.5"*, while `infra/versions.tf:2` reads
`required_version = ">= 1.7.0"`. Both floors sit below 1.9, so cross-variable
`validation` is unavailable regardless of which is authoritative;
`lifecycle.precondition` (Terraform 1.2) is available and already has in-module
precedent on `metabase_host`.

The bare `terraform` on this checkout's PATH is 1.5.7, below the `>= 1.7.0`
floor in `infra/versions.tf:2`. Any verification run with that binary fails on
`required_version` before it reaches this seam's code.

The blast radius outside the module is empty. No file outside
`infra/modules/alb/` references an `aws_lb_listener` or `aws_lb_listener_rule`
address, and `infra/modules/alb/outputs.tf` exports only `alb_dns_name` and
`alb_zone_id`, consumed by the root Cloudflare DNS records.

`certificate_arn` is unset in both `infra/environments/staging/terraform.tfvars`
and `infra/environments/prod/terraform.tfvars`, and the only other occurrence in
the repo is a commented sample in `infra/terraform.tfvars.example`. It is
therefore not among the ~30 `-var` values `deploy-web.yml:400-451` supplies, and
the root default `""` holds in both live workspaces.

## Seam Boundary

- **Smallest slice now**: in `infra/modules/alb/` only — add
  `variable "http_to_https_redirect_enabled"` (bool, default `false`) to
  `variables.tf`; rekey the two `dynamic "default_action"` blocks on
  `aws_lb_listener.http` from `certificate_arn` to that flag; add a
  `lifecycle.precondition` to `aws_lb_listener.http` refusing the flag without a
  certificate; replace `locals.listener_arn` with
  `locals.https_listener_enabled`; pin the four existing
  `aws_lb_listener_rule` resources to `aws_lb_listener.http.arn`; add four
  `count`-gated `_https` twin rules on `aws_lb_listener.https[0].arn`. One
  commit.
- **Checklist coverage**: CH-001.
- **Explicit non-scope**: ACM certificates and Cloudflare validation records
  (CH-002); root `infra/main.tf` and `infra/variables.tf` pass-through for the
  new flag and any tfvars flip (deferred — see Design Decision 7); actually
  enabling the redirect anywhere (CH-005); removing the transitional rule
  duplication this seam introduces (CH-005); security-group changes (CH-006);
  documentation (CH-007). `infra/modules/alb/outputs.tf` is not touched — see
  Design Decision 6.
- **Why this is not smaller**: the flag and the rule duplication are one
  acceptance criterion, not two. CH-001 requires that "port 80 keeps its full
  rule set while a future HTTPS listener carries the same rules", and shipping
  only the flag would leave `locals.listener_arn` in place — so a certificate
  landing in CH-002 would still reparent and recreate every rule, which is the
  precise hazard CH-001 exists to remove. Both halves also rewrite the same
  contiguous block, main.tf:118-266, so splitting buys a rebase conflict and no
  independent behavior claim.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 2, "mechanical code moves with no
  behavior change". Locked decision 7 defaults RL-412 work to Tier 3 and allows
  Tier 2 only for a seam that verifiably changes no live behavior. The live
  input set is pinned by two pack facts: `certificate_arn` is unset in both
  workspace tfvars and appears nowhere else but a commented sample, and the new
  flag is module-only with default `false` because no root plumbing lands here.
  Under that input set every rendered attribute is unchanged:

  | Address | Renders today | Renders after | Diff |
  |---|---|---|---|
  | `aws_lb_listener.http` `default_action` | forward → `aws_lb_target_group.web` (the `certificate_arn == ""` dynamic block) | forward → `aws_lb_target_group.web` (the flag-false dynamic block) | none |
  | `aws_lb_listener.https` | `count = 0`, no instance | `count = 0`, no instance | none |
  | `locals.listener_arn` | evaluates to `aws_lb_listener.http.arn` | deleted | none — locals hold no state |
  | `aws_lb_listener_rule.auth_complete_to_web` | `listener_arn` = http listener, priority 90 | same, literal reference | none, address unchanged |
  | `aws_lb_listener_rule.api_routes` | `listener_arn` = http listener, priority 100 | same, literal reference | none, address unchanged |
  | `aws_lb_listener_rule.analytics_host[0]` | `listener_arn` = http listener, priority 50 | same, literal reference | none, address unchanged |
  | `aws_lb_listener_rule.metabase_host[0]` | `listener_arn` = http listener, priority 60 | same, literal reference | none, address unchanged |
  | four `*_https` twins | do not exist | `count = 0`, no instances | none |
  | `aws_lb.main`, all `aws_lb_target_group.*` | untouched | untouched | none |

  No resource changes state address, so no `moved` block is required and none is
  written; a `moved` block appearing in the diff means the implementation
  diverged from this plan and must stop.

- **Gate impact**: plan reviewer approval, then implementation starts
  automatically — no `/discuss` human plan gate. Report reviewer approval before
  the commit; the human reviews asynchronously. `requires_human_approval` stays
  `false`.

- **Risk alignment**: the risk matrix below carries no entry whose consequence
  is a change in live rendered configuration. Every entry is either an
  implementation error the structural proof and `terraform validate` catch, or a
  hazard whose first live evaluation belongs to a later checklist item.

- **Escalation rule, binding on the implementer**: the Tier 2 call rests
  entirely on `certificate_arn` being empty in both live workspaces. If the
  implementer finds `certificate_arn` set in either workspace tfvars, or
  supplied as a `-var` in `deploy-web.yml:400-451`, the zero-diff premise is
  false. Stop, do not commit, re-record the seam at Tier 3, and route back to
  plan review.

## Design Decisions

### 1. Rule placement: duplicate the rules per listener

- **Options considered**: (a) duplicate the four rules — keep the existing
  resources permanently on port 80, add four `count`-gated twins on the HTTPS
  listener; (b) convert each rule to `for_each` over a listener key set with
  `moved` blocks mapping every old address; (c) keep `local.listener_arn` but
  switch it on the new flag rather than on `certificate_arn`.
- **Approach chosen**: (a).
- **Rationale**: (c) loses outright — it preserves the ForceNew reparenting
  destroy/create and merely changes which input triggers it, while CH-001 exists
  to remove that hazard, and it cannot satisfy "port 80 keeps its full rule set
  while a future HTTPS listener carries the same rules" because one listener
  always has zero rules. (b) loses on state risk: converting to `for_each`
  rewrites `aws_lb_listener_rule.api_routes` to
  `aws_lb_listener_rule.api_routes["http"]`, and Terraform plans destroy/create
  for every unmapped old address, so the seam's zero-diff claim would then
  depend on four `moved` blocks being individually correct — including the
  `count`-indexed `analytics_host[0]` and `metabase_host[0]` — in a checkout
  where no rendered plan can confirm them. (a) leaves every existing address
  literally unchanged, which is the strongest zero-diff argument available here,
  and the master plan already anticipates it: CH-005 "removes the transitional
  rule duplication introduced by CH-001".

### 2. Placement is unconditional, not flag-controlled

- **Options considered**: (a) each listener permanently owns a rule set, gated
  only on whether that listener exists; (b) the new flag also selects which
  listener holds the rules.
- **Approach chosen**: (a).
- **Rationale**: (b) reintroduces the reparenting recreate under a new name —
  flipping the flag would move `listener_arn` on live rules, which is ForceNew.
  Under (a) the port-80 rules never move for any input, and the HTTPS twins are
  created once, when the HTTPS listener is created. The scope sentence "redirect
  and listener-rule placement are controlled by an explicit opt-in flag,
  independent of certificate_arn presence" is satisfied by removing the implicit
  flip entirely, which is a strictly stronger outcome than making the flip
  explicit.

### 3. Twin gating predicate

- **Options considered**: (a) gate the twins on a second new variable; (b) gate
  them on the same expression that counts `aws_lb_listener.https`.
- **Approach chosen**: (b), expressed once as
  `locals.https_listener_enabled = var.certificate_arn != ""` and referenced by
  the listener's `count` and by all four twins.
- **Rationale**: a twin rule that exists while `aws_lb_listener.https` does not
  would reference `aws_lb_listener.https[0].arn` out of range and fail the plan.
  A single local makes that divergence unrepresentable. (a) adds an input whose
  only correct value is derived from another input, and nothing in CH-001 needs
  the two to differ.

### 4. Redirect guard: `lifecycle.precondition` on `aws_lb_listener.http`

- **Options considered**: (a) a cross-variable `validation` block on the new
  variable; (b) `lifecycle.precondition` on `aws_lb_listener.http`; (c)
  `lifecycle.precondition` on `aws_lb_listener.https`; (d) no guard.
- **Approach chosen**: (b), condition
  `!var.http_to_https_redirect_enabled || var.certificate_arn != ""`.
- **Rationale**: (a) is unavailable — cross-variable `validation` shipped in
  Terraform 1.9, `infra/versions.tf:2` floors at 1.7.0, and CI pins
  `terraform_version: "1.7"` at `ci.yml:380-387`, so 1.9 syntax would fail
  `terraform validate` in CI. (c) is inert exactly when it is needed: with
  `certificate_arn` empty the HTTPS listener has `count = 0`, so a precondition
  on it never evaluates and the dangerous combination passes. (d) leaves the
  module able to render a port-80 301 to a port with no listener. (b) uses the
  1.2-era mechanism already present in this file on `metabase_host`.
- **Guard scope, stated explicitly**: this precondition covers only what the
  module can know. The module has no Cloudflare provider and receives no input
  describing the Cloudflare zone, so it cannot detect that the CDN fetches the
  origin over plain HTTP. The redirect-loop hazard named in the risk register is
  therefore not machine-checkable here and remains a human gate at CH-005.

### 5. Redirect gating shape on `aws_lb_listener.http`

- **Options considered**: (a) keep two `dynamic "default_action"` blocks and
  rekey both onto the flag; (b) collapse to one static `default_action` whose
  `type` and nested blocks are conditional expressions.
- **Approach chosen**: (a) — redirect block
  `for_each = var.http_to_https_redirect_enabled ? [1] : []`, forward block
  `for_each = var.http_to_https_redirect_enabled ? [] : [1]`.
- **Rationale**: (a) is a one-token change to each `for_each` expression, which
  keeps the diff readable as the mechanical rekey it is and keeps the zero-diff
  argument to "the false branch renders what the empty-certificate branch
  rendered". (b) rewrites the block structure of a live listener for no gain,
  and `redirect` and `forward` carry different nested arguments that a single
  static block cannot express without further conditionals.

### 6. `outputs.tf` is not touched

- **Approach chosen**: no output added; only `main.tf` and `variables.tf`
  change.
- **Rationale**: only reasonable call — no file outside `infra/modules/alb/`
  references a listener or listener-rule address, and the module's consumers use
  `alb_dns_name` and `alb_zone_id` for Cloudflare DNS records only. An output
  with no consumer would be dead surface that CH-005 has to remove.

### 7. Root plumbing is deferred, not stretched into this seam

- **Options considered**: (a) add the flag to `infra/variables.tf` and the
  `module "alb"` block in `infra/main.tf` now; (b) leave the flag module-only
  and let root plumbing land with the seam that enables the redirect; (c)
  re-carve the seam because root wiring is genuinely required now.
- **Approach chosen**: (b).
- **Rationale**: (c) does not apply — CH-001's accomplishment is fully
  achievable inside the module, because a module-local variable with default
  `false` makes the redirect opt-in and independent of `certificate_arn` without
  any caller change. (a) would add a root variable no tfvars file sets and no
  caller needs, adding surface to the zero-diff argument for no CH-001 benefit,
  and the scope's boundary forbids root and tfvars edits. Root plumbing is
  required only by whoever actually turns the redirect on, which is CH-005; that
  seam owns adding the root variable and the pass-through in the `module "alb"`
  block.

### 8. Zero-diff proof method

- **Options considered**: (a) `terraform plan` against both live workspaces with
  real backends and credentials; (b) `terraform init -backend=false` plus
  `terraform validate` plus the structural proof table in Tier Rationale, with
  the live plan handed to an operator gate.
- **Approach chosen**: (b).
- **Rationale**: (a) is not runnable in this checkout. The AWS identity here
  reaches the S3 state backend and the DynamoDB lock table, but the ~30 `-var`
  values and the Stripe, Temporal, and Cloudflare provider credentials that
  `deploy-web.yml:400-451` supplies are absent, so a plan would fail on missing
  inputs after taking the state lock — producing an operational risk and no
  evidence. Precedent supports (b): seam 0022 of
  `docs/plans/2026-07-06-analytics-collector.md` shipped an inert infra-only
  seam on `terraform validate` plus a structural proof table, with remote-state
  plan checks left as operator gates.
- **Operator gate this creates**: before PR #455's stack merges to `main`, an
  operator holding the deploy credentials runs `terraform plan` against the
  staging workspace and confirms "No changes". This is the only remote-state
  confirmation of the table above; it is named in Production Deploy Safety and
  it is not a blocker on this seam's own commit.

## Proposed Code Changes

### `infra/modules/alb/variables.tf`

Add one variable. Advances CH-001's "explicit opt-in flag".

```hcl
variable "http_to_https_redirect_enabled" {
  type    = bool
  default = false
}
```

Name follows the module's existing `analytics_enabled` / `metabase_enabled`
suffix convention; the `enable_*` prefix common in AWS modules loses because it
breaks that local convention. Default `false` is load-bearing: it is what makes
the seam inert without root plumbing (Design Decision 7). No `validation` block
— see Design Decision 4.

### `infra/modules/alb/main.tf`

Four edits, in file order. All advance CH-001.

1. **`aws_lb_listener.http` (:118-149)** — rekey both `dynamic "default_action"`
   blocks per Design Decision 5. The redirect block's contents (301 to port 443)
   and the forward block's target (`aws_lb_target_group.web`) are unchanged.
   `var.certificate_arn` no longer appears anywhere in this resource's
   `default_action` blocks; that absence is the checkable form of "redirect
   independent of certificate presence".

2. **`aws_lb_listener.http` lifecycle** — add the precondition from Design
   Decision 4. Its `error_message` must state both the requirement and the
   remedy: enabling `http_to_https_redirect_enabled` requires a non-empty
   `certificate_arn`, because the redirect targets port 443. Invariant: the
   module can never render a port-80 301 while `aws_lb_listener.https` has
   `count = 0`.

3. **`locals` (:174)** — delete `listener_arn`; add
   `https_listener_enabled = var.certificate_arn != ""`. Point
   `aws_lb_listener.https`'s `count` at
   `local.https_listener_enabled ? 1 : 0` so the listener and its rules share
   one predicate (Design Decision 3). Deleting rather than repointing
   `listener_arn` is deliberate: a name that no longer selects between listeners
   invites a later seam to re-couple through it.

4. **The four `aws_lb_listener_rule` resources (:178-266)** — replace
   `listener_arn = local.listener_arn` with
   `listener_arn = aws_lb_listener.http.arn` in each. Resource names, `count`
   expressions, priorities, conditions, target groups, and the `metabase_host`
   `lifecycle.precondition` are all unchanged. **Invariant: no `count` or
   `for_each` is added to, removed from, or altered on these four resources, and
   no resource is renamed** — this is what keeps every state address stable.

5. **Four new twin rules**, added after the existing four. Each is a copy of its
   source rule with `listener_arn = aws_lb_listener.https[0].arn` and a `count`
   that ANDs the source's own gate with `local.https_listener_enabled`:

   | New address | Copy of | `count` | Priority | Target group |
   |---|---|---|---|---|
   | `aws_lb_listener_rule.auth_complete_to_web_https` | `auth_complete_to_web` | `local.https_listener_enabled ? 1 : 0` | 90 | `aws_lb_target_group.web` |
   | `aws_lb_listener_rule.api_routes_https` | `api_routes` | `local.https_listener_enabled ? 1 : 0` | 100 | `aws_lb_target_group.api` |
   | `aws_lb_listener_rule.analytics_host_https` | `analytics_host` | `var.analytics_enabled && local.https_listener_enabled ? 1 : 0` | 50 | `aws_lb_target_group.analytics[0]` |
   | `aws_lb_listener_rule.metabase_host_https` | `metabase_host` | `var.metabase_enabled && local.https_listener_enabled ? 1 : 0` | 60 | `aws_lb_target_group.metabase[0]` |

   Conditions are copied verbatim from the source rules: path pattern
   `/auth/complete`; paths `["/api/*", "/health", "/auth/*"]`; host-header
   `var.analytics_host`; host-header `var.metabase_host`.
   `metabase_host_https` also carries the same
   `lifecycle { precondition { condition = var.metabase_host != "" ... } }` as
   `metabase_host`, so the two copies cannot disagree about when the host is
   required. Reusing priorities 90/100/50/60 is safe because ALB listener-rule
   priorities are namespaced per listener; the twins are the only rules on the
   443 listener.

   Each twin carries `# TODO @agent: CH-005 will remove the transitional
   duplication introduced here.`

## Production Deploy Safety

This PR targets `feat/rl412`, not `main`, so merging it triggers no deploy —
`deploy-web.yml` runs on merge to `main` (staging, automatic) and on manual
dispatch (prod).

The exposure arrives when PR #455's stack merges to `main`. At
`deploy-web.yml:400-451` the workflow runs `terraform plan` and `terraform
apply` consecutively with no gap and no approval step, so nobody reads the
staging plan before it is applied. The zero-diff claim must therefore hold by
construction, which is why the Tier Rationale table enumerates every address
rather than deferring to a plan reading, and why the operator gate from Design
Decision 8 sits *before* the base merge rather than after it.

Prod is unaffected until someone manually dispatches, and `certificate_arn`
stays unset there regardless.

## Test Plan

There is no test framework for this module; verification is Terraform's own
checks plus a diff-shape assertion. Run all four from the repo root with a
Terraform 1.7.x binary matching `ci.yml:380-387` — **not** the 1.5.7 on this
checkout's PATH, which is below `infra/versions.tf:2`'s `>= 1.7.0` floor and
fails before parsing this seam's code.

1. `terraform fmt -check -recursive infra/modules/alb` — expected: clean.
2. `cd infra && terraform init -backend=false && terraform validate` — the exact
   CI check from `ci.yml:380-387`. Expected: "Success! The configuration is
   valid." This is what catches an out-of-range `aws_lb_listener.https[0]`
   reference, a malformed precondition, and any typo in the twin rules.
3. `git diff -- infra/modules/alb/main.tf | grep -nE '^[-+].*(^|[^_])(count|for_each) *='`
   — expected: no `-`/`+` line touching `count` or `for_each` on
   `auth_complete_to_web`, `api_routes`, `analytics_host`, or `metabase_host`.
   This is the state-address-stability check behind the Tier 2 call.
4. `grep -c '^moved' infra/modules/alb/main.tf` — expected: `0`. A `moved` block
   means the implementation took the `for_each` route this plan rejected.

Not runnable here and deliberately not attempted: `terraform plan` against
either live workspace (Design Decision 8). Report that omission explicitly per
**Verification Policy** rather than substituting a weaker run.

The precondition from Design Decision 4 cannot be exercised in this seam —
`http_to_https_redirect_enabled` has no caller and stays `false` everywhere
until CH-005 wires it. `terraform validate` proves it parses; CH-005 owns
proving it fires.

Slow-path verification is not recommended: the repo's slow path is the Rust and
bugatti suites, and this seam touches no Rust crate and no runtime behavior a
bugatti assertion could observe.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| A twin rule's `count` predicate drifts from `aws_lb_listener.https`'s `count` | Twin references `aws_lb_listener.https[0].arn` out of range; every plan in that workspace fails | Agent may decide | Addressed — single `local.https_listener_enabled` used by both (Design Decision 3) |
| Implementer converts the four existing rules to `for_each` for tidiness | Four rules destroy/create on the next apply; port 80 loses its rules mid-apply | Agent may decide | Addressed — explicitly rejected in Design Decision 1 and asserted by Test Plan checks 3 and 4 |
| `certificate_arn` turns out to be set somewhere the pack does not list | Zero-diff false; HTTPS listener and four twins are created on the next staging apply with no human in the loop | Agent must confirm with user | Addressed — escalation rule in Tier Rationale and Gates: stop and re-tier to 3 |
| Redirect enabled while the CDN still fetches the origin over HTTP | Infinite redirect loop on every proxied request | Agent must ask user what to do | Deferred to CH-005 — not machine-checkable in this module (Design Decision 4); this seam's default `false` is what keeps it from happening by accident |
| Redirect enabled with no HTTPS listener | Port 80 301s to a port nothing listens on; total origin outage | Agent may decide | Addressed — `lifecycle.precondition` on `aws_lb_listener.http` |
| Duplicated rule sets diverge in a later edit | Port 80 and port 443 route the same path to different target groups | Agent may decide | Deferred to CH-005 — which deletes one set; until then the twins carry `# TODO @agent: CH-005` markers |
| Structural proof table is wrong and no one reads a real plan before staging applies | Unreviewed change applied to staging automatically | Agent must confirm with user | Addressed — operator `terraform plan` gate before PR #455's stack merges to `main` (Design Decision 8, Production Deploy Safety) |

## Deferred Cleanup

The four `*_https` twin rules in `infra/modules/alb/main.tf` are transitional by
design. They exist because CH-001 must guarantee that port 80 keeps its rules
while a future HTTPS listener carries the same ones, and both sets are needed
during the window between a certificate landing (CH-002) and the redirect being
turned on (CH-005). Once CH-005 enables the redirect, the port-80 rules become
unreachable — a redirecting listener never evaluates them.

CH-005 removes the duplication. Each of the four twins carries
`# TODO @agent: CH-005 will remove the transitional duplication introduced
here.` Whether CH-005 deletes the port-80 originals and renames the twins, or
deletes the twins after moving the originals, is CH-005's call and is out of
this boundary.

`locals.https_listener_enabled` is not transitional and stays.

## Dependencies

A Terraform 1.7.x binary must be available to the implementer and the verifier.
The bare `terraform` on this checkout's PATH is 1.5.7, which
`infra/versions.tf:2`'s `required_version = ">= 1.7.0"` rejects. If no 1.7.x
binary can be obtained, verification is blocked: report it as blocked rather
than running the checks under 1.5.7, whose failures would say nothing about this
seam.
