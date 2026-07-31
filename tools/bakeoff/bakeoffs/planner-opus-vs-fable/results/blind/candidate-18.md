---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB redirect opt-in flag and per-listener rule placement"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** because the diff edits live ALB listener and listener-rule resources whose next apply is an unattended staging apply, and the no-behavior-change claim cannot be proven by a plan in this checkout."
checklist_ids: ["CH-001"]
branch: "feat/rl412-ch001-alb-redirect-flag"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from feat/rl412, PR targets feat/rl412; rebase onto origin/main if #455 merges first"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "The ALB module currently derives both the port-80 redirect and the listener that carries every listener rule from certificate_arn, so the first certificate to land would flip port 80 to a 301 and reparent all four rules in the same apply. This seam separates those two behaviors from certificate presence before CH-002 introduces a certificate."
summary: "Gate the port-80 redirect on a new opt-in module flag and bind the existing listener rules permanently to the port-80 listener, with duplicate rules created on the HTTPS listener when a certificate exists."
key_points:
  - "New module variable enable_http_https_redirect, default false, is the sole control over the port-80 default action; certificate_arn no longer influences it."
  - "Existing rule resource addresses are frozen and rebound to aws_lb_listener.http.arn; four count-gated *_https duplicates are added, which CH-005 removes."
  - "Zero-diff is argued structurally and checked with terraform validate under 1.7; the workspace plan is an operator gate, not an agent step."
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

# Seam Plan: 0001 - ALB redirect opt-in flag and per-listener rule placement

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

The load balancer's HTTP-to-HTTPS redirect becomes an explicit opt-in switch that is off, instead of something a TLS certificate turns on as a side effect. The same change pins today's routing rules to the plain-HTTP entrypoint so they cannot silently move to a future HTTPS entrypoint. This unblocks CH-002, which adds a certificate, by removing the redirect-loop hazard that a certificate would otherwise trigger while the CDN still fetches the origin over plain HTTP. Nothing changes observably: the switch defaults off and no environment sets it, so both live environments keep serving exactly the traffic they serve today.

The risky change is that this diff edits `aws_lb_listener.http` and all four `aws_lb_listener_rule` resources in `infra/modules/alb/main.tf`, whose `listener_arn` is ForceNew. The single entry carrying it is Proposed Code Changes item 3, the rebinding of `listener_arn` from `local.listener_arn` to `aws_lb_listener.http.arn`. Blast radius if the argument is wrong: the four rules are destroyed and recreated on the staging ALB during an unattended apply, dropping `/api/*`, `/health`, `/auth/*`, and `/auth/complete` routing for the recreate window. Out of scope: any certificate, any Cloudflare or DNS resource, any root-module or tfvars edit, and enabling the redirect anywhere.

## Discovery Summary

- `certificate_arn` is load-bearing three times over in `infra/modules/alb/main.tf`: it gates the port-80 redirect at :118-149, it gates the HTTPS listener at :152-171, and through `local.listener_arn` at :174 it decides which listener owns every rule at :178-266. CH-001 must break the first and third couplings without touching the second.
- `local.listener_arn` is the reparenting mechanism. The moment `certificate_arn` becomes non-empty, all four rules see a changed ForceNew `listener_arn` and port 80 is left with no rules at all.
- `local.listener_arn` is module-internal. No file outside `infra/modules/alb/` references `aws_lb_listener` or `aws_lb_listener_rule` addresses, and `infra/modules/alb/outputs.tf` exports only `alb_dns_name` and `alb_zone_id`, so the local can be deleted without an external break.
- Surprise: the shared comment block above `aws_lb_listener_rule.metabase_host` states "this repo pins >= 1.5", but `infra/versions.tf:2` reads `required_version = ">= 1.7.0"`. The comment is stale. Its conclusion still holds, because cross-variable `validation` shipped in Terraform 1.9 and 1.7 is below that floor. The comment itself is left alone; correcting it is docs surface owned by CH-007.
- Surprise: the bare `terraform` on this checkout's PATH is 1.5.7, which is below the `infra/versions.tf:2` floor. No verification step for this seam can run on it.
- `certificate_arn` is unset in `infra/environments/staging/terraform.tfvars` and `infra/environments/prod/terraform.tfvars`, so the redirect branch and the HTTPS listener are both inert in both live workspaces today.

## Seam Boundary

- **Smallest slice now**: in `infra/modules/alb/` only — add `variable "enable_http_https_redirect"` to `variables.tf`; re-key the two `dynamic "default_action"` blocks on `aws_lb_listener.http` to that variable; add a `lifecycle.precondition` to `aws_lb_listener.http`; delete `locals.listener_arn`; set `listener_arn = aws_lb_listener.http.arn` on the four existing rules; add four `*_https` rule duplicates gated on `var.certificate_arn != ""`. One commit.
- **Checklist coverage**: CH-001. This seam completes CH-001's acceptance that port 80 keeps its full rule set while a future HTTPS listener carries the same rules.
- **Explicit non-scope**: ACM certificates and Cloudflare validation records, which are CH-002; root `infra/main.tf` and `infra/variables.tf` pass-through and any tfvars flag flip; enabling the redirect in any environment and removing the `*_https` duplication, both CH-005; security-group changes, CH-006; documentation, CH-007. `infra/modules/alb/outputs.tf` is not edited, because nothing new here is consumed outside the module.
- **Why this is not smaller**: the flag alone would leave `local.listener_arn` intact, so the reparenting destroy/create would still fire on the CH-002 certificate and port 80 would still lose its rules. The rebinding alone would leave the redirect keyed to `certificate_arn`, contradicting locked decision 4. Both halves are the single guarantee "a certificate changes nothing about port 80", and splitting them ships an intermediate commit that fails CH-001's acceptance while claiming it.

## Tier Rationale and Gates

- **Tier evidence**: the surface is live infrastructure code for ALB listeners and listener rules. The scope proposed Tier 2 on the ground that the rendered plan is unchanged. That argument is structurally correct and is set out in the Test Plan proof table, but locked decision 7 grants Tier 2 only to a seam that *verifiably* changes no live behavior, and this checkout cannot produce that verification: `deploy-web.yml:400-451` supplies roughly thirty `-var` values plus Stripe, Temporal, and Cloudflare provider credentials that this checkout does not have, so no faithful `terraform plan` against either workspace is reproducible here. Under **Approval Tiers**' "if unsure, default Tier 3", an unproven no-op on ForceNew resources is Tier 3.
- **Why the tier matters here and not on precedent**: `docs/plans/2026-07-06-analytics-collector.md` seam 0022 shipped an inert infra-only seam on `terraform validate` plus a structural proof table. That precedent governs *what evidence is achievable*, and this plan reuses it. It does not govern the gate, because merging to `main` triggers `deploy-web.yml` against the staging workspace automatically and that workflow runs `terraform plan` and `terraform apply` consecutively with no gap or approval step between them. A wrong structural argument therefore reaches a live ALB with no human between the plan output and the apply. The human gate is the only place a person sees the change before that.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before implementation; report-reviewer approval plus a `/discuss` human approval before the final commit and any publication, per **Review Process**. Verification is required at every tier per **Verification Policy**; the commands are in the Test Plan.
- **Risk alignment**: the matrix's top row is the destroy/create of all four rules during the unattended staging apply. That is one concern, not bundled independent concerns, so the tier is not an artifact of an oversized seam. Every other row is Addressed by a pinned expression or Deferred to the checklist item that owns it.

## Design Decisions

### 1. What controls the port-80 default action

- **Options considered**: (a) a new bool `var.enable_http_https_redirect` as the sole control; (b) the same flag ANDed with `var.certificate_arn != ""`, so the redirect silently stays off until a certificate exists; (c) a string enum such as `port_80_action = "forward" | "redirect"`.
- **Approach chosen**: (a). The redirect `dynamic "default_action"` is keyed `for_each = var.enable_http_https_redirect ? [1] : []` and the forward block is keyed `for_each = var.enable_http_https_redirect ? [] : [1]`. `var.certificate_arn` appears in neither expression.
- **Rationale**: locked decision 4 requires that enabling a certificate never implicitly change port-80 behavior, and (b) preserves exactly that coupling in mirror image — under (b) the operator sets the flag, nothing happens, and the behavior change lands later when an unrelated certificate variable is filled in. That is the same class of surprise CH-001 exists to delete. (c) carries no information (a) lacks, and it would force a string-comparison rewrite of both dynamic blocks and a validation for the invalid third value, enlarging a diff whose entire defensibility rests on being small. The mutually exclusive `for_each` pair is retained from the existing structure rather than replaced, so the rendered `default_action` count stays exactly one for every combination of flag and certificate.

### 2. Guarding "redirect on, no HTTPS listener"

- **Options considered**: (a) a cross-variable `validation` block on `enable_http_https_redirect` referencing `certificate_arn`; (b) a `lifecycle.precondition` on `aws_lb_listener.http`; (c) no guard, treating the misconfiguration as the operator's problem; (d) silently suppress the redirect when no certificate exists, which is Decision 1 option (b).
- **Approach chosen**: (b), a `lifecycle.precondition` on `aws_lb_listener.http` with condition `!var.enable_http_https_redirect || var.certificate_arn != ""` and an error message naming both variables.
- **Rationale**: (a) is unavailable — cross-variable `validation` shipped in Terraform 1.9 and `infra/versions.tf:2` pins `>= 1.7.0` with CI on `terraform_version: "1.7"`. `lifecycle.precondition` shipped in 1.2 and is therefore available, and the module already uses exactly this workaround on `aws_lb_listener_rule.metabase_host` for the same cross-variable reason, so (b) follows an in-file precedent rather than introducing a pattern. (c) leaves a configuration in which every port-80 request 301s to a port with no listener, which is a total outage of the plain-HTTP path and a silent one. (d) is rejected under Decision 1: a suppressed redirect makes the flag lie about its own state, and it re-couples port-80 behavior to certificate presence.
- **Known limit**: preconditions are evaluated at plan and apply time, not by `terraform validate`. This seam therefore verifies that the precondition parses and resolves its references, not that it fires. It cannot fire in either live workspace, because both leave the flag at its default.

### 3. How port 80 keeps its rules while a future HTTPS listener carries the same rules

This is the scope's open "planner decision" and the seam's whole risk.

- **Options considered**: (a) convert each of the four rules to `for_each` over a listener map, producing one instance per active listener; (b) keep the four existing rule resources at their current addresses, bind them statically to `aws_lb_listener.http.arn`, and add four separate `*_https` rule resources gated on certificate presence; (c) leave `local.listener_arn` in place and accept the reparenting when a certificate lands; (d) as (c) but add `lifecycle { create_before_destroy }` to the rules.
- **Approach chosen**: (b). `local.listener_arn` at :174 is deleted. `auth_complete_to_web`, `api_routes`, `analytics_host`, and `metabase_host` keep their resource names, their `count` expressions, their priorities 90, 100, 50, and 60, their conditions, and metabase's `lifecycle.precondition`, changing only `listener_arn` to `aws_lb_listener.http.arn`. Four new resources `auth_complete_to_web_https`, `api_routes_https`, `analytics_host_https`, and `metabase_host_https` mirror them against `aws_lb_listener.https[0].arn`.
- **Rationale**: (a) changes the state address of every rule — `aws_lb_listener_rule.api_routes` becomes `aws_lb_listener_rule.api_routes["http"]` — and Terraform plans a destroy and create for each old address unless `moved` blocks map all of them, including the `[0]` index forms of the two `count`-gated rules. That trades a clean structural zero-diff argument for a `moved`-block correctness argument that this checkout cannot plan-test, on resources where being wrong means the rules are actually destroyed. (b) leaves every existing address untouched and every existing attribute value untouched, because with `certificate_arn` unset `local.listener_arn` already evaluates to `aws_lb_listener.http.arn` in both live workspaces — the substitution is textual, not semantic. (c) is the hazard CH-001 exists to remove: `listener_arn` is ForceNew, so the certificate apply destroys and recreates all four rules and simultaneously strips port 80 of its rule set, silently demoting `/api/*` and `/auth/*` to the port-80 default forward to `aws_lb_target_group.web`. (d) does not help: `create_before_destroy` reorders the destroy and the create and does not change which listener the surviving rule is attached to, so the port-80 rule set is still emptied. The duplication (b) introduces is not accidental — the scope names removing transitional rule duplication as CH-005 cleanup, so the duplication is the expected shape of CH-001's output.
- **Priority collision**: none. ALB listener-rule priorities are namespaced per listener, so the HTTPS copies reuse 90, 100, 50, and 60 unchanged. The implementer must not renumber them; identical numbers across the two listeners are what makes the CH-005 deletion a pure removal.

### 4. Root-module plumbing lands in CH-005, not here

- **Options considered**: (a) add `variable "enable_http_https_redirect"` to `infra/variables.tf` and pass it through the root `module "alb"` block now; (b) leave the root untouched and let the module default supply `false`.
- **Approach chosen**: (b). No file outside `infra/modules/alb/` is edited.
- **Rationale**: this resolves the scope's first known unknown, and the answer is "defer", so no re-carve is required. The root `module "alb"` block passes nothing related to listeners or redirects today, and an unset optional module variable takes its `false` default, so root plumbing buys no behavior in this seam. It does buy risk: a new root variable would have to be added to the roughly thirty `-var` values `deploy-web.yml:400-451` supplies, or be left unsupplied, and getting that wrong touches the deploy path this seam is trying not to disturb. CH-005 is the human-gated item that actually enables the redirect, so the plumbing and the flip belong to it as one reviewable unit.

## Proposed Code Changes

All changes are in `infra/modules/alb/`. All advance CH-001.

### 1. `infra/modules/alb/variables.tf` — new variable

```hcl
variable "enable_http_https_redirect" {
  description = "Opt in to the port-80 HTTP->HTTPS 301 redirect. Independent of certificate_arn. Requires certificate_arn to be set."
  type        = bool
  default     = false
}
```

The `false` default is the zero-diff guarantee for both live workspaces and must not be changed by this seam or by any later seam other than CH-005.

### 2. `infra/modules/alb/main.tf` — `aws_lb_listener.http` at :118-149

- Redirect `dynamic "default_action"`: `for_each` becomes `var.enable_http_https_redirect ? [1] : []`. The 301-to-443 body is unchanged.
- Forward `dynamic "default_action"`: `for_each` becomes `var.enable_http_https_redirect ? [] : [1]`. The forward to `aws_lb_target_group.web` is unchanged.
- Add a `lifecycle` block with `precondition { condition = !var.enable_http_https_redirect || var.certificate_arn != "" }` and an error message naming `enable_http_https_redirect` and `certificate_arn`.
- Invariant: the two `for_each` expressions are exact complements, so exactly one `default_action` renders for every input combination. An implementer who writes two independently-truthy conditions breaks the resource.

### 3. `infra/modules/alb/main.tf` — delete `locals.listener_arn` at :174 and rebind the four rules at :178-266

- Delete the `locals` block containing `listener_arn`. It has no other reader inside or outside the module.
- `aws_lb_listener_rule.auth_complete_to_web`, `.api_routes`, `.analytics_host`, and `.metabase_host` each set `listener_arn = aws_lb_listener.http.arn`.
- Nothing else on these four resources changes: not the resource names, not `count` on `analytics_host` and `metabase_host`, not priorities 90, 100, 50, and 60, not the path patterns `/auth/complete` and `["/api/*", "/health", "/auth/*"]`, not the host-header conditions, not `metabase_host`'s `lifecycle.precondition` on `var.metabase_host != ""`.
- Invariant: no `moved` block is added, because no state address changes. A `moved` block appearing in the diff is a signal that the implementer restructured something this plan did not authorize.

### 4. `infra/modules/alb/main.tf` — four new HTTPS-side rules

Added after the existing rules. Each mirrors its port-80 counterpart's actions, conditions, and priority, and differs only in `listener_arn` and `count`:

| New resource | `count` | `listener_arn` | Priority | Mirrors |
| --- | --- | --- | --- | --- |
| `aws_lb_listener_rule.auth_complete_to_web_https` | `var.certificate_arn != "" ? 1 : 0` | `aws_lb_listener.https[0].arn` | 90 | `auth_complete_to_web` |
| `aws_lb_listener_rule.api_routes_https` | `var.certificate_arn != "" ? 1 : 0` | `aws_lb_listener.https[0].arn` | 100 | `api_routes` |
| `aws_lb_listener_rule.analytics_host_https` | `var.certificate_arn != "" && var.analytics_enabled ? 1 : 0` | `aws_lb_listener.https[0].arn` | 50 | `analytics_host` |
| `aws_lb_listener_rule.metabase_host_https` | `var.certificate_arn != "" && var.metabase_enabled ? 1 : 0` | `aws_lb_listener.https[0].arn` | 60 | `metabase_host` |

- The `count` predicate leads with `var.certificate_arn != ""`, the same expression that gates `aws_lb_listener.https`, so a rule can never reference `aws_lb_listener.https[0]` when the listener does not exist.
- `metabase_host_https` carries the same `lifecycle.precondition` on `var.metabase_host != ""` as its counterpart, so the two copies fail the same way rather than diverging.
- `analytics_host_https` and `metabase_host_https` forward to `aws_lb_target_group.analytics[0]` and `aws_lb_target_group.metabase[0]` respectively, the same target groups their counterparts use. No new target group is created.
- All four are inert in both live workspaces today, because `certificate_arn` is unset in both tfvars files.

### 5. `infra/modules/alb/main.tf` — nothing else changes

`aws_lb.main`, `aws_lb_listener.https`, all four `aws_lb_target_group` resources, and the stale ">= 1.5" comment above `metabase_host` are untouched. `infra/modules/alb/outputs.tf` is untouched.

## Production Deploy Safety

- This seam's PR targets `feat/rl412`, not `main`, so merging it triggers no deploy. `deploy-web.yml` runs against staging only on a merge to `main`.
- The apply this change eventually reaches is the automatic staging run when base PR #455 merges to `main`. That run executes `terraform plan` and `terraform apply` consecutively with no approval step between them, so there is no post-merge point at which a human inspects the plan.
- Operator gate before #455 merges to `main`: run `terraform plan` against the staging workspace with the deploy workflow's variable set and confirm "No changes". This plan cannot run that check — this checkout reaches the S3 state backend and the DynamoDB lock table but has neither the `-var` values nor the Stripe, Temporal, and Cloudflare provider credentials `deploy-web.yml:400-451` supplies. This mirrors seam 0022 of `docs/plans/2026-07-06-analytics-collector.md`, which left remote-state plan checks as operator gates.
- Prod runs only on manual dispatch, so prod exposure is a separate deliberate act and is not gated by this seam.
- No rollback tooling is needed: reverting the commit restores byte-identical rendered configuration, because the default leaves every new branch inert.

## Test Plan

Terraform version constraint applies to every command below: `infra/versions.tf:2` requires `>= 1.7.0` and CI pins `terraform_version: "1.7"`, while the bare `terraform` on this checkout's PATH is 1.5.7. Every command must be run with a `>= 1.7.0` binary. If no such binary is available in the implementer's environment, stop and report it — do not relax `required_version`, and do not report results from 1.5.7.

Commands, in order:

1. `terraform fmt -check -recursive infra/modules/alb` — expected: clean.
2. `cd infra && terraform init -backend=false && terraform validate` — expected: "Success". This mirrors `.github/workflows/ci.yml:380-387` exactly and is the gate CI will re-run.
3. `git diff --stat` — expected: exactly `infra/modules/alb/main.tf` and `infra/modules/alb/variables.tf`, no other paths.
4. `git diff` address audit — expected: the strings `aws_lb_listener_rule.auth_complete_to_web`, `.api_routes`, `.analytics_host`, and `.metabase_host` appear only as unchanged resource declarations, no `moved` block appears anywhere, and no `for_each` is introduced on any `aws_lb_listener_rule`.

No new automated test is added. There is no Terraform test harness in this repository's CI: the infra job runs `validate` only.

Required artifact — structural zero-diff proof table in the seam report, one row per resource address that this diff touches or introduces, with these columns: address, gate expression after the change, expression value under the live inputs `certificate_arn = ""` and `enable_http_https_redirect` unset, rendered presence before the change, rendered presence after the change. Every row must show identical before and after presence, and the four existing rule rows must additionally show `listener_arn` resolving to `aws_lb_listener.http.arn` both before and after. This table is the evidence the human gate reads in place of a plan.

Explicit verification limits to state in the report:

- `terraform validate` does not evaluate `lifecycle.precondition`, so Decision 2's guard is proven to parse and resolve references, not proven to fire.
- No configuration in this repository sets `enable_http_https_redirect = true`, so the redirect branch and all four `*_https` rules are unexercised by any runnable check in this seam. They are first exercised by CH-005.
- Slow-path verification is not recommended and is not available: the workspace `terraform plan` is the only meaningful deeper check and it is an operator gate, per Production Deploy Safety.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| The structural zero-diff argument is wrong and the staging apply after #455 merges is not a no-op | All four listener rules destroyed and recreated on the live staging ALB with no human between plan and apply; `/api/*`, `/health`, `/auth/*`, and `/auth/complete` unrouted for the recreate window | Agent must confirm with user | Addressed — Tier 3 human gate, proof table, operator plan gate before base merge |
| Implementer converts the rules to `for_each` or renames them for symmetry with the `*_https` copies | Every rule's state address changes; Terraform plans destroy/create for all four unless `moved` blocks cover every address including the `[0]` forms | Agent may decide | Addressed — names, `count`, and addresses frozen in Proposed Code Changes item 3; the diff audit in Test Plan step 4 catches it |
| Implementer keeps `var.certificate_arn` in the redirect `for_each`, ANDed with the new flag | Locked decision 4 violated; a certificate still implicitly changes port-80 behavior, and CH-001 does not actually remove the hazard | Agent must check instructions | Addressed — Decision 1 pins both `for_each` expressions verbatim |
| `enable_http_https_redirect = true` with `certificate_arn` unset | Every port-80 request 301s to port 443, where no listener exists; total loss of the plain-HTTP path | Agent may decide | Addressed — `lifecycle.precondition` on `aws_lb_listener.http` per Decision 2 |
| The redirect is enabled while the Cloudflare zone still fetches the origin over plain HTTP | Infinite redirect loop for every proxied request | Agent must ask user what to do | Deferred to CH-005 — the ALB module has no Cloudflare provider and receives no input describing zone state, so this seam cannot detect the condition; the `false` default is the only defense available here |
| Verification run on the checkout's 1.5.7 `terraform` | `init` fails against `required_version = ">= 1.7.0"`, or a partial result is reported as a pass | Agent may decide | Addressed — Test Plan requires a `>= 1.7.0` binary and forbids reporting 1.5.7 results |
| HTTPS-side copies collide with port-80 priorities | Believed collision triggers an unnecessary renumbering that makes the CH-005 deletion a behavior change instead of a removal | Agent may decide | Addressed — priorities are namespaced per listener; Decision 3 pins the numbers as identical |

## Deferred Cleanup

The four `*_https` rules in `infra/modules/alb/main.tf` are transitional. They exist only so that the port-80 rule set and a future HTTPS rule set can coexist across the CH-002 certificate landing; once CH-005 enables the redirect in production, port 80 serves only a 301 and its four original rules become dead weight. CH-005 removes one of the two sets.

Requires a `# TODO @agent: CH-005 will remove this transitional rule duplication` comment immediately above the first `*_https` rule resource.

## Dependencies

- Branch `feat/rl412` and PR #455 must exist before this seam's branch is cut, per the stacked PR shape in front matter.
- No prior seam. No migration, no external service, no state change is required first.
