---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB HTTP→HTTPS redirect behind an explicit flag; anchor listener rules to port 80"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** default and locked decision 7: the change is argued inert but cannot be verified inert in this checkout, and merge to main auto-applies to staging with no approval gap."
checklist_ids: ["CH-001"]
branch: "feat/rl412-ch-001-alb-redirect-decouple"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from `feat/rl412`, PR targets `feat/rl412`; rebase onto `origin/main` if #455 merges first"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "The ALB module currently overloads `certificate_arn` as three separate switches at once: it gates the HTTPS listener, it flips port 80's default action to a 301, and it reparents all four listener rules onto the HTTPS listener. Locked decision 4 forbids the second and CH-001's acceptance forbids the third, so a certificate cannot safely land in CH-002 until those couplings are cut. This seam cuts them while both live workspaces still have `certificate_arn` unset, so the restructure is inert today."
summary: "Introduce `enable_http_to_https_redirect` as the sole control of port-80 redirect behavior and permanently anchor the four existing listener rules to the port-80 listener, adding count-gated HTTPS mirror rules for a future certificate."
key_points:
  - "`listener_arn` is ForceNew: today's `locals.listener_arn` would destroy and recreate all four live rules the moment a certificate lands, which is the hazard this seam removes."
  - "Mirror-resource duplication is chosen over `for_each` specifically to keep every existing state address unchanged, so no `moved` blocks stand between the diff and a live apply."
  - "Zero-diff is argued structurally here; the empirical `terraform plan` against both workspaces is an operator step at the Tier 3 report gate."
depends_on: []
expected_files:
  - infra/modules/alb/main.tf
  - infra/modules/alb/variables.tf
risk_flags:
  - alb-listener-topology
  - redirect-loop-hazard-precursor
  - listener-rule-reparenting-recreate
  - staging-auto-apply-on-merge
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-31"
---

# Seam Plan: 0001 - ALB HTTP→HTTPS redirect behind an explicit flag; anchor listener rules to port 80

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Whether the load balancer redirects plain HTTP traffic to HTTPS becomes its own on/off switch, instead of switching itself on as a side effect of installing a TLS certificate. The switch ships off, and nothing turns it on in this seam.

This unblocks CH-002, which installs the first certificate. Today that certificate would silently start redirecting production traffic and would simultaneously move every routing rule off port 80, so CH-002 cannot proceed safely until this decoupling lands.

Nothing user-visible or operator-visible changes. Both live environments have no certificate configured, the new switch defaults off, and the intended outcome of this seam is that a plan against either environment reports no changes at all.

**Tier 3 detail.** The risky change is the `listener_arn` attribute on the four existing `aws_lb_listener_rule` resources in `infra/modules/alb/main.tf`, which moves from the conditional `local.listener_arn` (:174) to the unconditional `aws_lb_listener.http.arn`. That attribute is ForceNew, so an error here destroys and recreates live routing rules rather than editing them. Blast radius is confined to the ALB module's listener topology; no target groups, no security groups, no DNS, no root Terraform, no certificates.

## Discovery Summary

`var.certificate_arn` is load-bearing in three independent places in `infra/modules/alb/main.tf`, and CH-001 must sever two of them. It gates `aws_lb_listener.https` (:152-171) — legitimate, kept. It keys both `dynamic "default_action"` blocks on `aws_lb_listener.http` (:118-149) — forbidden by locked decision 4. It selects `locals.listener_arn` (:174), which every one of the four `aws_lb_listener_rule` resources consumes — forbidden by CH-001's acceptance that port 80 keeps its full rule set.

The third coupling is the sharper hazard and is not obvious from the checklist wording. `listener_arn` on `aws_lb_listener_rule` is ForceNew. The moment CH-002 sets `certificate_arn`, `local.listener_arn` flips, and Terraform destroys and recreates `auth_complete_to_web`, `api_routes`, `analytics_host[0]`, and `metabase_host[0]` in a single apply — leaving port 80 with no rules at all behind a redirect that a proxied Cloudflare request may never follow safely. `lifecycle { create_before_destroy }` does not mitigate this; it reorders the destroy and the create without changing which listener the surviving rule attaches to.

The comment block above `aws_lb_listener_rule.metabase_host` states "this repo pins >= 1.5", but `infra/versions.tf:2` reads `required_version = ">= 1.7.0"`. The premise is stale; the conclusion is not, because cross-variable `validation` shipped in Terraform 1.9 and is unavailable under either floor. The comment is left untouched here — correcting it is documentation work belonging to CH-007.

The bare `terraform` on this checkout's PATH is 1.5.7, below the `infra/versions.tf:2` floor. A local `terraform validate` on that binary fails on `required_version` before it evaluates a single line of this seam's change, so an unpinned local run produces a misleading failure rather than evidence.

Blast radius outside the module is nil. `infra/modules/alb/outputs.tf` exports only `alb_dns_name` and `alb_zone_id`, and no file outside `infra/modules/alb/` references any `aws_lb_listener` or `aws_lb_listener_rule` address. The restructure therefore cannot break a downstream reference.

## Seam Boundary

**Smallest slice now.** One commit against `infra/modules/alb/`: add `var.enable_http_to_https_redirect` (bool, default `false`); re-key both `dynamic "default_action"` blocks on `aws_lb_listener.http` onto that flag; add a `lifecycle.precondition` to `aws_lb_listener.http` forbidding the redirect without a certificate; delete `locals.listener_arn` and set the four existing rules' `listener_arn` to `aws_lb_listener.http.arn`; add four certificate-gated HTTPS mirror rules.

**Checklist coverage.** CH-001 only.

**Explicit non-scope.** No ACM certificate and no Cloudflare validation records (CH-002). No edits to `infra/main.tf`, `infra/variables.tf`, either workspace tfvars, or `infra/terraform.tfvars.example`. No `-var` addition to `.github/workflows/deploy-web.yml`. The redirect flag is not enabled anywhere, in any workspace, by this seam (CH-005). The mirror-rule duplication introduced here is not removed here (CH-005 cleanup). No security-group change (CH-006), no documentation change (CH-007). No new AWS resource *types* — the four mirror rules reuse `aws_lb_listener_rule`, which the module already declares.

**Why this is not smaller.** The obvious split — flag first, rule anchoring second — produces an intermediate commit in which the flag exists but `local.listener_arn` still reparents, so the module advertises a guarantee it does not hold. Worse, that intermediate commit's precondition would gate the redirect on a certificate whose HTTPS listener carries no rules, which is precisely the state CH-001 exists to prevent. The zero-diff argument is also indivisible: it is one claim about one rendered plan, and splitting it means constructing the proof twice over two partial topologies while gaining no reviewability.

## Tier Rationale and Gates

**Tier evidence.** Locked decision 7 sets Tier 3 as the default and admits Tier 2 only for a seam that "verifiably changes no live behavior." The scope artifact proposes Tier 2 and the design supports the *inertness* half of that claim: `certificate_arn` is unset in `infra/environments/staging/terraform.tfvars` and `infra/environments/prod/terraform.tfvars`, the new flag defaults `false`, no state address changes, and the one changed expression on a live resource evaluates to the same string it evaluates to today. The claim fails on the *verifiably* half. This checkout cannot produce a workspace-accurate plan: `deploy-web.yml:400-451` supplies roughly thirty `-var` values plus Stripe, Temporal, and Cloudflare provider credentials that this checkout does not hold, even though it can reach the S3 backend and the DynamoDB lock table. So the strongest in-checkout evidence available is `terraform validate` plus a structural argument — which is an argument, not a verification.

That gap would be tolerable against a manual deploy. It is not tolerable here: merging to `main` triggers `deploy-web.yml` against staging automatically, and `deploy-web.yml:400-451` runs `terraform plan` and `terraform apply` consecutively with no gap and no approval step. A wrong inertness argument is therefore applied to staging before any human sees the plan output. Tier 3 is the call, and the reason is the verification gap plus the auto-apply path, not the size of the diff.

The `docs/plans/2026-07-06-analytics-collector.md` seam 0022 precedent — inert infra shipped on `terraform validate` plus a structural proof table, with remote-state plan checks left as operator gates — is followed here for the *evidence shape*. It is not read as licence to drop the human gate, because that seam's structural proof carried no ForceNew attribute on a live production resource.

**Gate impact.** Reviewer approval plus a `/discuss` human plan approval before implementation begins. After implementation: verifier `verified` with evidence, report-reviewer approval, then a `/discuss` human approval before the final commit and before any push or PR. The human report gate carries a specific job beyond sign-off: it is where the operator-run zero-diff plan against both workspaces is produced and recorded (see Test Plan), because the agent cannot run it.

**Risk alignment.** The matrix below concentrates on two scenarios — a non-zero rendered diff, and an unintended state-address change — and both feed the same consequence, an unreviewed staging apply. That is one coherent concern, not bundled concerns, so the tier is not inflated by a split-worthy mixture.

## Design Decisions

### D1 — How the HTTPS listener gets the same rules as port 80

**Options considered.**

*(a) Convert each of the four rules to `for_each` over a listener map* (e.g. `{ http = ..., https = ... }`), producing one instance per listener from one block.

*(b) Add four static mirror resources* with `count = var.certificate_arn != "" ? 1 : 0`, and hard-anchor the four existing rules to `aws_lb_listener.http.arn`.

*(c) Keep `locals.listener_arn` conditional and add only the redirect flag*, deferring the rule question to CH-002.

**Approach chosen.** (b) — static mirror resources.

**Rationale.** (a) loses on the state-address hazard. Converting a single-instance resource to `for_each` changes its address — `aws_lb_listener_rule.api_routes` becomes `aws_lb_listener_rule.api_routes["http"]` — and Terraform plans a destroy/create for the old address unless a `moved` block maps every one. `analytics_host` and `metabase_host` are count-gated, so their `[0]` addresses need mapping too, doubling the surface. Zero-diff would then rest on four `moved` blocks all being exactly right, with a missed one destroying and recreating a live production listener rule, applied to staging with no human between plan and apply. (b) needs no `moved` blocks at all, because no existing address changes shape. The only expression that changes on a live resource is `local.listener_arn` → `aws_lb_listener.http.arn`, and while `certificate_arn == ""` — true in both workspaces — the old expression already evaluates to exactly that. Duplicated priorities cost nothing: ALB listener-rule priorities are namespaced per listener, so 50/60/90/100 may exist on both listeners simultaneously.

(c) loses because it does not satisfy CH-001 at all. It leaves the reparenting live, so CH-002 detonates the ForceNew destroy/recreate this seam exists to defuse, and it leaves port 80 rule-less the instant a certificate lands.

(b)'s cost is four transitional resource blocks. That cost is already priced in: CH-005 is chartered to remove "the transitional rule duplication introduced by CH-001," which reads as the master plan anticipating exactly this shape.

### D2 — How the redirect is guarded against having no HTTPS listener

**Options considered.** (a) A cross-variable `validation` block on `enable_http_to_https_redirect` referencing `var.certificate_arn`. (b) A `lifecycle.precondition` on `aws_lb_listener.http`. (c) No guard; rely on review.

**Approach chosen.** (b) — `lifecycle.precondition` on `aws_lb_listener.http`, with condition `!var.enable_http_to_https_redirect || var.certificate_arn != ""`.

**Rationale.** (a) is unavailable. Cross-variable `validation` shipped in Terraform 1.9; `infra/versions.tf:2` sets the floor at `>= 1.7.0` with no upper bound, and both `ci.yml:380-387` and `deploy-web.yml:303-310` pin `terraform_version: "1.7"`. The block would fail to parse in CI. `lifecycle.precondition` shipped in 1.2 and is comfortably below the floor, and the module already uses this exact workaround on `aws_lb_listener_rule.metabase_host` (:239-266) for the same reason — following the in-module precedent, not inventing one. (c) loses because an unguarded flag lets an operator set `enable_http_to_https_redirect = true` with `certificate_arn` unset, producing a 301 from port 80 to a port 443 that no listener is bound to: every request fails, and the flag's whole purpose was hazard containment.

The precondition is placed on `aws_lb_listener.http` rather than on a rule or the HTTPS listener because `aws_lb_listener.http` carries no `count` and therefore always exists. A guard attached to a conditional resource is skipped in exactly the configurations that most need checking.

**What this guard deliberately does not cover.** It cannot detect the redirect-loop hazard from the risk register — Cloudflare fetching the origin over plain HTTP while the origin 301s to HTTPS. The ALB module has no Cloudflare provider and receives no input describing Cloudflare zone state, so no Terraform expression in this module can observe that condition. Stating the guard as covering it would be false. Containing that hazard is the point of CH-005 being a human-gated step, and this seam's contribution is that the redirect now requires a deliberate flag flip rather than arriving as a side effect.

### D3 — Predicate for the mirror rules

**Options considered.** (a) Gate the mirror rules on `var.certificate_arn != ""`, the same predicate `aws_lb_listener.https` already uses. (b) Introduce a second flag such as `enable_https_listener_rules`.

**Approach chosen.** (a).

**Rationale.** The mirror rules reference `aws_lb_listener.https[0].arn`, and `aws_lb_listener.https` is created by `count = var.certificate_arn != "" ? 1 : 0`. Two independent predicates can disagree, and the disagreement that matters — mirror rules on, listener off — evaluates `aws_lb_listener.https[0]` against an empty list and errors at plan time. One predicate makes that state unrepresentable. This is not a contestable trade-off so much as the only correctness-preserving option; (b) is recorded because a reviewer might reasonably expect a flag here by symmetry with D2.

### D4 — Deleting `locals.listener_arn` rather than redefining it

**Options considered.** (a) Delete the local (:174) and write `aws_lb_listener.http.arn` at each of the four rules. (b) Keep the local and redefine it to `aws_lb_listener.http.arn`.

**Approach chosen.** (a) — delete it.

**Rationale.** Both render identically today. They differ in what a future edit costs. While the local exists, a single-line change to it silently re-points four ForceNew attributes at once, which is the exact mechanism this seam is removing; keeping the local preserves the loaded gun and merely unloads it by convention. Deleting makes each rule's listener binding explicit and local to the rule. The pack confirms the local has no other consumer: the four rules are its only readers, and no file outside `infra/modules/alb/` references listener addresses.

### D5 — Root plumbing now or deferred

**Options considered.** (a) Also add a pass-through `enable_http_to_https_redirect` variable to `infra/variables.tf` and thread it through `module "alb"` in `infra/main.tf`. (b) Defer all root plumbing; rely on the module-level `default = false`.

**Approach chosen.** (b) — defer.

**Rationale.** The scope's boundary excludes root edits and its `known_unknowns` instruct a re-carve rather than a stretch if root wiring proves necessary. It does not prove necessary: a module variable with a default requires no caller change, and root `module "alb"` passes nothing listener-related today, so nothing breaks by omission. Adding the pass-through now would also produce unreachable configuration — neither workspace tfvars would set it, and `deploy-web.yml:400-451` would supply no `-var` for it, so the root variable would be settable by nobody. CH-005 is the human-gated step that enables the redirect, and that is where the root variable, the tfvars entry, and the `deploy-web.yml -var` addition belong as one coherent change.

**Decision rule if this proves wrong.** If the implementer finds the module cannot validate or plan without a root pass-through, stop and return to the coordinator for a re-carve. Do not edit `infra/main.tf`, `infra/variables.tf`, or any tfvars under this plan.

## Proposed Code Changes

### `infra/modules/alb/variables.tf`

Add one variable. Contract:

```hcl
variable "enable_http_to_https_redirect" {
  type        = bool
  default     = false
  description = "Opt-in: serve a 301 to HTTPS as the port-80 default action. Independent of certificate_arn."
}
```

`default = false` is contractual, not stylistic: it is what makes both live workspaces zero-diff and what makes D5's deferral of root plumbing sound. The name states the direction of the redirect so that `true` is unambiguous at a call site. Advances CH-001.

### `infra/modules/alb/main.tf` — port-80 default action (:118-149)

Re-key both `dynamic "default_action"` blocks on `aws_lb_listener.http`. The redirect block's `for_each` becomes `var.enable_http_to_https_redirect ? [1] : []`; the forward block's becomes `var.enable_http_to_https_redirect ? [] : [1]`. **Both block bodies are unchanged** — the redirect still targets port 443 with the same 301, the forward still targets `aws_lb_target_group.web`. This is a predicate swap only, which is what makes it a pure conditional restructure.

Invariant to preserve: the two predicates are exact complements of one boolean, so `aws_lb_listener.http` carries exactly one `default_action` in every configuration. Today's `certificate_arn`-keyed pair are also exact complements, so this invariant is preserved rather than introduced. Advances CH-001 and satisfies locked decision 4.

### `infra/modules/alb/main.tf` — redirect guard on `aws_lb_listener.http`

Add to `aws_lb_listener.http`:

```hcl
lifecycle {
  precondition {
    condition = !var.enable_http_to_https_redirect || var.certificate_arn != ""
    # error_message: redirect requires an HTTPS listener; set certificate_arn first
  }
}
```

Error message wording is the implementer's. Per D2, this guard covers the dead-redirect case only, never the Cloudflare loop.

### `infra/modules/alb/main.tf` — anchor the four existing rules

Delete `locals { listener_arn = ... }` (:174) entirely. Set `listener_arn = aws_lb_listener.http.arn` on all four existing rules. Nothing else about these four resources changes — not their names, not their `count` expressions, not their priorities, not their conditions, not their actions, and not `metabase_host`'s existing `lifecycle.precondition`.

| Address (unchanged) | `listener_arn` before | `listener_arn` after |
| --- | --- | --- |
| `aws_lb_listener_rule.auth_complete_to_web` (:178-195) | `local.listener_arn` | `aws_lb_listener.http.arn` |
| `aws_lb_listener_rule.api_routes` (:198-214) | `local.listener_arn` | `aws_lb_listener.http.arn` |
| `aws_lb_listener_rule.analytics_host` (:217-236) | `local.listener_arn` | `aws_lb_listener.http.arn` |
| `aws_lb_listener_rule.metabase_host` (:239-266) | `local.listener_arn` | `aws_lb_listener.http.arn` |

While `certificate_arn == ""` the before-column already evaluates to the after-column, so these four rows are the core of the zero-diff claim. Advances CH-001's "port 80 keeps its full rule set."

### `infra/modules/alb/main.tf` — HTTPS mirror rules (new, transitional)

Four new `aws_lb_listener_rule` resources, each with `listener_arn = aws_lb_listener.https[0].arn` and each an exact content mirror of its port-80 twin — same priority, same action, same conditions. Each carries a `# TODO @agent: CH-005 will remove this` comment.

| New address | `count` | Priority | Action | Condition |
| --- | --- | --- | --- | --- |
| `aws_lb_listener_rule.auth_complete_to_web_https` | `var.certificate_arn != "" ? 1 : 0` | 90 | forward `aws_lb_target_group.web` | path pattern `/auth/complete` |
| `aws_lb_listener_rule.api_routes_https` | `var.certificate_arn != "" ? 1 : 0` | 100 | forward `aws_lb_target_group.api` | paths `["/api/*", "/health", "/auth/*"]` |
| `aws_lb_listener_rule.analytics_host_https` | `var.analytics_enabled && var.certificate_arn != "" ? 1 : 0` | 50 | forward `aws_lb_target_group.analytics[0]` | host header `var.analytics_host` |
| `aws_lb_listener_rule.metabase_host_https` | `var.metabase_enabled && var.certificate_arn != "" ? 1 : 0` | 60 | forward `aws_lb_target_group.metabase[0]` | host header `var.metabase_host` |

`metabase_host_https` also duplicates the twin's `lifecycle { precondition { condition = var.metabase_host != "" ... } }`. An identical rule needs an identical guard, and the mirror is instantiated independently of its twin.

Priorities intentionally repeat the port-80 numbers rather than being renumbered. Priorities are namespaced per listener so the repetition is legal, and matching numbers let CH-005 delete one side without renumbering the other. The `_https` name suffix makes the pair relationship greppable for that cleanup.

Both live workspaces have `certificate_arn` unset, so all four counts evaluate to `0` and no instance is created. Advances CH-001's "a future HTTPS listener carries the same rules."

### `infra/modules/alb/outputs.tf`

No change. The scope permitted an edit here if needed; it is not needed. `outputs.tf` exports `alb_dns_name` and `alb_zone_id`, which the root Cloudflare DNS records consume, and neither depends on listener topology.

## Production Deploy Safety

This seam's PR targets `feat/rl412`, not `main`, so merging it does not trigger `deploy-web.yml` and does not apply anything to staging. The auto-apply fires later, when base PR #455 merges to `main`. Prod runs only on manual dispatch and is untouched by any merge in this stack.

That deferral is a reason for care, not comfort: by the time the apply happens, this seam's change is one of several in #455, and `deploy-web.yml:400-451` runs `terraform plan` and `terraform apply` consecutively with no gap or approval step. Nobody reads that plan before it applies. The zero-diff evidence must therefore be produced at this seam's Tier 3 report gate, while the change is still separable and attributable.

If #455 merges before this seam's PR, rebase `feat/rl412-ch-001-alb-redirect-decouple` onto `origin/main` and retarget the PR to `main` — at which point merging *this* PR does trigger the staging auto-apply, and the recorded operator plan evidence is the only thing standing between the diff and production infrastructure.

## Test Plan

The repository has no Terraform test framework in scope; there are no test files to add or update. Verification is a validate pass, a structural proof, and an operator-run plan.

**1. Version-pinned validate (agent-run).** From `infra/`: `terraform init -backend=false && terraform validate`, mirroring `ci.yml:380-387`. Expected: success. This **must** run under a Terraform 1.7.x binary. The bare `terraform` on this checkout's PATH is 1.5.7, below the `>= 1.7.0` floor at `infra/versions.tf:2`, and will fail on `required_version` without evaluating the seam's change. If a 1.7.x binary cannot be obtained in this checkout, do not substitute 1.5.7 and do not report its failure as a seam finding — defer this check to the infra job at `ci.yml:380-387` on the seam PR and record that CI run as the evidence.

**2. Formatting (agent-run).** `terraform fmt -check` scoped to `infra/modules/alb/main.tf` and `infra/modules/alb/variables.tf`. Expected: clean. If it reports drift on lines this seam did not touch, record the observation and leave those lines alone; reformatting untouched regions widens the diff the human must review at the Tier 3 gate.

**3. Structural zero-diff proof table (agent-authored, in the seam report).** Following the `docs/plans/2026-07-06-analytics-collector.md` seam 0022 evidence shape. One row per state address the module produces under `certificate_arn = ""` and `enable_http_to_https_redirect = false`, giving before/after existence and before/after rendered value for every attribute this seam touches. It must show: all four existing rule addresses unchanged in shape and in `listener_arn` value; `aws_lb_listener.http` carrying one `default_action` before and after, with identical body; `aws_lb_listener.https` absent before and after; all four `_https` mirror addresses absent. Note explicitly that `terraform validate` does not evaluate `lifecycle.precondition` — preconditions are plan-time — so D2's guard is asserted by construction here and confirmed only by step 4.

**4. Operator plan against both workspaces (human gate, cannot be agent-run).** `terraform plan` against the staging workspace and the prod workspace with the variable set that `deploy-web.yml:400-451` supplies. Expected in both: "No changes. Your infrastructure matches the configuration." This checkout can reach the S3 state backend and the DynamoDB lock table but holds neither the roughly thirty `-var` values nor the Stripe, Temporal, and Cloudflare provider credentials, so the agent cannot produce this. It is the operator's step at the Tier 3 `/discuss` report gate, before the final commit.

**Slow-path.** Not recommended beyond the above. The remaining meaningful signal is a real apply, which is precisely what this seam must not cause.

**Failure rule.** Any output from step 4 other than "no changes" in either workspace falsifies this plan's central claim. Do not adjust the plan output to match; stop, report, and route back for re-planning.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Rendered plan is not zero-diff in a live workspace | `deploy-web.yml:400-451` applies an unintended listener change to staging with no gap between plan and apply | Agent must confirm with user | Addressed — operator plan against both workspaces is the Tier 3 report gate (Test Plan step 4) |
| An existing rule's state address changes shape | `listener_arn` is ForceNew; Terraform destroys and recreates live routing rules | Agent must confirm with user | Addressed — D1 rejects `for_each`; no `count`/`for_each` change on the four existing rules, so no `moved` block is load-bearing |
| Redirect flag enabled with no HTTPS listener | Port 80 301s to a port 443 nothing is bound to; every request fails | Agent may decide | Addressed — `lifecycle.precondition` on `aws_lb_listener.http` (D2) |
| Redirect enabled while Cloudflare fetches the origin over plain HTTP | Infinite redirect loop for every proxied request | Agent must ask user what to do | Deferred to CH-005 — the module has no Cloudflare input and cannot express this guard (D2) |
| Mirror-rule priorities collide with port-80 priorities | Apply-time duplicate-priority error | Agent may decide | Addressed — priorities are namespaced per listener; duplication across listeners is legal |
| Verification run on the bare 1.5.7 binary | `required_version` failure misread as a seam defect, or a green result that proves nothing about CI's 1.7 | Agent must check instructions | Addressed — Test Plan step 1 pins 1.7.x or defers to `ci.yml:380-387` |
| Cross-variable `validation` used instead of the precondition | Parse failure under `terraform_version: "1.7"` in both CI and deploy | Agent may decide | Addressed — D2 rules it out on the 1.9 requirement |
| Root plumbing turns out to be required after all | Boundary stretch into `infra/main.tf`, `infra/variables.tf`, or tfvars | Agent must ask user what to do | Open — D5's decision rule: stop and re-carve, do not edit root files |

## Deferred Cleanup

The four `_https` mirror rules — `auth_complete_to_web_https`, `api_routes_https`, `analytics_host_https`, `metabase_host_https` in `infra/modules/alb/main.tf` — are transitional. They exist so that the HTTPS listener CH-002 creates is not rule-less, while port 80 simultaneously keeps its full rule set per CH-001's acceptance. Once CH-005 enables the redirect in production, port 80 serves only the 301 and its rule set becomes dead weight, at which point one side of each pair is deleted.

Each mirror block carries `# TODO @agent: CH-005 will remove this` on the line above it.

`locals.listener_arn` is deleted, not deprecated, so it leaves no cleanup debt.

## Dependencies

- Base PR #455's branch `feat/rl412` must exist to branch from and to target.
