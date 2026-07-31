---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB redirect behind an explicit opt-in flag"
tier: 2
tier_rationale: "Tier 2 as a mechanical no-behavior-change restructure per **Approval Tiers**: with `certificate_arn` unset in both live workspaces and the new flag defaulting false, every existing resource address and attribute value is unchanged."
commit_slots: 1
checklist_ids: ["CH-001"]
branch: "feat/rl412-ch001-alb-redirect-flag"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from `feat/rl412`, PR targets `feat/rl412`; rebase onto `origin/main` if #455 merges first"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "The ALB module currently derives port-80 behavior from `certificate_arn`, so the first certificate to land would silently turn on a 301 redirect while Cloudflare still fetches the origin over HTTP. This seam separates the two controls inside `infra/modules/alb` before any certificate work starts, so CH-002 cannot trip the redirect-loop hazard."
summary: "Gate the ALB's HTTP→HTTPS redirect on a new opt-in module flag and pin every listener rule to the port-80 listener, with mirrored rules added for a future HTTPS listener."
key_points:
  - "New `http_to_https_redirect_enabled` bool (default false) drives the port-80 default action; `certificate_arn` no longer does."
  - "Existing four listener rules bind to `aws_lb_listener.http.arn` directly; four count-gated `_https` mirrors are added, so no rule is ever reparented."
  - "Zero-diff is proven structurally plus `terraform validate` on a ≥1.7.0 binary; a pre-merge operator `terraform plan` in staging is the deploy gate."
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
created_at: "2026-07-31"
---

# Seam Plan: 0001 - ALB redirect behind an explicit opt-in flag

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

The load balancer's HTTP→HTTPS redirect becomes a deliberate switch instead of a
side effect of installing a certificate. Today the redirect turns itself on the
moment a certificate appears, which would break every proxied request because the
CDN still fetches the origin over plain HTTP. This seam has to land before the
certificate work in CH-002 so that hazard never becomes reachable. Nothing changes
observably: the switch ships off, no certificate exists in either environment, and
the rendered infrastructure plan is unchanged in both. Turning the redirect on is a
separate, human-gated step in CH-005.

## Discovery Summary

`local.listener_arn` (`infra/modules/alb/main.tf:174`) is the single coupling point:
all four `aws_lb_listener_rule` resources read it, and it flips from the port-80
listener to `aws_lb_listener.https[0]` the instant `certificate_arn` is non-empty.
`listener_arn` is ForceNew, so that flip destroys and recreates all four rules — and
`lifecycle { create_before_destroy }` would reorder that churn without preventing it.
Nothing outside `infra/modules/alb/` references an `aws_lb_listener` or
`aws_lb_listener_rule` address, and `infra/modules/alb/outputs.tf` exports only
`alb_dns_name` and `alb_zone_id`, so the entire coupling is repairable inside the
module boundary.

Three surprises worth recording:

- The redirect is currently dead configuration. `certificate_arn` is unset in
  `infra/environments/staging/terraform.tfvars` and
  `infra/environments/prod/terraform.tfvars`, and the only other occurrence is a
  commented sample in `infra/terraform.tfvars.example`. The redirect-loop hazard is
  latent, not live, which is what makes a zero-diff seam possible.
- The comment above `aws_lb_listener_rule.metabase_host` (`main.tf:313-314` in the
  shared comment block) says the repo pins Terraform `>= 1.5`, but
  `infra/versions.tf:2` reads `required_version = ">= 1.7.0"`. The comment's
  conclusion still holds — cross-variable `validation` shipped in 1.9 — but its
  stated floor is wrong and would mislead CH-005.
- The bare `terraform` on this checkout's PATH is 1.5.7, below the module's own
  `required_version` floor. Any verification run with it is invalid, not merely
  weaker than CI's.

The module has no Cloudflare provider and receives no input describing Cloudflare
zone state, so no in-module guard can observe whether the CDN fetches the origin
over HTTP. The flag's `false` default is the only protection this seam can offer
against the loop; enforcement belongs to CH-005.

## Seam Boundary

- **Smallest slice now**: one commit in `infra/modules/alb/` that adds
  `variable "http_to_https_redirect_enabled"`, re-keys the two `dynamic "default_action"`
  blocks on `aws_lb_listener.http` onto that flag, deletes `local.listener_arn`, binds
  the four existing listener rules to `aws_lb_listener.http.arn`, and adds four
  count-gated `_https` mirror rules.
- **Checklist coverage**: CH-001. The seam delivers the full item — the flag, the
  decoupled default action, and the dual-listener rule placement its acceptance
  language requires.
- **Explicit non-scope**: ACM certificates and Cloudflare validation records (CH-002);
  root `infra/main.tf` and `infra/variables.tf` pass-through plus tfvars flips;
  enabling the redirect anywhere and removing the duplication this seam introduces
  (CH-005); security-group changes (CH-006); documentation (CH-007).
- **Why this is not smaller**: the flag and the rule-placement change cannot be split.
  Introducing the flag alone leaves `local.listener_arn` flipping on `certificate_arn`,
  so CH-002 would still reparent and recreate all four rules. Changing rule placement
  alone leaves the port-80 default action keyed on `certificate_arn`, which is the
  redirect-loop hazard locked decision 4 forbids. Either half shipped by itself is a
  configuration that no later seam can safely land against.

## Tier Rationale and Gates

- **Tier evidence**: Tier 2, "Mechanical No-Behavior-Change" per **Approval Tiers**.
  The claim is falsifiable and is stated as an equality of rendered configuration, not
  as an intention: under `certificate_arn = ""` and `http_to_https_redirect_enabled = false`
  — the state of both live workspaces once this lands, since neither sets the new
  variable and its default is `false` — every conditional in the module selects the same
  branch it selects today, and no resource changes state address. The zero-diff proof
  table in **Test Plan** enumerates this address by address.
- **Locked decision 7**: RL-412 defaults to Tier 3, and a seam may argue Tier 2 only if
  it verifiably changes no live behavior. Three properties carry that argument. First,
  the redirect branch is unreachable today because `certificate_arn` is unset in both
  workspaces. Second, the design deliberately avoids `for_each` conversion, so no
  existing resource's state address moves and no `moved` block is needed. Third, the
  four added resources evaluate `count = 0` under both live workspaces and therefore
  create nothing.
- **The falsifier**: if the pre-merge operator `terraform plan` (see **Production Deploy
  Safety**) reports anything other than no changes in the staging workspace, the Tier 2
  premise is disproven. In that case the seam does not merge; it returns to plan review
  as Tier 3 with the plan output attached. Stating the falsifier is what makes the Tier 2
  call reviewable rather than asserted.
- **Gate impact**: Tier 2 gates only — reviewer approval of this plan, then reviewer
  approval of the report before the commit. `requires_human_approval: false`. The
  pre-merge operator plan check is a deploy-safety gate owned by whoever merges the PR
  and recorded in the report; it is not the Tier 3 `/discuss` approval and must not be
  described as one.
- **Risk alignment**: the risk matrix's two highest-consequence rows — rule
  recreation and staging auto-apply — are both addressed by design choices (D2, D4)
  rather than deferred, which is the condition under which a Tier 2 call on
  listener topology holds.

## Design Decisions

### D1 — Flag name, type, and default

- **Options considered**: (a) `bool` named `http_to_https_redirect_enabled`, default
  `false`; (b) `bool` named `enable_http_redirect`; (c) a `string` mode variable such as
  `port_80_action = "forward" | "redirect"`; (d) no default, forcing every caller to pass
  it explicitly.
- **Approach chosen**: (a).
- **Rationale**: the module's existing feature switches are `analytics_enabled` and
  `metabase_enabled`, so the `{feature}_enabled` suffix is the established local naming
  pattern and (b) breaks it. (c) adds a string domain that needs its own validation and
  buys nothing, since locked decision 4 describes exactly two states. (d) is disqualified
  by the boundary: this seam edits no root `infra/*.tf`, and a defaultless variable would
  make the root `module "alb"` block invalid the moment it lands, so a `false` default is
  what keeps root plumbing out of this seam. The default also encodes the safe state — the
  redirect is off unless someone opts in — per locked decision 4.

### D2 — Rule placement mechanism (the seam's central choice)

CH-001's acceptance requires that "port 80 keeps its full rule set while a future HTTPS
listener carries the same rules." Three mechanisms can produce that.

- **Options considered**:
  - (a) Convert each of the four rules to `for_each` over a listener key set such as
    `{"http" = …, "https" = …}`, with `moved` blocks mapping every old address.
  - (b) Keep the four existing resources bound unconditionally to
    `aws_lb_listener.http.arn` and add four new `_https` resources gated on
    `certificate_arn != ""`.
  - (c) Keep `local.listener_arn` and let rules follow whichever listener exists.
- **Approach chosen**: (b).
- **Rationale**: (c) is disqualified outright — it satisfies neither half of the
  acceptance sentence, since port 80 loses its rule set the moment a certificate lands,
  and it preserves exactly the ForceNew reparenting this seam exists to remove. (a) is
  functionally correct but forfeits the zero-diff property that carries the Tier 2 call:
  converting a single-instance resource to `for_each` changes its state address, and
  Terraform plans destroy/create for the old address unless `moved` blocks map every
  address. That would require four `moved` blocks, two of them mapping `count`-indexed
  instances (`analytics_host[0]`, `metabase_host[0]`) whose existence depends on
  `analytics_enabled` and `metabase_enabled` — a correctness argument that cannot be
  checked without a real plan against both workspaces, which this checkout cannot run.
  (b) is purely additive: no existing resource's address changes, and no existing
  attribute's rendered value changes, because `local.listener_arn` already evaluates to
  `aws_lb_listener.http.arn` under `certificate_arn = ""`. The cost of (b) is four
  near-duplicate blocks, and that duplication is exactly what CH-005 is already chartered
  to remove; the master plan names it "the transitional rule duplication introduced by
  CH-001." The seam therefore pays a known, scheduled cost to avoid an unverifiable one.

### D3 — Guarding "redirect on, no HTTPS listener"

- **Options considered**: (a) a cross-variable `validation` block on
  `http_to_https_redirect_enabled` referencing `var.certificate_arn`; (b) a
  `lifecycle { precondition { … } }` on `aws_lb_listener.http`; (c) no guard, relying on
  CH-005's review.
- **Approach chosen**: (b).
- **Rationale**: (a) is unavailable. Cross-variable `validation` shipped in Terraform 1.9;
  `infra/versions.tf:2` pins `>= 1.7.0`, and both `ci.yml:380-387` and
  `deploy-web.yml:303-310` install `terraform_version: "1.7"`. `lifecycle.precondition`
  shipped in 1.2, is available at 1.7, and is already the module's own workaround for this
  exact limitation on `aws_lb_listener_rule.metabase_host`. (c) is rejected because
  enabling the redirect without an HTTPS listener 301s every port-80 request to a port
  with no listener, and the flag is precisely the thing CH-005 will flip. The precondition
  is attached to `aws_lb_listener.http` because that resource has no `count` and therefore
  always exists in the graph, so the guard cannot be skipped by any variable combination.

### D4 — Root plumbing lands in CH-005, not here

- **Options considered**: (a) add the pass-through to root `infra/main.tf` and
  `infra/variables.tf` now; (b) leave root untouched and defer plumbing to CH-005.
- **Approach chosen**: (b), resolving the scope artifact's first known unknown.
- **Rationale**: the scope forbids root `infra/*.tf` edits and instructs re-carving rather
  than stretching if root wiring proves necessary. It does not prove necessary: the
  variable carries a `false` default (D1), so the existing root `module "alb"` block —
  which passes `certificate_arn`, `analytics_enabled`, `analytics_host`,
  `metabase_enabled`, `metabase_host`, and subnet/SG ids — remains valid unmodified.
  Adding a root variable now would create a knob with no reachable consumer until CH-005
  flips it, and would put root files in the diff, weakening the zero-diff argument for no
  gain. CH-005 needs root plumbing anyway to set the flag per workspace, so the plumbing
  travels with the seam that uses it.

### D5 — Delete `local.listener_arn` rather than redefine it

- **Options considered**: (a) delete the local; (b) keep it, redefined as
  `aws_lb_listener.http.arn`.
- **Approach chosen**: (a).
- **Rationale**: the pack shows the four rules as its only readers, and
  `infra/modules/alb/outputs.tf` exports only `alb_dns_name` and `alb_zone_id`, so
  deletion breaks no reference. A surviving `listener_arn` local invites a future edit to
  re-introduce the conditional flip that this seam removes, which is the failure mode
  CH-005 will be working next to. Deleting it makes the invariant structural instead of
  conventional.

## Proposed Code Changes

### `infra/modules/alb/variables.tf` (CH-001)

Add one variable. No `validation` block — the cross-variable guard is the precondition
in `main.tf` per D3.

```hcl
variable "http_to_https_redirect_enabled" {
  type        = bool
  default     = false
  description = "Opt-in: serve a 301 HTTP->HTTPS redirect as the port-80 default action. Independent of certificate_arn. Enabling this while the CDN fetches the origin over HTTP causes an infinite redirect loop; CH-005 owns enabling it."
}
```

### `infra/modules/alb/main.tf` (CH-001)

**`aws_lb_listener.http` (:118-149)** — re-key both `dynamic "default_action"` blocks
onto the new flag and add the guard. Block bodies are unchanged: the redirect stays a 301
to port 443, the forward stays `aws_lb_target_group.web`.

| Block | `for_each` today | `for_each` after |
| --- | --- | --- |
| redirect | `var.certificate_arn != "" ? [1] : []` | `var.http_to_https_redirect_enabled ? [1] : []` |
| forward | `var.certificate_arn == "" ? [1] : []` | `var.http_to_https_redirect_enabled ? [] : [1]` |

`var.certificate_arn` must not appear in either selector after this change — that
absence is the mechanical expression of locked decision 4.

Add to the same resource:

```hcl
lifecycle {
  precondition {
    condition     = !var.http_to_https_redirect_enabled || var.certificate_arn != ""
    error_message = "http_to_https_redirect_enabled requires certificate_arn to be set; redirecting to port 443 with no HTTPS listener black-holes port-80 traffic."
  }
}
```

**`locals.listener_arn` (:174)** — delete the local per D5.

**The four existing `aws_lb_listener_rule` resources** (`auth_complete_to_web` :178-195,
`api_routes` :198-214, `analytics_host` :217-236, `metabase_host` :239-266) — replace
`listener_arn = local.listener_arn` with `listener_arn = aws_lb_listener.http.arn` in
each. No other attribute changes: priorities stay 90, 100, 50, 60; `count` expressions on
`analytics_host` and `metabase_host` are untouched; the `metabase_host` precondition on
`var.metabase_host != ""` is untouched. No resource is renamed, so no state address moves.

**Four new `_https` mirror rules** — each carries the same priority, target group,
and conditions as its port-80 twin. Priorities are not remapped: ALB listener-rule
priorities are namespaced per listener, so 90/100/50/60 may legally exist on both
listeners simultaneously. Every one binds `listener_arn = aws_lb_listener.https[0].arn`.

| New resource | `count` | Priority | Forward target | Condition |
| --- | --- | --- | --- | --- |
| `aws_lb_listener_rule.auth_complete_to_web_https` | `var.certificate_arn != "" ? 1 : 0` | 90 | `aws_lb_target_group.web` | path pattern `/auth/complete` |
| `aws_lb_listener_rule.api_routes_https` | `var.certificate_arn != "" ? 1 : 0` | 100 | `aws_lb_target_group.api` | paths `["/api/*", "/health", "/auth/*"]` |
| `aws_lb_listener_rule.analytics_host_https` | `var.certificate_arn != "" && var.analytics_enabled ? 1 : 0` | 50 | `aws_lb_target_group.analytics[0]` | host-header `var.analytics_host` |
| `aws_lb_listener_rule.metabase_host_https` | `var.certificate_arn != "" && var.metabase_enabled ? 1 : 0` | 60 | `aws_lb_target_group.metabase[0]` | host-header `var.metabase_host`, plus the same `lifecycle.precondition` on `var.metabase_host != ""` as its twin |

The `count` expressions conjoin `certificate_arn != ""` with the feature flag because the
mirror must not outlive either its listener or its target group:
`aws_lb_listener.https` exists only when `certificate_arn != ""`, and
`aws_lb_target_group.analytics[0]` / `.metabase[0]` exist only under their feature flags.

**Stale comment (`:313-314` of the shared comment block)** — correct "this repo pins
>= 1.5" to `>= 1.7.0`, citing `infra/versions.tf:2`. The comment's conclusion is unchanged
because cross-variable `validation` needs 1.9, and D3's second precondition now depends on
the same reasoning. Comment-only; no effect on rendered configuration.

**Not touched**: `infra/modules/alb/outputs.tf`. No listener or rule address crosses the
module boundary today, and this seam adds no consumer that needs one.

### Invariants the implementer must preserve

- **I1**: `var.certificate_arn` appears in no expression that selects a port-80 default
  action.
- **I2**: no `aws_lb_listener_rule.listener_arn` is a conditional expression; each is a
  literal reference to one listener, so no variable flip can reparent a rule.
- **I3**: an `_https` mirror exists if and only if `aws_lb_listener.https` exists.
- **I4**: no `for_each` conversion and no `moved` block appears in this diff.
- **I5**: no existing resource is renamed and no existing `count` expression changes.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Add the redirect opt-in flag, re-key the port-80 default action, pin rules to the HTTP listener, add HTTPS mirror rules | `infra/modules/alb/variables.tf`, `infra/modules/alb/main.tf` | `cd infra && terraform init -backend=false && terraform validate` |

The slot command requires a Terraform binary `>= 1.7.0` first on `PATH`. The bare
`terraform` on this checkout is 1.5.7, below `infra/versions.tf:2`'s
`required_version = ">= 1.7.0"`, so running the slot check against it fails on the version
constraint rather than on the diff. Do not treat that failure as a finding, and do not
record a slot result produced by 1.5.7.

## Production Deploy Safety

Merging to `main` triggers `deploy-web.yml` against the staging workspace automatically,
and `deploy-web.yml:400-451` runs `terraform plan` and `terraform apply` consecutively
with no gap or approval step between them. There is therefore no opportunity to inspect a
plan after merge; the inspection must happen before it.

Two protections apply:

1. **Stack position.** This PR targets `feat/rl412` (PR #455), not `main`. Merging it does
   not trigger `deploy-web.yml`. The auto-apply exposure begins only when `feat/rl412`
   itself merges to `main`, which is outside this seam.
2. **Operator plan gate before `feat/rl412` reaches `main`.** An operator with the
   `deploy-web.yml:400-451` variable set and the Stripe, Temporal, and Cloudflare provider
   credentials runs `terraform plan` in the staging workspace and confirms it reports no
   changes. This checkout can reach the S3 state backend and the DynamoDB lock table but
   has neither the `-var` values nor those provider credentials, so this check cannot be
   performed by the implementer and is recorded as an operator gate — matching the
   precedent set by `docs/plans/2026-07-06-analytics-collector.md` seam 0022, which
   shipped an inert infra-only seam on `terraform validate` plus a structural proof table
   with remote-state plan checks left as operator gates.

Prod runs only on manual dispatch and is unaffected by this seam's merge.

## Test Plan

The repository declares no Terraform unit-test harness; `ci.yml:380-387` is the only infra
check and runs `terraform init -backend=false && terraform validate`. Verification is
therefore validate plus a structural proof.

**Commands** (all with a Terraform binary `>= 1.7.0`, matching `terraform_version: "1.7"`
in `ci.yml:380-387`):

```
cd infra && terraform init -backend=false && terraform validate
terraform fmt -check -recursive infra/modules/alb
```

`terraform fmt -check` is not a CI gate per `ci.yml:380-387`; it runs locally to keep the
four new blocks canonical. If no `>= 1.7.0` binary exists on the checkout, the validation
of record is the `ci.yml` infra job on this seam's PR, and the report says so explicitly
rather than citing a local 1.5.7 run.

**Zero-diff proof table** — the report must reproduce this table with each row confirmed
by reading the post-change file, evaluated under `certificate_arn = ""` and
`http_to_https_redirect_enabled = false`:

| Address | Before | After | Same? |
| --- | --- | --- | --- |
| `aws_lb_listener.http` default action | forward branch selected (`certificate_arn == ""`) | forward branch selected (flag `false`) | yes |
| `aws_lb_listener.https` | `count = 0` | `count = 0`, unchanged expression | yes |
| `aws_lb_listener_rule.auth_complete_to_web` | `listener_arn = local.listener_arn` → `aws_lb_listener.http.arn` | `listener_arn = aws_lb_listener.http.arn` | yes |
| `aws_lb_listener_rule.api_routes` | same resolution | same literal | yes |
| `aws_lb_listener_rule.analytics_host` | same resolution, `count` unchanged | same literal, `count` unchanged | yes |
| `aws_lb_listener_rule.metabase_host` | same resolution, `count` and precondition unchanged | same literal, `count` and precondition unchanged | yes |
| `aws_lb_listener_rule.*_https` (4) | do not exist | `count = 0` | yes |
| `aws_lb.main`, all `aws_lb_target_group.*`, `aws_s3_bucket.alb_logs` | untouched | untouched | yes |

**Not claimed**: this seam produces no execution evidence that the D3 precondition fires.
It is variable-dependent and cannot be reached while the flag defaults `false` in every
workspace; CH-005 is the first seam that can set the flag true and is where that guard
gets exercised. The report pins the precondition's exact condition expression and says
plainly that its coverage is by review, not by run.

**Slow path**: not recommended and not available. The only stronger check is a real
`terraform plan` against the two workspaces, which requires the variable set and provider
credentials this checkout lacks; it is scheduled as the operator gate in **Production
Deploy Safety** instead.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| The zero-diff claim is wrong and `feat/rl412` merges to `main` | `deploy-web.yml` applies to staging with no approval step; listener rules could be destroyed and recreated, dropping `/api/*`, `/health`, `/auth/*` routing mid-apply | Agent must confirm with user | Addressed — operator `terraform plan` gate before `feat/rl412` merges; a non-empty plan disproves Tier 2 and returns the seam to review |
| Implementer converts the four rules to `for_each` instead of adding `_https` mirrors | Every rule's state address changes; Terraform plans destroy/create for all four unless `moved` blocks map every address | Agent may decide | Addressed — invariant I4 forbids `for_each` and `moved` in this diff; D2 records why |
| A rule's `listener_arn` is left as a conditional expression | `listener_arn` is ForceNew, so a later `certificate_arn` flip destroys and recreates the rule; `create_before_destroy` reorders that churn without preventing it | Agent may decide | Addressed — invariant I2; `local.listener_arn` deleted per D5 |
| Redirect flag flipped true with no certificate | Port 80 301s every request to a port with no listener | Agent may decide | Addressed — D3 precondition on `aws_lb_listener.http`, a resource with no `count` |
| Redirect enabled while Cloudflare fetches the origin over HTTP | Infinite redirect loop for every proxied request | Agent must confirm with user | Deferred to CH-005 — the module has no Cloudflare provider and no input describing zone state, so no in-module guard is possible; the `false` default is this seam's only contribution |
| Duplicate priorities 90/100/50/60 on two listeners | None — ALB rule priorities are namespaced per listener | Agent may decide | Addressed — priorities deliberately not remapped |
| `_https` mirror created without its target group | Reference to `aws_lb_target_group.analytics[0]` or `.metabase[0]` when the feature flag is off | Agent may decide | Addressed — mirror `count` conjoins `certificate_arn != ""` with the matching feature flag |
| Verification run with the checkout's 1.5.7 binary | Failure on `required_version` misread as a code defect, or a green result recorded that CI would not reproduce | Agent may decide | Addressed — Planned Commits and Test Plan both require `>= 1.7.0` |
| The `_https` mirrors survive past CH-005 | Two rule sets drift apart; a routing change lands on one listener only | Agent may decide | Deferred to CH-005 — see Deferred Cleanup |

## Deferred Cleanup

The four `_https` mirror rules in `infra/modules/alb/main.tf` are transitional. They exist
because CH-001's acceptance requires port 80 to keep its full rule set while a future HTTPS
listener carries the same rules, and because duplicating beats reparenting (D2). CH-005
removes them when it enables the redirect in production, at which point port 80 serves only
the redirect and needs no rule set of its own.

Each of the four new resources carries:

```
# TODO @agent: CH-005 will remove this transitional duplicate of the port-80 rule.
```

## Dependencies

- Base PR #455 (`feat/rl412`) exists and its handoff is recorded; this seam branches from
  `feat/rl412` and targets it.
- No prior seam. CH-002 (certificates) depends on this seam, not the reverse — that
  ordering is the reason CH-001 is first.
