---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB redirect opt-in flag and listener-rule decouple"
tier: 2
tier_rationale: "Tier 2 per **Approval Tiers** mechanical-no-behavior-change: every conditional this seam rewrites evaluates to the same branch it does today under both live workspaces' variable sets, and no resource state address moves."
checklist_ids: ["CH-001"]
branch: "feat/rl412-ch-001-alb-redirect-optin"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from `feat/rl412`, PR targets `feat/rl412`; rebase onto `origin/main` if #455 merges first"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "Port-80 behavior in the ALB module is currently a side effect of `certificate_arn` being set: the same conditional that creates the 443 listener also flips the port-80 default action to a 301 and reparents all four listener rules onto the HTTPS listener. That coupling means the first certificate to land would silently enable an origin-side redirect while Cloudflare still pulls the origin over plain HTTP, which the risk register calls an infinite redirect loop for every proxied request. This seam severs the coupling ahead of CH-002 so certificate work can proceed without carrying redirect risk."
summary: "Give the ALB module an explicit, default-off redirect flag and attach port-80 listener rules to the port-80 listener permanently, so certificate presence no longer changes port-80 behavior."
key_points:
  - "New module variable `http_to_https_redirect_enabled` (bool, default false) is the sole control over the port-80 default action; `certificate_arn` controls only the 443 listener and its rule copies."
  - "The four existing `aws_lb_listener_rule` resources keep their state addresses and are pinned to `aws_lb_listener.http.arn`; transitional HTTPS copies are added as new counted resources, so no rule is destroyed or recreated."
  - "Zero-diff is argued structurally plus CI `terraform validate` at 1.7; the real two-workspace `terraform plan` is an operator gate before `feat/rl412` reaches `main`."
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

# Seam Plan: 0001 - ALB redirect opt-in flag and listener-rule decouple

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

The load balancer's HTTP→HTTPS redirect becomes an explicit opt-in switch instead of a side effect of installing a certificate. Today, installing a certificate would also turn port 80 into a redirect and move every routing rule onto the new HTTPS listener in one step. This unblocks CH-002 (certificate issuance) by making that step safe to take on its own, and it removes the redirect-loop hazard from the certificate change. Nothing changes observably: the switch ships off, no certificate is set in staging or production, and the applied AWS configuration is identical before and after. Enabling the redirect for real is CH-005, a separate human-gated step.

## Discovery Summary

`var.certificate_arn` currently carries three unrelated meanings in `infra/modules/alb/main.tf`: it gates creation of `aws_lb_listener.https` (:152-171), it selects which of the two `dynamic "default_action"` blocks on `aws_lb_listener.http` renders (:118-149), and via `locals.listener_arn` (:174) it reparents all four `aws_lb_listener_rule` resources from the port-80 listener to the port-443 listener. Only the first meaning belongs to a certificate.

The third meaning is the sharper hazard. `listener_arn` is ForceNew on `aws_lb_listener_rule`, so the first apply with a certificate set would destroy and recreate `auth_complete_to_web`, `api_routes`, `analytics_host[0]`, and `metabase_host[0]` — and `create_before_destroy` would not help, because it reorders the destroy and the create without changing which listener the surviving rule attaches to.

`certificate_arn` is unset in `infra/environments/staging/terraform.tfvars` and `infra/environments/prod/terraform.tfvars`; the only other occurrence is a commented sample in `infra/terraform.tfvars.example`. Both cert-keyed branches therefore currently render their "no certificate" side in every live workspace, which is what makes a zero-diff restructure possible.

Two surprises. First, the shared comment block above `metabase_host` states *"Cross-variable `validation` blocks need Terraform >= 1.9; this repo pins >= 1.5"*, while `infra/versions.tf:2` reads `required_version = ">= 1.7.0"`; the comment's floor is stale but its conclusion holds, since both floors are below 1.9. Second, the bare `terraform` on this checkout's PATH is 1.5.7, below the module's own `>= 1.7.0` floor, so `terraform validate` cannot be run here with the default binary.

Nothing outside `infra/modules/alb/` references an `aws_lb_listener` or `aws_lb_listener_rule` address, and `infra/modules/alb/outputs.tf` exports only `alb_dns_name` and `alb_zone_id`. Listener topology is therefore module-private, and duplicating rules is invisible to the rest of the configuration.

## Seam Boundary

- **Smallest slice now**: one commit touching `infra/modules/alb/variables.tf` (add `http_to_https_redirect_enabled`) and `infra/modules/alb/main.tf` (re-key the port-80 default action onto the new flag, add a validity precondition, delete `locals.listener_arn`, pin the four existing rules to `aws_lb_listener.http.arn`, add four counted HTTPS rule copies).
- **Checklist coverage**: CH-001.
- **Explicit non-scope**: ACM certificates and Cloudflare validation records (CH-002); root `infra/main.tf` and `infra/variables.tf` pass-through plus any tfvars flag flip (CH-005); enabling the redirect anywhere (CH-005); removing the transitional rule duplication (CH-005); security-group changes (CH-006); documentation, including correcting the stale `>= 1.5` comment (CH-007).
- **Why this is not smaller**: the flag and the rule pinning are one decision expressed in two places. Adding the flag without pinning the rules leaves `locals.listener_arn` as a live reparenting trap the moment CH-002 lands a certificate. Pinning the rules without the flag leaves port-80 behavior keyed on certificate presence, which locked decision 4 forbids. Splitting them also splits the zero-diff proof, since the proof is a statement about the module's rendered configuration as a whole.

## Tier Rationale and Gates

- **Tier evidence**: Tier 2 under **Approval Tiers** — "mechanical code moves with no behavior change." Locked decision 7 requires a Tier 2 call to be *verifiable*, so the evidence is a per-conditional equivalence argument over the live variable set (`certificate_arn = ""` in both workspaces; `http_to_https_redirect_enabled` unset at the root and therefore `false`):

| Element | Rendered today | Rendered after this seam | Delta |
| --- | --- | --- | --- |
| `aws_lb_listener.http` redirect `dynamic "default_action"` | `for_each` over `certificate_arn != ""` ⇒ zero blocks | `for_each` over `http_to_https_redirect_enabled` ⇒ zero blocks | none |
| `aws_lb_listener.http` forward `dynamic "default_action"` | `for_each` over `certificate_arn == ""` ⇒ one forward to `aws_lb_target_group.web` | `for_each` over `!http_to_https_redirect_enabled` ⇒ one forward to `aws_lb_target_group.web` | none |
| `aws_lb_listener.https` | `count = 0` | `count = 0`, expression unchanged | none |
| `locals.listener_arn` | evaluates to `aws_lb_listener.http.arn` | local deleted | none; locals hold no state |
| `auth_complete_to_web`, `api_routes`, `analytics_host`, `metabase_host` | `listener_arn = local.listener_arn` = port-80 listener ARN | `listener_arn = aws_lb_listener.http.arn` | same ARN, same state addresses, no `for_each` conversion |
| `*_https` rule copies | do not exist | `count = 0` (each conjunct includes `var.certificate_arn != ""`) | no instances |
| `aws_lb_listener.http` `lifecycle.precondition` | absent | evaluates `true` when the flag is `false` | none |

  Every row resolves to "no instance created, destroyed, or modified," which is the live-behavior claim locked decision 7 asks for. The Tier 3 counter-argument — that anything touching ALB listener topology is behavior-changing — loses on the specific facts here: no resource address moves, no ForceNew attribute value changes, and no `moved` block is required.
- **Gate impact**: Tier 2 needs seam-plan reviewer approval, then implementation starts; the seam report needs reviewer approval before the commit. No `/discuss` human gate on this artifact. The residual real-plan confirmation is a deploy-time operator gate, recorded under Production Deploy Safety, not a plan gate.
- **Risk alignment**: the risk matrix's two highest-consequence rows — rule recreation and a premature redirect flip — are both closed by construction (address stability is an implementation invariant; the flag defaults `false` and root plumbing to reach it does not exist yet). The remaining row, unproven real-workspace diff, is bounded by the fact that this PR targets `feat/rl412` and cannot trigger `deploy-web.yml`.
- **Re-tier rule**: if the implementer finds any change that alters a resource address, requires a `moved` block, or produces a non-empty row in the table above, stop and return the seam for re-tiering to 3 rather than proceeding.

## Design Decisions

### 1. How the HTTPS listener gets the same rule set

- **Options considered**: (a) convert each of the four `aws_lb_listener_rule` resources to `for_each` over a listener-key map, with `moved` blocks mapping every old address; (b) keep the four existing resources at their current addresses, pin them to `aws_lb_listener.http.arn`, and add four new certificate-gated `*_https` copies; (c) keep `locals.listener_arn` and let the rules follow the certificate.
- **Approach chosen**: (b).
- **Rationale**: (c) is the hazard being removed — it reparents live rules onto a listener that ForceNew-recreates them, and it fails CH-001's acceptance that "port 80 keeps its full rule set." (a) satisfies the acceptance but changes every rule's state address (`aws_lb_listener_rule.api_routes` → `aws_lb_listener_rule.api_routes["http"]`), so correctness depends on four `moved` blocks — including two on counted resources — being exactly right, and a single omission plans a destroy/create against staging, which auto-applies on merge to `main`. (b) needs no `moved` blocks and no address changes at all: the only attribute that moves is `listener_arn`, from `local.listener_arn` to the identical value it resolves to today. The master plan already anticipates this shape, describing CH-005 as removing "the transitional rule duplication introduced by CH-001." The duplication cost is four extra resource blocks with a known removal owner, which is cheaper than a state-address migration executed under an auto-apply pipeline.

### 2. Flag name, type, and default

- **Options considered**: `enable_http_to_https_redirect`; `redirect_http_to_https`; `http_to_https_redirect_enabled`.
- **Approach chosen**: `http_to_https_redirect_enabled`, type `bool`, default `false`.
- **Rationale**: the module already names its opt-in switches `analytics_enabled` and `metabase_enabled`, so the `{subject}_enabled` suffix is the local convention and the other two names break it. `bool` rather than a string or a nullable type, because the flag has exactly two meanings and a string would reintroduce the `!= ""` idiom this seam is dismantling. Default `false` is what makes the seam inert: the root `module "alb"` block passes nothing about redirects, so an omitted argument must land on today's behavior.

### 3. Guarding "redirect enabled with no HTTPS listener"

- **Options considered**: a cross-variable `validation` block on the new variable; a `check` block; a `lifecycle.precondition` on `aws_lb_listener.http`; no guard at all.
- **Approach chosen**: `lifecycle.precondition` on `aws_lb_listener.http` asserting that the flag and an empty `certificate_arn` are never both true, with an error message naming the consequence.
- **Rationale**: a cross-variable `validation` block would reference `var.certificate_arn` from the new variable's validation expression, which shipped in Terraform 1.9, above the `>= 1.7.0` floor at `infra/versions.tf:2` and above the `terraform_version: "1.7"` pinned by `ci.yml:380-387` and `deploy-web.yml:303-310`. A `check` block emits a warning and lets the apply proceed, which is the wrong failure mode for a configuration that would 301 every request to a listener that does not exist. `lifecycle.precondition` shipped in 1.2, is inside the floor, and is the mechanism this module already uses for the same class of cross-variable assertion on `metabase_host`. No guard at all is rejected because the flag's whole purpose is to be flipped later by someone who is not reading this plan.

### 4. Whether the guard can also prevent the redirect loop

- **Options considered**: extend the precondition to require that Cloudflare pulls the origin over HTTPS; leave loop prevention procedural.
- **Approach chosen**: procedural, expressed as the variable's `description` plus a `# TODO @agent: CH-005` marker.
- **Rationale**: the ALB module has no Cloudflare provider and receives no input describing Cloudflare zone state, so no expression in this module can observe the origin pull protocol. A precondition that pretends otherwise would be a false assurance. The `description` on `http_to_https_redirect_enabled` must therefore state that enabling it while the CDN fetches the origin over plain HTTP produces an infinite redirect loop for every proxied request, and that the flag is flipped only under CH-005.

### 5. Deleting `locals.listener_arn`

- **Options considered**: keep the local and set it unconditionally to `aws_lb_listener.http.arn`; delete it and reference the listener ARNs directly.
- **Approach chosen**: delete `locals.listener_arn` (main.tf:174).
- **Rationale**: after this seam the two rule sets attach to two different listeners, so a single shared local has no correct value. Keeping it as an unconditional alias leaves a symbol whose name implies "the listener," inviting a future rule to consume it and silently reintroduce reparenting. Deletion is free: locals hold no state, and no file outside `infra/modules/alb/` references listener addresses.

### 6. Deferring root plumbing (answers scope known_unknown 1)

- **Options considered**: add the pass-through in `infra/main.tf` and `infra/variables.tf` now; defer it to CH-005; re-carve the seam to include root wiring.
- **Approach chosen**: defer.
- **Rationale**: the module variable defaults to `false`, and an unset module argument with a default is valid configuration, so `terraform validate` passes and the rendered plan is unchanged without any root edit. Root plumbing is only load-bearing when someone needs to set the flag to `true`, which is CH-005's human-gated job and belongs in the same change as the tfvars flip that uses it. Landing an unusable pass-through here would add root-file churn to a seam whose entire Tier 2 argument rests on touching nothing outside the module. No re-carve is needed because the boundary is not being stretched.

## Proposed Code Changes

### `infra/modules/alb/variables.tf` (CH-001)

Add one variable:

```hcl
variable "http_to_https_redirect_enabled" {
  type        = bool
  default     = false
  description = "..."  # must state the redirect-loop hazard and that CH-005 owns the flip
}
```

No other variable changes. `certificate_arn` keeps its current type and default.

### `infra/modules/alb/main.tf` (CH-001)

- `aws_lb_listener.http` (:118-149) — re-key the two `dynamic "default_action"` blocks. The redirect block's `for_each` becomes `var.http_to_https_redirect_enabled ? [1] : []`; the forward block's becomes `var.http_to_https_redirect_enabled ? [] : [1]`. **The contents of both blocks are moved verbatim** — the 301 redirect target and the forward to `aws_lb_target_group.web` are unchanged, and only the `for_each` expressions change. Invariant: after this seam, no `default_action` or `dynamic` block inside `aws_lb_listener.http` references `var.certificate_arn`. This is the mechanical form of locked decision 4.
- `aws_lb_listener.http` — add `lifecycle { precondition { condition = !(var.http_to_https_redirect_enabled && var.certificate_arn == "") ... } }`. Follow the argument style of the existing `metabase_host` precondition (:239-266).
- `aws_lb_listener.https` (:152-171) — unchanged. `count = var.certificate_arn != "" ? 1 : 0` remains the certificate's only effect on listener creation.
- `locals` (:174) — delete `listener_arn`.
- `auth_complete_to_web` (:178-195), `api_routes` (:198-214), `analytics_host` (:217-236), `metabase_host` (:239-266) — set `listener_arn = aws_lb_listener.http.arn`. Everything else stays byte-identical: priorities 90, 100, 50, 60; the existing `count` expressions on `analytics_host` and `metabase_host`; all `action` and `condition` blocks; the `metabase_host` precondition. **Do not** convert any of these to `for_each`, rename them, or add `moved` blocks — their state addresses are an invariant of this seam.
- Add four transitional copies, gated on the certificate:

| New address | Copy of | `count` | `listener_arn` |
| --- | --- | --- | --- |
| `aws_lb_listener_rule.auth_complete_to_web_https` | `auth_complete_to_web` | `var.certificate_arn != "" ? 1 : 0` | `aws_lb_listener.https[0].arn` |
| `aws_lb_listener_rule.api_routes_https` | `api_routes` | `var.certificate_arn != "" ? 1 : 0` | `aws_lb_listener.https[0].arn` |
| `aws_lb_listener_rule.analytics_host_https` | `analytics_host` | `var.certificate_arn != "" && var.analytics_enabled ? 1 : 0` | `aws_lb_listener.https[0].arn` |
| `aws_lb_listener_rule.metabase_host_https` | `metabase_host` | `var.certificate_arn != "" && var.metabase_enabled ? 1 : 0` | `aws_lb_listener.https[0].arn` |

  Copy invariant: each `*_https` resource has the same `priority`, `action`, and `condition` blocks as its source, including the target group it forwards to and the host-header or path-pattern condition. The only permitted differences are the resource name, `count`, and `listener_arn`. Priority reuse is safe because ALB listener-rule priorities are namespaced per listener. The `analytics_host_https` and `metabase_host_https` counts must include their feature-flag conjunct, because their sources index `aws_lb_target_group.analytics[0]` and `aws_lb_target_group.metabase[0]`, which do not exist when those flags are off. `metabase_host_https` carries the same `lifecycle.precondition` on `var.metabase_host` as its source.
- Each new copy carries `# TODO @agent: CH-005 will remove this transitional duplicate` directly above it.

### Not changed

`infra/modules/alb/outputs.tf` — unchanged; it exports `alb_dns_name` and `alb_zone_id`, neither derived from listener topology. Root `infra/main.tf`, `infra/variables.tf`, and both workspaces' tfvars — unchanged, per design decision 6. The stale `>= 1.5` comment above `metabase_host` — unchanged, deferred to CH-007.

## Production Deploy Safety

This seam's PR targets `feat/rl412` (stacked on base PR #455), not `main`. `deploy-web.yml` triggers on merge to `main`, so merging this PR runs no `terraform plan` and no `terraform apply` against any workspace, and the staging auto-apply path is not reached by this seam.

The apply happens when `feat/rl412` reaches `main`, at which point `deploy-web.yml:400-451` runs `terraform plan` and `terraform apply` consecutively with no approval step between them. The required gate is therefore before that merge, not before this one: an operator with the ~30 `-var` values and the Stripe, Temporal, and Cloudflare provider credentials that `deploy-web.yml:400-451` supplies must run `terraform plan` against the staging workspace and the prod workspace and confirm both report no changes. This session cannot run that check — this checkout reaches the S3 backend and the DynamoDB lock table, but has neither the `-var` values nor those provider credentials, so any plan attempted here would fail on missing inputs rather than produce a trustworthy empty diff.

Prod runs only on manual dispatch, so prod carries a second natural gate.

## Test Plan

The repository has no Terraform test harness; verification is static plus structural. This answers scope known_unknown 3: `terraform validate` plus a structural proof is the bar for this seam, and the real two-workspace plan is an operator gate rather than seam verification.

- **Format** — `terraform fmt -check -recursive infra/modules/alb`.
- **Validate** — `cd infra && terraform init -backend=false && terraform validate`, matching `ci.yml:380-387`. This must run under a 1.7.x toolchain; the bare `terraform` on PATH is 1.5.7 and is below the `>= 1.7.0` floor at `infra/versions.tf:2`, so it will fail the version constraint rather than the configuration. If no 1.7.x binary is obtainable in the checkout, the authoritative validate evidence is the CI infra job on this seam's PR, cited by run id in the seam report.
- **Address stability** — `git diff -- infra/modules/alb/main.tf` must show no rename, deletion, or `for_each` conversion of `aws_lb_listener_rule.auth_complete_to_web`, `.api_routes`, `.analytics_host`, or `.metabase_host`, and must introduce no `moved` block. Expected outcome: the four addresses appear in the diff only on their `listener_arn` line.
- **Decoupling check** — `grep -n "certificate_arn" infra/modules/alb/main.tf`. Expected outcome: every hit is inside `aws_lb_listener.https`, inside a `*_https` rule's `count`, or inside the new `aws_lb_listener.http` precondition. Any hit inside a `default_action` or `dynamic` block on `aws_lb_listener.http` fails the seam.
- **Structural proof table** — the seam report reproduces the Tier Rationale table against the implemented diff, one row per changed conditional, following the precedent set by seam 0022 of `docs/plans/2026-07-06-analytics-collector.md`, which shipped an inert infra-only seam on `terraform validate` plus a structural proof table with remote-state plan checks left as operator gates.
- **Slow path** — a real `terraform plan` against both workspaces is the only check that can fully confirm zero-diff, and it is recommended, but it is an operator action per Production Deploy Safety and must not be attempted by the implementer or the verifier with partial credentials.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Implementer converts the four existing rules to `for_each` or otherwise changes their state addresses | Terraform plans destroy/create for every listener rule; auth, API, analytics, and metabase routing drop on the next apply | Agent must check instructions | Addressed — explicit ban plus the address-stability check in Test Plan |
| `analytics_host_https` or `metabase_host_https` counts omit the feature-flag conjunct | Reference to `aws_lb_target_group.analytics[0]` or `.metabase[0]` when that group does not exist; apply fails once a certificate lands | Agent may decide | Addressed — counts pinned in Proposed Code Changes |
| Duplicate priorities 50/60/90/100 across the two listeners are rejected | HTTPS rule creation fails when a certificate lands | Agent may decide | Addressed — priorities are namespaced per listener |
| Someone sets `http_to_https_redirect_enabled = true` before the Cloudflare origin pull is HTTPS | Infinite redirect loop for every proxied request on the affected hosts | Agent must confirm with user | Deferred to CH-005 — no root pass-through exists, so the flag is unreachable from tfvars today |
| Real-workspace plan is not empty despite the structural proof | Unreviewed infrastructure change auto-applies to staging when `feat/rl412` merges to `main` | Agent must confirm with user | Deferred to the operator gate in Production Deploy Safety |
| No 1.7.x toolchain is available locally | Local `terraform validate` fails on the version constraint and is mistaken for a configuration error | Agent may decide | Addressed — CI's 1.7 infra job is the authoritative validate |
| The stale `"this repo pins >= 1.5"` comment leads a later contributor to pick a mechanism by the wrong floor | Wrong Terraform feature chosen for a future guard | Agent may decide | Deferred to CH-007 — both floors are below 1.9, so the precondition choice is unaffected |

## Deferred Cleanup

- `aws_lb_listener_rule.auth_complete_to_web_https`, `.api_routes_https`, `.analytics_host_https`, `.metabase_host_https` in `infra/modules/alb/main.tf` — transitional duplicates of the port-80 rule set, needed so a future HTTPS listener carries the same rules while port 80 keeps its own. Each carries `# TODO @agent: CH-005 will remove this transitional duplicate`. CH-005 enables the redirect in production and collapses the duplication.
- Root pass-through for `http_to_https_redirect_enabled` in `infra/main.tf` and `infra/variables.tf` — intentionally absent, so the flag cannot be set from tfvars until CH-005 adds the plumbing and the flip together.

## Dependencies

- Base PR #455 (`feat/rl412`) must exist with its handoff recorded before this seam's branch is cut, per the stacked shape in front matter.
