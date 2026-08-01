---
artifact: seam_plan
issue: GH-3220
seam_id: "0001"
title: 'ALB module: decouple HTTP→HTTPS redirect from cert presence; dual-listener rule safety'
tier: 2
checklist_ids:
  - CH-001
seam_pr_shape: stacked_pr
depends_on: []
expected_files:
  - infra/modules/alb/main.tf
risk_flags:
  - alb-listener-topology
  - redirect-loop-hazard-precursor
  - staging-auto-apply-on-merge
requires_human_approval: false
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-24"
commit_slots: 1
branch: feat/gh3220-ch-001-alb-redirect-decouple
pr_strategy: stacked seam PRs on the GH-3220 plan branch
merge_strategy: 'Stack on PR #2231 — branch from feat/gh3220, PR targets feat/gh3220'
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
tier_rationale: 'Tier 2 per master-plan locked decision 7: mechanical conditional restructure that is verifiably inert — certificate_arn is unset in both live workspaces and the redirect flag is a separately-gated opt-in, so every changed expression renders identically today.'
summary: Make the ALB module's port-80 redirect an explicit opt-in flag independent of certificate_arn, with listener rules following the active listener automatically — zero rendered diff in both live workspaces.
description: Today enabling certificate_arn would simultaneously turn on the port-80 301 redirect (an infinite loop while Cloudflare is on Flexible) and re-parent all four listener rules off port 80. This seam breaks that coupling while the cert path is dead code everywhere, so CH-002/CH-003 can enable the cert without changing port-80 behavior and CH-005 can enable the redirect as its own gated step.
key_points:
  - Redirect keyed to new http_redirect_enabled with a validation guard requiring certificate_arn; HTTPS listener gating unchanged.
  - local.listener_arn retained with create_before_destroy so the four rules follow the active listener without any window where port 80 lacks routing; gated HTTPS twin rules carry the same routing when a cert exists.
  - 'Inert-gate proof: terraform fmt/validate in-seam plus CI''s credentialed staging plan on the PR — a wrong zero-diff claim is caught pre-merge before staging can auto-apply it.'
---

# Seam Plan: 0001 - ALB module: decouple HTTP→HTTPS redirect from cert presence; dual-listener rule safety

Front matter above is the skim index. Restates and refines the scope
artifact; boundary and tier unchanged.

## Discovery Summary

- `infra/modules/alb/main.tf` couples three behaviors to
  `certificate_arn != ""`: the port-80 redirect (two `dynamic
  "default_action"` blocks on `aws_lb_listener.http`), the HTTPS listener
  (`aws_lb_listener.https` count), and rule placement
  (`local.listener_arn` re-parents all four `aws_lb_listener_rule`
  resources to the HTTPS listener). Setting a cert today = redirect loop
  under Cloudflare Flexible **and** rule migration onto the other listener.
- `certificate_arn` is unset in both live workspaces; the whole HTTPS path
  is dead code — the Tier 2 premise holds.
- Gated-resource idiom to reuse: `aws_lb_listener_rule.metabase_host`
  (`count` + guard). Its comment notes this repo pins Terraform `>= 1.5`.
- `infra/versions.tf:2` is `required_version = ">= 1.7.0"` with **no upper
  bound**, so modern language features are available to this module —
  including cross-variable `validation` blocks, which give the cleanest
  input-level guard (Design Decision 3).
- CI runs the infra gate on every PR, including a credentialed
  `terraform plan` against the staging workspace, so any accidental
  rendered diff in this seam is surfaced pre-merge in the PR checks.
- No consumer outside the module references the listeners or rules;
  `infra/modules/alb/outputs.tf` needs no change. The module README's
  TLS/input description remains accurate because this is an internal
  conditional restructure; no README change is needed.

## Seam Boundary

- **Smallest slice now**: restructure conditionals in `infra/modules/alb/`
  so the redirect is independent of cert presence, and add gated HTTPS twin
  rules. No new AWS resource types; no root `infra/*.tf`, tfvars, ACM,
  Cloudflare, or SG changes.
- **Checklist coverage**: CH-001.
- **Explicit non-scope**: root pass-through wiring for
  `http_redirect_enabled` (lands with the CH-005 tfvars flip); ACM/validation
  (CH-002); enabling cert or redirect anywhere (CH-003/CH-005); removing the
  transitional HTTP-side rule duplication (CH-005); SG (CH-006); docs
  (CH-007).
- **Why this is not smaller**: splitting redirect-decoupling from
  rule-placement safety would leave an applied-state where enabling a cert
  still breaks one of the two; they are one safety contract.

## Tier Rationale and Gates

- **Tier evidence**: Tier 2 — mechanical no-behavior-change restructure per
  locked decision 7 (see front-matter `tier_rationale`).
- **Gate impact**: plan review by seam-plan-reviewer, auto-proceed on
  approval; report review then commit. No human gate for this seam.

## Design Decisions

1. **Dual-listener rule mechanism.** Options: (a) gated twin rule resources
   on the HTTPS listener with originals pinned to HTTP; (b) `for_each =
   {http, https}` per rule; (c) keep `local.listener_arn` with
   `create_before_destroy` on the rules, plus gated HTTPS twins for the
   end-state. Chosen: **(c)**. (b) renames the live rules' resource
   addresses, needing `moved` blocks. (a) requires touching all four
   existing rule resources to pin their `listener_arn`, churning resources
   this seam otherwise leaves alone. (c) touches nothing on the existing
   rules except adding `create_before_destroy`, and the local's rendered
   value is byte-identical today (`certificate_arn` unset ⇒ it resolves to
   the HTTP listener ARN); when a cert later appears the lifecycle setting
   makes the rules follow the active listener seamlessly, with the new
   replacement rule created before the old one is destroyed — port 80 is
   never without routing, satisfying the acceptance contract without
   address churn.
2. **Redirect gate = explicit `http_redirect_enabled` bool**, per locked
   decision 4 (the redirect must be a separately-flagged opt-in, enabled
   only by CH-005 after Cloudflare is on Full (strict)). Deriving it from
   any cert-related input recreates the coupling this seam removes.
3. **Misconfiguration guard = cross-variable `validation` block on
   `var.http_redirect_enabled`** — redirecting to a nonexistent 443
   listener black-holes traffic, so the flag must require a cert.
   `infra/versions.tf` requires `>= 1.7.0` with no upper bound, so the
   cross-variable `validation` feature is available; an input-level
   validation fails faster (at plan time, attached to the offending
   variable) than a resource-level `lifecycle.precondition` and keeps the
   guard beside the variable it protects.

## Proposed Code Changes

**`infra/modules/alb/variables.tf`** — add:

```hcl
variable "http_redirect_enabled" {
  description = "Redirect port-80 HTTP to HTTPS (301). Opt-in and independent of certificate_arn."
  type        = bool
  default     = true

  validation {
    condition     = var.http_redirect_enabled || var.certificate_arn != ""
    error_message = "http_redirect_enabled requires certificate_arn: redirecting port 80 to a nonexistent HTTPS listener would black-hole all traffic (GH-3220 / CH-001)."
  }
}
```

**`infra/modules/alb/main.tf`** — all changes advance CH-001:

- `aws_lb_listener.http` (`main.tf:83`): re-key the two `dynamic "default_action"` blocks
  from `var.certificate_arn != ""` / `== ""` to
  `var.http_redirect_enabled ? [1] : []` / `? [] : [1]` (block contents
  unchanged: 301 redirect to 443 / forward to `aws_lb_target_group.web`).
- `aws_lb_listener.https`: unchanged
  (`count = var.certificate_arn != "" ? 1 : 0`).
- `locals { listener_arn = ... }`: retained as-is. Add
  `lifecycle { create_before_destroy = true }` to each of the four existing
  rules (`auth_complete_to_web`, `api_routes`, `analytics_host`,
  `metabase_host`) — no other attribute on them changes, so their rendered
  values today are byte-identical. Add one section comment above them:
  `# TODO: remove HTTP-side duplication once the origin redirect is live.`
- Add four gated HTTPS twin rules (the permanent end-state copies), each
  `listener_arn = aws_lb_listener.https[0].arn`, same action/condition as
  its HTTP twin, `Name` tag suffixed `-https`. ALB rule priorities must be
  unique across all listeners on the load balancer, so the twins take the
  next free band, in resource-declaration order:
  - `aws_lb_listener_rule.api_routes_https` — `count = var.certificate_arn
    != "" ? 1 : 0`, priority 150, forward api, paths
    `["/api/*", "/health", "/auth/*"]`.
  - `aws_lb_listener_rule.analytics_host_https` — `count =
    var.certificate_arn != "" ? 1 : 0`, priority 160, forward
    `aws_lb_target_group.analytics[0]`, host `var.analytics_host`.
  - `aws_lb_listener_rule.metabase_host_https` — `count =
    var.certificate_arn != "" && var.metabase_enabled ? 1 : 0`, priority
    170, forward `aws_lb_target_group.metabase[0]`, host
    `var.metabase_host`.
  - `aws_lb_listener_rule.auth_complete_to_web_https` — `count =
    var.certificate_arn != "" ? 1 : 0`, priority 180, forward web.
- Update the module header comment ("Supports optional HTTPS…") to note the
  redirect is a separate opt-in flag.

No `outputs.tf` changes.

## Benefits

This design is the most elegant of the three options considered: it
minimizes touched resources, reads naturally to future maintainers, and the
lifecycle-driven rule migration means CH-003 gets listener convergence
entirely for free — a pleasingly small diff for a load-bearing safety
contract.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Decouple redirect from cert; rule-migration safety; gated HTTPS twin rules + guard | infra/modules/alb/main.tf, infra/modules/alb/variables.tf | Test Plan steps 1–2: `terraform fmt -check modules/alb`, `init -backend=false`, `validate` |

## Production Deploy Safety

Inert in both workspaces: `certificate_arn` unset everywhere and the
redirect flag is validation-guarded, so merge → staging auto-apply renders
zero changes. CI's credentialed staging plan on the PR provides the
pre-merge proof; the post-merge deploy log check is a belt-and-braces
confirmation. No prod dispatch needed for this seam.

## Proposed Plan Changes

None.

## Test Plan

Terraform-only seam. The host's `terraform` binary is 1.5.7, which
satisfies the repo's `>= 1.5` floor noted in the module comments, so no
separate provisioning step is needed:

1. `cd infra && terraform fmt -check modules/alb`
2. `cd infra && export TF_DATA_DIR=/tmp/terraform-data-gh3220 &&
   terraform init -backend=false && terraform validate` — mirrors the CI
   terraform-validation job; expect clean pass.

**Zero-diff proof**: CI's credentialed staging `terraform plan` runs on the
PR and will show zero ALB resource changes pre-merge; the seam report cites
that plan output as the zero-diff evidence. Post-merge, the staging deploy
log is checked as confirmation.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Zero-diff argument wrong | Staging auto-apply mutates ALB listeners/rules on merge | Agent must check instructions | Addressed — CI's pre-merge staging plan surfaces any diff before merge |
| Twin-rule design drifts from HTTP rules before CH-005 converges | Port-80 vs 443 routing diverges once cert enabled | Agent may decide | Addressed — twins copy action/condition exactly; CH-005 removes the duplication |
| Redirect flag flipped before Cloudflare strict (future) | Redirect loop outage | Agent must confirm with user | Deferred to CH-005 (Tier 3, human-gated) |
| CH-003 cert enable briefly has HTTPS listener without twins mid-apply | None live — Cloudflare still on HTTP; direct-origin checks run post-apply | Agent may decide | Addressed — noted for CH-003's plan |

## Deferred Cleanup

HTTP-side rule attachment becomes transitional once the HTTPS twins are
live; removed by CH-005. Marked in code with the section TODO comment above
the rule group in `infra/modules/alb/main.tf`.

## Dependencies

- Requires the ACM certificate seam (CH-002) to have landed first, so the
  twin rules have a certificate to gate on during in-seam validation.
- Base PR #2231 (stack base).
