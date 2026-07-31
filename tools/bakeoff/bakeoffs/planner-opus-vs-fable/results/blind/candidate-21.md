---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB redirect decouple and listener-rule pinning"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** default and locked decision 7: the no-live-behavior-change claim rests on a structural argument because no rendered `terraform plan` against the staging or prod workspace is obtainable in this checkout."
commit_slots: 2
checklist_ids: ["CH-001"]
branch: "feat/rl412-ch001-alb-redirect-decouple"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from `feat/rl412`, PR targets `feat/rl412`; rebase onto `origin/main` if #455 merges first."
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "The ALB module currently derives two independent behaviors from one input: `var.certificate_arn` decides both whether port 80 redirects to 443 and which listener the four `aws_lb_listener_rule` resources attach to. That coupling means the CH-002 certificate would silently flip port-80 behavior and reparent every listener rule in the same apply. This seam separates the two before any certificate exists."
summary: "Gate the port-80 redirect on a new opt-in flag, pin the existing listener rules permanently to the HTTP listener, and add certificate-gated mirror rules for the future HTTPS listener."
key_points:
  - "New `var.http_to_https_redirect_enabled` (bool, default false) is the sole control of the port-80 default action; `var.certificate_arn` no longer influences it."
  - "The four existing `aws_lb_listener_rule` addresses keep their names and gain a constant `listener_arn`; `for_each` conversion and `moved` blocks are forbidden."
  - "Zero-diff is argued structurally plus CI `terraform validate` at 1.7; a two-workspace `terraform plan` is an operator gate, not an agent-runnable check."
depends_on: []
expected_files:
  - infra/modules/alb/main.tf
  - infra/modules/alb/variables.tf
risk_flags: [alb-listener-topology, redirect-loop-hazard-precursor, listener-rule-reparenting-recreate, staging-auto-apply-on-merge]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-31"
---

# Seam Plan: 0001 - ALB redirect decouple and listener-rule pinning

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

The load balancer's decision to redirect plain HTTP traffic to HTTPS becomes an explicit on/off switch, defaulted off, instead of a side effect of installing a certificate. The same change nails the load balancer's routing rules to the plain-HTTP listener permanently and prepares a duplicate set of rules for the future HTTPS listener. This unblocks CH-002, which installs the certificate: without this seam, that certificate would silently turn on the redirect and move every routing rule at the same time. Nothing changes observably — no certificate is configured in staging or production today, so every new branch evaluates to the same result the current code already produces.

Tier 3 drivers: the risky change is the `listener_arn` argument on four `aws_lb_listener_rule` resources in `infra/modules/alb/main.tf`, which is ForceNew — a wrong value destroys and recreates the rules serving `/api/*`, `/health`, `/auth/*`, and `/auth/complete`. Blast radius if the zero-diff claim is wrong: the staging workspace applies automatically with no approval step once this code reaches `main`. Out of scope: no certificate, no DNS, no security group, no root-module or tfvars edit.

## Discovery Summary

- `var.certificate_arn` drives three separate things today: the port-80 default action (`aws_lb_listener.http`, main.tf:118-149), the existence of the HTTPS listener (`aws_lb_listener.https`, main.tf:152-171), and the listener every rule attaches to (`locals.listener_arn`, main.tf:174). Only the second is legitimate.
- `locals.listener_arn` is the reparenting hazard. It resolves to `aws_lb_listener.http.arn` today and to `aws_lb_listener.https[0].arn` the moment a certificate lands. `listener_arn` is ForceNew, so that switch destroys and recreates all four rules in one apply.
- Nothing outside `infra/modules/alb/` references `aws_lb_listener` or `aws_lb_listener_rule` addresses. `infra/modules/alb/outputs.tf` exports `alb_dns_name` and `alb_zone_id` only. The blast radius of a listener-topology change is therefore contained in the module plus the live AWS state.
- Both live workspaces leave `certificate_arn` unset. The only other occurrence is a commented sample in `infra/terraform.tfvars.example`. Every branch this seam edits is currently on its inert side.
- The module already has an in-repo precedent for plan-time guards: `aws_lb_listener_rule.metabase_host` carries `lifecycle { precondition { condition = var.metabase_host != "" ... } }` (main.tf:239-266).
- **Surprise, stale comment:** the comment block above that precondition states *"Cross-variable `validation` blocks need Terraform >= 1.9; this repo pins >= 1.5."* `infra/versions.tf:2` reads `required_version = ">= 1.7.0"`. The conclusion still holds — 1.7 is below 1.9 — but the stated pin is wrong. Correcting the comment is CH-007 work, not this seam's; see Deferred Cleanup.
- **Surprise, tooling gap:** the bare `terraform` on this checkout's PATH is 1.5.7, below the module's own `>= 1.7.0` floor. No agent in this seam can run `terraform validate` locally. CI runs it at 1.7 (`ci.yml:380-387`).

## Seam Boundary

- **Smallest slice now**: two commits inside `infra/modules/alb/`. Slot c1 adds the redirect flag and rewires the port-80 default actions plus a plan-time guard. Slot c2 pins the four existing rules to the HTTP listener, deletes `locals.listener_arn`, and adds four certificate-gated mirror rules for the HTTPS listener. Files: `infra/modules/alb/variables.tf`, `infra/modules/alb/main.tf`.
- **Checklist coverage**: contributes to CH-001. It satisfies CH-001's acceptance that "port 80 keeps its full rule set while a future HTTPS listener carries the same rules" and locked decision 4's separately-flagged opt-in.
- **Explicit non-scope**: root `infra/main.tf` and `infra/variables.tf` pass-through for the new flag; any tfvars edit; ACM or Cloudflare validation records (CH-002); enabling the redirect anywhere (CH-005); removing the mirror-rule duplication (CH-005); security groups (CH-006); docs (CH-007); `infra/modules/alb/outputs.tf`, which needs no change because no consumer reads listener addresses.
- **Why this is not smaller**: c1 alone leaves `locals.listener_arn` live, so a certificate would still reparent every rule — the redirect hazard would be fixed while the recreate hazard remained armed, and CH-002 could land in between. c2 alone leaves the port-80 default action keyed on `certificate_arn`, violating locked decision 4. Splitting further would mean shipping a module where `certificate_arn` still controls one of the two coupled behaviors, which is the exact state CH-001 exists to end. The two slots share one seam because they are one invariant.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3 — "resolution logic changes" applied to listener-rule attachment. The scope's provisional Tier 2 requires locked decision 7's exception: a seam "may argue Tier 2 if it *verifiably* changes no live behavior." The change is inert (see Zero-Diff Proof), but the word carrying the exception is *verifiably*, and the only machine check reachable from any agent session here is `terraform validate` at 1.7 in CI. Validate proves the configuration parses and type-checks. It does not render a plan, so it cannot distinguish "no diff" from "a diff I did not anticipate." A rendered `terraform plan` against the two live workspaces is unreachable: `deploy-web.yml:400-451` supplies ~30 `-var` values plus Stripe, Temporal, and Cloudflare provider credentials that this checkout does not hold, and the local binary is 1.5.7. The Tier 2 exception therefore fails on evidence, not on impact assessment. Tier 3.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before implementation, covering the declared two-slot list. Reviewer approval on the report plus a second `/discuss` human approval before the final commit and any push or PR. Intermediate slot c1 commits locally under the approved slot list; nothing is published before the report gate. See **Review Process**.
- **Risk alignment**: the matrix's two highest rows — rendered plan is not zero-diff, and rule recreation from a `for_each` conversion — are both "Agent must confirm with user." Neither is caused by bundling independent concerns; both are intrinsic to touching listener topology on a live ALB. The seam is not splittable to lower them (see Seam Boundary).
- **Precedent, and why it does not lower the tier**: `docs/plans/2026-07-06-analytics-collector.md` seam 0022 shipped an inert infra-only change on `terraform validate` plus a structural proof table, with remote-state plan checks left as operator gates. This seam copies that evidence shape. It does not copy a tier claim from it, because that seam did not touch a ForceNew attribute on rules serving live traffic.

## Design Decisions

### D1. Duplicate rule resources vs `for_each` over listeners

- **Options considered**: (a) convert each of the four `aws_lb_listener_rule` resources to `for_each` over a listener set such as `{"http", "https"}`; (b) keep the four existing resources untouched by address and add four new certificate-gated mirror resources; (c) keep one rule set and continue selecting its listener dynamically.
- **Approach chosen**: (b).
- **Rationale**: (a) changes every state address — `aws_lb_listener_rule.api_routes` becomes `aws_lb_listener_rule.api_routes["http"]` — and Terraform plans a destroy/create for the old address unless `moved` blocks map every address. That would put a rule recreation into the *first* apply, on a seam whose entire purpose is proving zero diff, and the analytics and metabase rules already carry `count`, so their current addresses are `[0]`-indexed and would need a product of count-index and listener key to map. (c) is the status quo and is exactly what makes `listener_arn` flip when a certificate lands; `lifecycle { create_before_destroy }` does not rescue it, because it changes only the order of destroy and create, not which listener the surviving rule attaches to. (b) leaves all four current addresses and their arguments byte-identical apart from one constant, adds resources whose `count` is 0 in both live workspaces, and needs no `moved` block at all. The master plan already anticipates this shape: CH-005 "removes the transitional rule duplication introduced by CH-001."

### D2. Guard against enabling the redirect with no HTTPS listener

- **Options considered**: (a) `lifecycle.precondition` on `aws_lb_listener.http` that fails the plan when the flag is on and `certificate_arn` is empty; (b) an effective-redirect local of the form `var.http_to_https_redirect_enabled && var.certificate_arn != ""`, which silently degrades to no redirect; (c) no guard, treat it as operator error.
- **Approach chosen**: (a).
- **Rationale**: (b) reintroduces the coupling this seam removes — the flag's effect would again depend on `certificate_arn`, against locked decision 4 — and it silently discards an explicit operator opt-in, which is worse than failing. (c) permits a plan that redirects port 80 to a port with no listener, producing a 301 to a closed port for every request; that failure surfaces in production traffic, not in review. (a) fails at plan time, before `deploy-web.yml` reaches its apply. `lifecycle.precondition` shipped in Terraform 1.2 and the module pins `>= 1.7.0`, so it is available. A cross-variable `validation` block on the new variable is the other natural expression of this rule and is unavailable: cross-variable `validation` shipped in 1.9, and CI installs `terraform_version: "1.7"`. That is the same constraint the metabase rule already resolved with a precondition, so (a) also matches in-module precedent.

### D3. Flag name and default

- **Options considered**: `enable_http_to_https_redirect`, `http_redirect`, `http_to_https_redirect_enabled`.
- **Approach chosen**: `http_to_https_redirect_enabled`, `type = bool`, `default = false`.
- **Rationale**: the module's two existing feature flags are `analytics_enabled` and `metabase_enabled`, so the `*_enabled` suffix is the established convention in this file. `default = false` is load-bearing, not cosmetic: root `infra/main.tf`'s `module "alb"` block passes nothing related to listeners or redirects, so a variable without a default would fail every plan immediately, and any default other than `false` would enable the redirect on the next apply.

### D4. Root-module plumbing deferred, not stretched into this seam

- **Options considered**: (a) add the flag to `infra/variables.tf` and the root `module "alb"` block now; (b) module-only, root wiring deferred to the seam that first needs to set the flag.
- **Approach chosen**: (b).
- **Rationale**: the scope's known_unknown directs a re-carve rather than a boundary stretch if root wiring proves necessary now. It does not: nothing in CH-001's acceptance requires setting the flag from the root, and `default = false` makes the module complete and inert without it. The first consumer of root plumbing is CH-005, which enables the redirect in production as a human-gated step; wiring a pass-through that no tfvars sets would add root-module diff to a seam whose zero-diff proof is its entire tier argument. No re-carve is requested.

### D5. Zero-diff evidence standard

- **Options considered**: (a) require `terraform plan` against both live workspaces before the plan gate; (b) accept CI `terraform validate` plus a structural proof table as the agent-side evidence, with the two-workspace plan as an operator gate before the Tier 3 report approval.
- **Approach chosen**: (b), resolving the scope's third known_unknown.
- **Rationale**: (a) is not executable by any agent in this seam — the deploy vars and the Stripe, Temporal, and Cloudflare provider credentials live only in `deploy-web.yml`'s environment secrets, and the local binary is 1.5.7 against a `>= 1.7.0` floor. Blocking the plan gate on an unreachable command stalls the seam. (b) matches the analytics-collector seam 0022 precedent and puts the one check that can actually falsify the claim in front of the human who can run it. **Decision rule if the operator declines to run it**: the human approves the report against the structural table alone and explicitly accepts the residual, and the residual is recorded in the report's follow-ups. The plan does not silently downgrade the evidence.

## Proposed Code Changes

### `infra/modules/alb/variables.tf` — CH-001

Add one variable.

```hcl
variable "http_to_https_redirect_enabled" {
  type    = bool
  default = false
}
```

The description must state three things: the flag is independent of `certificate_arn`; enabling it requires `certificate_arn` to be set; and enabling it while the fronting CDN fetches the origin over plain HTTP produces an infinite redirect loop, which is CH-005's gate. No `validation` block — see D2.

### `infra/modules/alb/main.tf` — CH-001

**`aws_lb_listener.http` (:118-149).** Rekey both `dynamic "default_action"` blocks off the new flag. The redirect block's `for_each` becomes `var.http_to_https_redirect_enabled ? [1] : []`. The forward block's `for_each` becomes `var.http_to_https_redirect_enabled ? [] : [1]`. Both block bodies are unchanged: the 301 redirect to port 443, and the forward to `aws_lb_target_group.web`. Exactly one of the two renders under every input, because the two `for_each` expressions are negations of a single bool.

Add a `lifecycle.precondition` to this resource per D2:

```hcl
condition = !var.http_to_https_redirect_enabled || var.certificate_arn != ""
```

The `error_message` names both variables and states that CH-005 owns enabling the redirect.

**`locals` (:174).** Delete `listener_arn`. It is the reparenting mechanism (D1) and, once the four rules carry a constant listener, it has no remaining reader. Locals hold no state address, so removal cannot produce a plan diff.

**The four existing `aws_lb_listener_rule` resources (:178-266).** For `auth_complete_to_web`, `api_routes`, `analytics_host`, and `metabase_host`, replace `listener_arn = local.listener_arn` with `listener_arn = aws_lb_listener.http.arn`. Change nothing else. Resource names, `count` expressions, priorities 90/100/50/60, actions, conditions, and the metabase `lifecycle.precondition` all stay as they are.

**Four new mirror rules.** Add `auth_complete_to_web_https`, `api_routes_https`, `analytics_host_https`, and `metabase_host_https`, each with `listener_arn = aws_lb_listener.https[0].arn` and each mirroring its twin's priority, action, and conditions exactly. Priorities repeat 90, 100, 50, and 60 because listener-rule priorities are namespaced per listener. `count` expressions:

| Mirror resource | `count` |
| --- | --- |
| `auth_complete_to_web_https` | `var.certificate_arn != "" ? 1 : 0` |
| `api_routes_https` | `var.certificate_arn != "" ? 1 : 0` |
| `analytics_host_https` | `var.certificate_arn != "" && var.analytics_enabled ? 1 : 0` |
| `metabase_host_https` | `var.certificate_arn != "" && var.metabase_enabled ? 1 : 0` |

The `certificate_arn != ""` conjunct is required on all four: it is the same predicate that gates `aws_lb_listener.https`, so without it the mirrors would reference `aws_lb_listener.https[0].arn` when that instance does not exist. `metabase_host_https` carries the same `lifecycle.precondition` on `var.metabase_host != ""` as its twin, so the guard cannot be bypassed by traffic arriving on the HTTPS listener. Each mirror carries `# TODO @agent: CH-005 will remove this transitional duplicate rule`. Do not copy the stale Terraform-version comment onto the mirrors (see Deferred Cleanup).

### Invariants

The implementer must hold all five. The reviewer checks the diff against them.

- **I1** — the four existing rule resources keep their exact current addresses. No `for_each`, no rename, no `moved` block anywhere in the module.
- **I2** — no `listener_arn` expression in the module references `var.certificate_arn` or `var.http_to_https_redirect_enabled`. Each rule's listener is a constant per resource.
- **I3** — the port-80 default action is a function of `var.http_to_https_redirect_enabled` alone. `var.certificate_arn` may appear only in `aws_lb_listener.https`, the four mirror `count` expressions, and the port-80 precondition.
- **I4** — each mirror is action-, condition-, priority-, and precondition-identical to its port-80 twin, and exists only when a certificate is set.
- **I5** — with `certificate_arn == ""` and `http_to_https_redirect_enabled == false`, the rendered plan is empty.

### Zero-Diff Proof

Both live workspaces leave `certificate_arn` unset and cannot set the new flag, because root does not pass it. Under those inputs:

| Expression | Before | After | Rendered result |
| --- | --- | --- | --- |
| port-80 redirect `for_each` | `var.certificate_arn != "" ? [1] : []` → `[]` | `var.http_to_https_redirect_enabled ? [1] : []` → `[]` | absent, both |
| port-80 forward `for_each` | `var.certificate_arn == "" ? [1] : []` → `[1]` | `var.http_to_https_redirect_enabled ? [] : [1]` → `[1]` | present, both |
| `aws_lb_listener.https` `count` | `0` | unchanged | absent, both |
| four rules' `listener_arn` | `local.listener_arn` → `aws_lb_listener.http.arn` | `aws_lb_listener.http.arn` | same ARN, both |
| four mirrors' `count` | n/a | `0` | absent |
| `locals.listener_arn` | defined | deleted | no state address either way |
| port-80 precondition | n/a | `!false \|\| …` → true | passes |

Every row is unchanged or absent. No row changes a ForceNew attribute's value.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Add `http_to_https_redirect_enabled`; rekey both port-80 `default_action` blocks off it; add the port-80 precondition | `infra/modules/alb/variables.tf`; `infra/modules/alb/main.tf` `aws_lb_listener.http` | `terraform fmt -check -recursive infra/modules/alb` |
| c2 | Pin four rules to `aws_lb_listener.http.arn`; delete `locals.listener_arn`; add four certificate-gated mirror rules | `infra/modules/alb/main.tf` `locals`, four `aws_lb_listener_rule` resources, four new `*_https` resources | `terraform fmt -check -recursive infra/modules/alb && ! grep -q "local\.listener_arn" infra/modules/alb/main.tf` |

Slot checks are commit-local smoke gates per **Verification Policy**. They are deliberately not `terraform validate`: the bare `terraform` on this checkout's PATH is 1.5.7 and the configuration requires `>= 1.7.0`, so `validate` cannot run here and a slot row promising it would fail every time. `terraform fmt` is syntax-level and version-tolerant. c2's `grep` asserts I2's deletion directly.

## Production Deploy Safety

Per **Branching Strategy**, this seam's branch cuts from `feat/rl412` and its PR targets `feat/rl412`, so merging it does not reach `main` and does not trigger `deploy-web.yml`. The auto-apply exposure lands later: merging `main` runs `deploy-web.yml` against the staging workspace automatically, and `deploy-web.yml:400-451` runs `terraform plan` and `terraform apply` consecutively with no gap or approval step between them. There is therefore no point after that merge at which a human inspects the plan.

Consequences the reviewer should hold this plan to:

- The operator's two-workspace `terraform plan` gate (D5) must complete before PR #455 merges to `main`, not merely before this seam's PR merges into `feat/rl412`.
- This seam performs no apply and no push before the Tier 3 report gate.
- Prod runs only on manual dispatch, so prod exposure remains human-initiated regardless.

## Test Plan

No test files are added. The module has no Terraform test suite, and CI's infra job (`ci.yml:380-387`) runs `terraform init -backend=false && terraform validate` only. Introducing a `terraform test` harness would exceed the scope's "pure conditional restructure" boundary and would add its own diff to a zero-diff seam.

Verification, in order, per **Verification Policy**:

1. `terraform fmt -check -recursive infra/modules/alb` — agent-runnable here.
2. `! grep -q "local\.listener_arn" infra/modules/alb/main.tf` — asserts I2.
3. `git diff` review of `infra/modules/alb/main.tf` against I1 through I4, confirming the four existing rule resources differ by exactly one argument each and that no `moved` block appears.
4. The Zero-Diff Proof table above, re-derived by the verifier from the final diff rather than copied from this plan.
5. CI green on the seam PR — this is the authoritative `terraform validate` at 1.7 and the only place it runs. A red infra job blocks the report gate.

**Operator gate, not agent-runnable**: `terraform plan` in the staging workspace and the prod workspace from an environment holding the `deploy-web.yml:400-451` vars and provider credentials, each expected to report no changes. Its transcript feeds the Tier 3 human approval per D5.

Slow-path verification is not recommended and no additional slow path exists for this module.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Rendered plan is not empty in a live workspace, e.g. from pre-existing state drift | Staging applies a listener change with no approval step once the branch reaches `main` | Agent must confirm with user | Addressed — Zero-Diff Proof, D5 operator gate, and the Production Deploy Safety sequencing |
| Implementer converts the four rules to `for_each` for symmetry with the mirrors | All four rules destroyed and recreated; `/api/*`, `/health`, `/auth/*`, `/auth/complete` fail during the gap | Agent must check instructions | Addressed — I1 and D1 |
| Redirect flag enabled while `certificate_arn` is empty | Port 80 returns 301 to a port with no listener; every request fails | Agent must confirm with user | Addressed — D2 precondition |
| Redirect enabled while the Cloudflare zone still fetches the origin over plain HTTP | Infinite redirect loop for every proxied request | Agent must ask user what to do | Deferred to CH-005 — the module has no Cloudflare provider and receives no input describing zone state, so it cannot assert this locally |
| Mirror rule priorities collide with the port-80 rules | Apply fails on duplicate priority | Agent may decide | Addressed — listener-rule priorities are namespaced per listener, so 50/60/90/100 may repeat on the HTTPS listener |
| `metabase_host_https` omits the twin's precondition | An empty `var.metabase_host` produces an invalid host-header rule at apply instead of failing at plan | Agent may decide | Addressed — I4 |
| Implementer edits `infra/versions.tf` to make local `terraform` 1.5.7 work | Version floor lowered repo-wide, outside the boundary, and CI still runs 1.7 | Agent must check instructions | Addressed — `infra/versions.tf` is out of boundary; `validate` is CI's job per Test Plan step 5 |
| The stale in-file comment is copied onto the new mirror rules | A second wrong version claim spreads before CH-007 can fix the first | Agent may decide | Addressed — Proposed Code Changes forbids copying it; see Deferred Cleanup |

## Deferred Cleanup

- **Four `*_https` mirror rules** in `infra/modules/alb/main.tf`. Needed now because CH-001's acceptance requires port 80 to keep its full rule set while a future HTTPS listener carries the same rules, and because the alternative — one rule set that switches listeners — is the recreate hazard this seam removes (D1). Each carries `# TODO @agent: CH-005 will remove this transitional duplicate rule`. CH-005 removes them when it enables the redirect and drops the port-80 rule set.
- **Stale Terraform-version comment** above `aws_lb_listener_rule.metabase_host`, claiming the repo pins `>= 1.5` while `infra/versions.tf:2` reads `>= 1.7.0`. Not corrected here: it is a comment-only fix with no bearing on CH-001's behavior, and every edit to this file enlarges the diff the zero-diff argument must cover. Route to CH-007 (docs).

## Dependencies

- PR #455 must exist with its handoff recorded, since this seam's branch cuts from `feat/rl412` per **Branching Strategy**.
