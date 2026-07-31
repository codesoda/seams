---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB redirect decouple: explicit opt-in flag, port-80 rules pinned"
tier: 2
tier_rationale: "Tier 2 per locked decision 7: the seam verifiably changes no live behavior — certificate_arn is unset in both workspaces, the new flag defaults false, and no existing state address or rendered attribute changes."
commit_slots: 1
checklist_ids: ["CH-001"]
branch: "feat/rl412-0001-alb-redirect-decouple"
pr_strategy: "stacked on PR #455"
seam_pr_shape: stacked_pr
merge_strategy: "Stack on PR #455 — branch from feat/rl412, PR targets feat/rl412; rebase onto origin/main if #455 merges first"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "Today the ALB module couples the port-80 redirect and listener-rule placement to certificate_arn presence, so landing a certificate in CH-002 would silently flip port-80 behavior and reparent every listener rule; this seam removes that coupling before any cert exists."
summary: "Gate the port-80 HTTP→HTTPS redirect behind a new http_redirect_enabled flag and pin all listener rules to the port-80 listener with conditional HTTPS-side duplicates, with zero rendered diff in both live workspaces."
key_points:
  - "New module variable http_redirect_enabled (default false) becomes the sole control of the port-80 redirect; certificate_arn no longer influences port-80 default actions."
  - "local.listener_arn is deleted; the four existing rules pin to aws_lb_listener.http.arn and gain HTTPS-side duplicate resources gated on certificate_arn, avoiding any state-address migration."
  - "Zero-diff proof follows the seam 0022 precedent: module-scoped and CI terraform validate plus a structural proof table; remote-workspace plans are an operator gate."
depends_on: []
expected_files:
  - infra/modules/alb/main.tf
  - infra/modules/alb/variables.tf
risk_flags: [alb-listener-topology, redirect-loop-hazard-precursor, listener-rule-reparenting-recreate, staging-auto-apply-on-merge]
requires_human_approval: false
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-24"
---

# Seam Plan: 0001 - ALB redirect decouple: explicit opt-in flag, port-80 rules pinned

Front matter above is the skim index; sections below are the full reviewable body.

## Human Summary

Relay's load balancer is wired so that adding an HTTPS certificate would automatically start redirecting all plain-HTTP traffic and move every routing rule onto the new HTTPS listener. Because the CDN in front of relay still fetches the origin over plain HTTP, that automatic redirect would break every proxied request in an infinite loop the moment a certificate lands. This seam makes the redirect an explicit switch that is off by default, and keeps the port-80 routing rules in place permanently, so the upcoming certificate work cannot change live traffic behavior. Nothing changes observably: both environments render the exact same infrastructure before and after this seam. Turning the redirect on remains a separate, human-gated step later in the plan.

## Discovery Summary

- The reparenting hazard is concrete: `locals.listener_arn` at `infra/modules/alb/main.tf:174` switches all four `aws_lb_listener_rule` resources to the HTTPS listener when `certificate_arn` is set, and `listener_arn` is ForceNew, so the first cert would destroy and recreate every rule on the HTTPS listener and strip port 80 bare — exactly what CH-001's acceptance forbids.
- The redirect is currently coupled to `certificate_arn` via the paired `dynamic "default_action"` blocks in `aws_lb_listener.http` (:118-149), a direct violation of locked decision 4.
- The in-module comment near `metabase_host` claims the repo pins Terraform `>= 1.5`, but `infra/versions.tf:2` pins `>= 1.7.0`; either way cross-variable `validation` blocks (1.9) are unavailable and `lifecycle.precondition` (1.2) is available.
- Root `infra/main.tf` passes no listener- or redirect-related inputs to the module, so a module-level default of `false` alone keeps this seam inert without root edits.
- The local `terraform` binary is 1.5.7, below the root's `>= 1.7.0` constraint, so root-level validation is not runnable on this checkout; CI runs 1.7.

## Seam Boundary

- **Smallest slice now**: one commit restructuring conditionals inside `infra/modules/alb/main.tf` and adding one variable to `infra/modules/alb/variables.tf`. No new AWS resource types; the HTTPS-side rule duplicates reuse `aws_lb_listener_rule`, which the module already uses.
- **Checklist coverage**: CH-001 only.
- **Explicit non-scope**: ACM/Cloudflare/DNS resources (CH-002); root `infra/main.tf` / `infra/variables.tf` plumbing and any tfvars edits (deferred, see Design Decision 3); enabling the redirect anywhere (CH-005); removing the transitional rule duplication (CH-005); SG changes (CH-006); docs (CH-007). `infra/modules/alb/outputs.tf` is unchanged — it exports only `alb_dns_name` and `alb_zone_id`, neither affected.
- **Why this is not smaller**: the flag decouple and the rule-placement fix must land together, because the flag alone leaves `local.listener_arn` primed to reparent all rules on first cert, and the rule fix alone leaves the redirect coupled to `certificate_arn` — either half on its own leaves a locked-decision-4 violation live in the module.

## Tier Rationale and Gates

- **Tier evidence**: Tier 2, argued against locked decision 7's bar of "verifiably changes no live behavior." The evidence chain: `certificate_arn` is unset in both live workspace tfvars, so `aws_lb_listener.https` has count 0 and `local.listener_arn` currently resolves to `aws_lb_listener.http.arn`. Pinning the rules to `aws_lb_listener.http.arn` therefore changes no rendered value and no state address. The new flag defaults `false`, so the rewritten `default_action` dynamic blocks render the identical forward-only action port 80 has today. Every added resource is gated on `certificate_arn != ""` and has zero instances. No resource converts to `for_each`, so no `moved` blocks and no address migration exist to get wrong.
- **Gate impact**: Tier 2 requires seam-plan reviewer approval before implementation and report-reviewer approval before commit; no human `/discuss` gate.
- **Risk alignment**: every risk-matrix row below is either structurally addressed inside this seam or explicitly deferred to a later checklist item that owns it; the two behavior-changing hazards (redirect loop, staging auto-apply of a real diff) cannot fire while the flag defaults `false` and no cert exists. If the reviewer judges the zero-diff argument insufficient without a remote-state plan, the correct response is raising to Tier 3, not stretching this seam to run plans it lacks credentials for.

## Design Decisions

### 1. Dual-listener rule mechanism: duplicate resources, not `for_each` conversion

- **Options considered**: (a) convert each `aws_lb_listener_rule` to `for_each` over static keys `{"http", "https"}` with `moved` blocks mapping every old address; (b) keep the four existing rule resources pinned to `aws_lb_listener.http.arn` and add four parallel `*_https` resources gated on `certificate_arn != ""`.
- **Approach chosen**: (b), duplicate resources.
- **Rationale**: option (a) changes every rule's state address, and per the known Terraform behavior an unmapped address plans a destroy/create; the mapping spans four resources including two `count`-indexed ones, and any omission surfaces as a destructive diff in the first plan that runs with real state — under `staging-auto-apply-on-merge` there is no plan/apply gap in `deploy-web.yml:400-451` to catch it. Option (b) touches no existing address, making zero-diff true by construction rather than by migration correctness. The master plan already anticipates this shape: CH-005 "removes the transitional rule duplication introduced by CH-001," so duplication is the planned transitional state, not an improvisation.

### 2. Enablement guard: `lifecycle.precondition`, not variable `validation`

- **Options considered**: cross-variable `validation` block on the new variable; `lifecycle.precondition` on `aws_lb_listener.http`; no guard.
- **Approach chosen**: `precondition` on `aws_lb_listener.http` requiring `!var.http_redirect_enabled || var.certificate_arn != ""`.
- **Rationale**: cross-variable `validation` needs Terraform 1.9 and the repo pins `>= 1.7.0` with CI on 1.7; `precondition` shipped in 1.2 and the module already uses this exact pattern on `metabase_host` (:239-266). No guard loses: enabling the redirect without a cert would 301 all port-80 traffic toward a nonexistent HTTPS listener.

### 3. Root plumbing: defer, do not re-carve

- **Options considered**: wire `http_redirect_enabled` through root `infra/main.tf`/`infra/variables.tf` now; defer all root wiring.
- **Approach chosen**: defer.
- **Rationale**: this resolves the scope's first known unknown. Root wiring is not required for CH-001's acceptance because the module default `false` fully governs behavior — root passes nothing listener-related today, so the flag is unreferenced outside the module and the seam is complete and inert without it. Enabling the redirect is CH-005's job and necessarily includes plumbing plus a tfvars flip there; wiring root now would add dead plumbing, widen the diff two files beyond the approved boundary, and force zero-diff argument over root files for no acceptance gain. Since root wiring is concluded not-required-now, no re-carve is triggered.

### 4. Delete `local.listener_arn` rather than redefine it

- **Options considered**: redefine the local as a constant `aws_lb_listener.http.arn`; delete it and reference `aws_lb_listener.http.arn` directly in the four rules.
- **Approach chosen**: delete it.
- **Rationale**: the local's conditional *is* the reparenting hazard, and a constant local invites a future conditional being reintroduced at one site; direct references make each rule's permanent port-80 attachment locally evident. The pack confirms no consumer outside the four rules exists — no file outside `infra/modules/alb/` references listener or rule addresses. Locals hold no state, so deletion produces no diff.

## Proposed Code Changes

### `infra/modules/alb/variables.tf` — new flag (CH-001)

Add `variable "http_redirect_enabled"`: `type = bool`, `default = false`, description stating it is the sole control of the port-80 HTTP→HTTPS redirect and is independent of `certificate_arn`. The name follows the module's existing `analytics_enabled` / `metabase_enabled` convention.

### `infra/modules/alb/main.tf` — decouple and pin (CH-001)

- `aws_lb_listener.http` (:118-149): rekey the two `dynamic "default_action"` blocks — redirect block `for_each = var.http_redirect_enabled ? [1] : []`, forward block `for_each = var.http_redirect_enabled ? [] : [1]`. `certificate_arn` must appear nowhere in this resource after the change. Add `lifecycle { precondition }` with `condition = !var.http_redirect_enabled || var.certificate_arn != ""` and an error message stating the redirect requires an HTTPS listener to exist.
- Delete `locals { listener_arn = ... }` (:174).
- `aws_lb_listener_rule.auth_complete_to_web`, `.api_routes`, `.analytics_host`, `.metabase_host`: change `listener_arn = local.listener_arn` to `listener_arn = aws_lb_listener.http.arn`. No other attribute of these four resources changes.
- Add four HTTPS-side counterparts, each `listener_arn = aws_lb_listener.https[0].arn`:
  - `aws_lb_listener_rule.auth_complete_to_web_https` — `count = var.certificate_arn != "" ? 1 : 0`, priority 90, same forward and path condition as its port-80 twin.
  - `aws_lb_listener_rule.api_routes_https` — `count = var.certificate_arn != "" ? 1 : 0`, priority 100, same forward and paths.
  - `aws_lb_listener_rule.analytics_host_https` — `count = var.certificate_arn != "" && var.analytics_enabled ? 1 : 0`, priority 50, same forward and host-header condition.
  - `aws_lb_listener_rule.metabase_host_https` — `count = var.certificate_arn != "" && var.metabase_enabled ? 1 : 0`, priority 60, same forward, host-header condition, and `metabase_host` precondition as the port-80 twin.
  - Reusing the port-80 priorities is safe because ALB rule priorities are namespaced per listener.
- `aws_lb_listener.https` (:152-171) is unchanged.

Invariants the implementation must hold:

1. With `certificate_arn = ""` and `http_redirect_enabled = false`, every pre-existing resource address renders identical configuration to today, and every added resource has zero instances.
2. The port-80 listener carries the full rule set for every combination of the two variables.
3. `certificate_arn` never influences port-80 default actions; only `http_redirect_enabled` does.
4. No existing state address changes; the diff contains no `for_each` conversions and no `moved` blocks.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Add http_redirect_enabled flag, rekey port-80 default actions, pin rules to port-80 listener, add gated HTTPS rule duplicates | `infra/modules/alb/main.tf`, `infra/modules/alb/variables.tf` | `terraform -chdir=infra/modules/alb init -backend=false && terraform -chdir=infra/modules/alb validate` |

## Production Deploy Safety

The PR targets `feat/rl412`, and `deploy-web.yml` triggers only on merges to `main`, so merging this seam deploys nothing. The staging auto-apply risk activates only when `feat/rl412` later merges to `main`; at that point the flag defaults `false` and `certificate_arn` is unset in both tfvars, so the rendered plan is zero-diff by invariant 1. Recommended operator gate before the `feat/rl412` → `main` merge: run `terraform plan` against both workspaces with real backends and confirm no changes, per the seam 0022 precedent of leaving remote-state plan checks as operator gates. Prod remains manual-dispatch only.

## Test Plan

- No test files exist for this module in the pack and none are added; verification is structural.
- Local: the c1 command above, module-scoped so the 1.5.7 binary avoids the root `>= 1.7.0` constraint. Decision rule if it still fails on a version constraint inside the module: skip local validation and treat the CI gate as authoritative rather than upgrading tooling in this seam.
- CI: the infra job at `ci.yml:380-387` (`terraform init -backend=false && terraform validate` at 1.7) must pass on the PR.
- Report requirement: a structural zero-diff proof table enumerating every touched or added resource address with the reason its rendered config is unchanged or its instance count is zero, following the `docs/plans/2026-07-06-analytics-collector.md` seam 0022 precedent. This resolves the scope's third known unknown: validate plus plan-shape argument suffices for the seam gate, because this checkout lacks the ~30 `-var` values and the Stripe/Temporal/Cloudflare provider credentials that `deploy-web.yml:400-451` supplies, so a credentialed remote plan is impossible here and is assigned to the operator gate above.
- Slow-path verification: the operator-run remote plans in Production Deploy Safety are recommended because staging applies without a plan/apply gap; they are a pre-merge-to-main gate, not a seam gate.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Rekeyed `default_action` blocks render a different port-80 action than today with flag false | Live listener change auto-applied to staging when `feat/rl412` merges | Agent may decide | Addressed — forward block renders under flag-false exactly as it renders under cert-empty today; proof table row required |
| A consumer of `local.listener_arn` exists beyond the four rules | Deleting the local breaks validate | Agent may decide | Addressed — pack shows no other consumer; implementer greps the module for `local.listener_arn` before deleting |
| Redirect enabled with no cert | Port 80 301s all traffic to a nonexistent HTTPS listener | Agent may decide | Addressed — precondition in Design Decision 2 |
| Redirect enabled while Cloudflare still fetches origin over HTTP | Infinite redirect loop for every proxied request | Agent must confirm with user | Deferred to CH-005 — the module has no Cloudflare input and cannot detect zone state, so loop prevention is CH-005's human gate; this seam only ensures the redirect cannot be on by default |
| HTTPS duplicates diverge from port-80 rules when a cert lands (CH-002) | HTTPS listener misroutes relative to HTTP | Agent may decide | Addressed — duplicates pinned attribute-for-attribute to their twins; divergence check is a CH-002 review concern |
| Flag has no root passthrough | Redirect cannot be enabled from tfvars | Agent may decide | Deferred — intentional per Design Decision 3; CH-005 owns plumbing plus the flip |
| Zero-diff argument judged insufficient without a remote plan | Tier 2 call fails locked decision 7 review | Agent must check instructions | Open question — reviewer either accepts the seam 0022 precedent or raises this seam to Tier 3 |

## Deferred Cleanup

- The four `*_https` duplicate rules in `infra/modules/alb/main.tf` are the transitional duplication the master plan assigns to CH-005 for removal. The implementer adds `// TODO @agent: CH-005 will remove this transitional rule duplication` above the duplicate block.

## Dependencies

- PR #455 (`feat/rl412`) must exist as the stack base; rebase onto `origin/main` if it merges first. No prior seams; `depends_on` is empty.
