---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB redirect and rule placement behind an explicit opt-in flag"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** default: the diff edits the expressions that parent live ALB listener rules, and no rendered `terraform plan` can be produced in this checkout to prove the change inert, so locked decision 7's 'verifiably changes no live behavior' bar is not met."
checklist_ids: ["CH-001"]
branch: "feat/rl412-ch001-alb-redirect-flag"
pr_strategy: "stacked_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from `feat/rl412`, PR targets `feat/rl412`; rebase onto `origin/main` if #455 merges first."
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "Today the ALB module derives three separate behaviors from one input: setting `certificate_arn` simultaneously creates the HTTPS listener, flips port 80 from forward to 301 redirect, and re-parents all four listener rules off port 80. The middle behavior is the redirect-loop hazard from the risk register, and the third silently strips port 80 of its rule set. This seam splits redirect control onto its own opt-in flag and pins every listener rule to an explicit listener, so CH-002 can land a certificate without changing port-80 behavior."
summary: "Adds an opt-in redirect flag to the ALB module and binds listener rules to explicit listeners so a certificate no longer implicitly changes port 80."
key_points:
  - "New `http_to_https_redirect_enabled` bool (default false) is the sole control over the port-80 default action; `certificate_arn` no longer influences it."
  - "The four existing `aws_lb_listener_rule` resources are hard-pinned to `aws_lb_listener.http` at their current state addresses; four count-gated twins carry the same rules on the HTTPS listener."
  - "Zero-diff under today's inputs is argued structurally and validated with Terraform 1.7; the rendered two-workspace plan is the human gate's evidence."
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

# Seam Plan: 0001 - ALB redirect and rule placement behind an explicit opt-in flag

Front matter above is the skim index. Sections below are the full reviewable body.

## Human Summary

The load balancer currently ties three unrelated behaviors to one setting: turning on a TLS certificate would also switch plain-HTTP traffic to a redirect and move every routing rule off the plain-HTTP port. This seam separates them, so the redirect becomes a deliberate switch that is off by default and the routing rules stay where they are.

It goes now because the certificate work is the next checklist item, and landing a certificate under today's wiring would flip the redirect on by itself — which, with the CDN still fetching this origin over plain HTTP, means every proxied request loops forever.

Nothing changes observably. The redirect switch ships off, no certificate is set in either environment, and the rendered infrastructure is intended to be byte-identical to what runs today.

**Tier 3 detail.** The risky change is that every `aws_lb_listener_rule` in the module stops taking its listener from a conditional expression and takes it from a fixed listener instead; `listener_arn` is a ForceNew attribute, so a wrong value destroys and recreates live routing rules. It is carried by the four rule resources in `infra/modules/alb/main.tf` (`auth_complete_to_web` :178-195, `api_routes` :198-214, `analytics_host` :217-236, `metabase_host` :239-266). Blast radius if the zero-diff argument is wrong: staging routing for `/auth/complete`, `/api/*`, `/health`, `/auth/*`, and the analytics and metabase hosts is briefly destroyed and recreated by an unattended apply. Out of scope: no certificate, no DNS, no security-group, and no root-module or tfvars change.

## Discovery Summary

- The coupling is one expression, used three ways. `local.listener_arn` (`infra/modules/alb/main.tf:174`) resolves to `aws_lb_listener.https[0].arn` the moment `certificate_arn` is non-empty, and all four rule resources consume it. Landing a certificate therefore re-parents four rules in the same apply that creates the HTTPS listener, and `listener_arn` is ForceNew — the rules are destroyed and recreated, not moved.
- The redirect is already conditional, but on the wrong input. `aws_lb_listener.http` (:118-149) selects between a 301 redirect and a forward via two `dynamic "default_action"` blocks keyed on `var.certificate_arn != ""` and `var.certificate_arn == ""`. The shape needed by locked decision 4 already exists; only the predicate is wrong.
- Both live workspaces are on the inert branch of every one of these conditionals. `certificate_arn` is unset in `infra/environments/staging/terraform.tfvars` and `infra/environments/prod/terraform.tfvars`, and appears elsewhere only as a commented sample in `infra/terraform.tfvars.example`. So `local.listener_arn` currently equals `aws_lb_listener.http.arn` in both workspaces — which is what makes an explicit re-pin a zero-value change.
- **Surprise 1 — a stale in-file comment understates the pinned Terraform version.** The comment block above the `metabase_host` rule reads *"Cross-variable `validation` blocks need Terraform >= 1.9; this repo pins >= 1.5"*, but `infra/versions.tf:2` reads `required_version = ">= 1.7.0"`. The comment's conclusion still holds (1.7 < 1.9, so cross-variable `validation` is unavailable) but its premise is wrong. Correcting the comment is a docs edit and belongs to CH-007; this seam leaves it untouched.
- **Surprise 2 — the local `terraform` binary cannot run this module.** The bare `terraform` on this checkout's PATH is 1.5.7, below the `>= 1.7.0` floor in `infra/versions.tf:2`. CI (`.github/workflows/ci.yml:380-387`) and deploy (`.github/workflows/deploy-web.yml:303-310`) both use 1.7. Verification must use a 1.7.x binary; the PATH binary would fail on the version constraint rather than on this seam's syntax.
- **Surprise 3 — no plan/apply gap on staging.** `deploy-web.yml:400-451` runs `terraform plan` and `terraform apply` consecutively with no approval step between them, and merging to `main` triggers it against staging automatically. Prod runs only on manual dispatch. This seam's PR targets `feat/rl412`, so this seam's own merge does not trigger an apply; the trigger fires when base PR #455 reaches `main`.
- Nothing outside the module can observe listener topology. No file outside `infra/modules/alb/` references an `aws_lb_listener` or `aws_lb_listener_rule` address, and `infra/modules/alb/outputs.tf` exports only `alb_dns_name` and `alb_zone_id`, consumed by the root Cloudflare DNS records. The module is free to re-shape listener wiring without a coordinated root change.
- The module cannot self-guard the loop hazard. It has no Cloudflare provider and receives no input describing Cloudflare zone state, so no expression inside it can detect that the CDN fetches the origin over plain HTTP. That guard is necessarily human, which is why the flag ships off and CH-005 is the human-gated enable.

## Seam Boundary

- **Smallest slice now**: one commit touching `infra/modules/alb/variables.tf` (add `http_to_https_redirect_enabled`) and `infra/modules/alb/main.tf` (re-key the port-80 `default_action` blocks onto the new flag, add a precondition on `aws_lb_listener.http`, pin the four existing rules to `aws_lb_listener.http.arn`, add four count-gated HTTPS rule twins, delete `local.listener_arn`).
- **Checklist coverage**: CH-001.
- **Explicit non-scope**: ACM certificates and Cloudflare validation records (CH-002); root `infra/main.tf` and `infra/variables.tf` pass-through for the new flag plus any tfvars flip (deferred — see Design Decision 5); enabling the redirect anywhere (CH-005); removing the transitional rule duplication (CH-005); security-group changes (CH-006); docs, including the stale version comment in Surprise 1 (CH-007).
- **Why this is not smaller**: the flag and the rule pinning are one change, not two. Splitting them leaves an intermediate commit where the redirect is flag-controlled but the rules still hang off `local.listener_arn` — in that state, CH-002 setting a certificate still re-parents four rules and still strips port 80 of its rule set, so the hazard the seam exists to remove would survive the first half. Deleting `local.listener_arn` in a separate commit is likewise not viable: the local has no meaning once the rules are pinned, and leaving it live is the exact trap the seam removes.

## Tier Rationale and Gates

- **Tier evidence**: this is Tier 2-shaped under **Approval Tiers** — a mechanical restructure whose every changed expression evaluates, under the inputs both live workspaces actually carry, to the value it evaluates to today. It is nonetheless filed Tier 3 because locked decision 7 grants Tier 2 only to a seam that *verifiably* changes no live behavior, and the verification that would establish that is a rendered `terraform plan` against both workspaces. This checkout cannot render one: it has an AWS identity that reaches the S3 state backend and the DynamoDB lock table, but not the ~30 `-var` values or the Stripe, Temporal, and Cloudflare provider credentials that `deploy-web.yml:400-451` supplies. What remains available — `terraform validate` plus a structural argument — is an argument, not a verification. Combined with a merge path that applies to staging with no approval gap (`deploy-web.yml:400-451`) and a ForceNew attribute on live routing rules, the correct call under "if unsure, default Tier 3" is Tier 3.
- **Counter-argument considered**: `docs/plans/2026-07-06-analytics-collector.md` seam 0022 shipped an inert infra-only seam on `terraform validate` plus a structural proof table, leaving remote-state plan checks as operator gates. That precedent is adopted here for the *shape of the evidence* — the structural proof table below is modeled on it — but it does not settle the *gate*. Seam 0022's cited evidence set is what this seam also produces; the difference is that this seam's inert branch is protected by a ForceNew re-parenting attribute, so the cost of the structural argument being wrong is destroyed live rules rather than a no-op. Precedent on evidence format does not override an explicit locked decision on tier.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before implementation begins; reviewer approval of the report plus a `/discuss` human approval before the final commit and any publication (per **Review Process**). The human plan gate is the place to accept or reject the substitution of a structural proof for a rendered plan. The human report gate is where operator-run `terraform plan` output for both workspaces lands, per the Test Plan.
- **Risk alignment**: the matrix below has one row at `Agent must confirm with user` — the zero-diff claim — and it is the row the tier exists for. The remaining rows are addressed in-seam or handed to CH-005. The tier is not inflated by bundling: every change here serves the single decoupling, and no independent concern is riding along.

## Design Decisions

### 1. Rule placement mechanism: duplicate resources, not `for_each`

- **Options considered**: (a) convert each of the four `aws_lb_listener_rule` resources to `for_each` over a set of listener keys such as `["http", "https"]`, with `moved` blocks mapping every old address; (b) leave the four existing resources at their current addresses, pinned to the HTTP listener, and add four new sibling resources gated on the HTTPS listener existing; (c) leave the rules on `local.listener_arn` and change only the redirect flag.
- **Approach chosen**: (b).
- **Rationale**: (c) fails CH-001's acceptance outright — under (c), a certificate still moves all four rules to the HTTPS listener and port 80 keeps no rule set at all. (a) is the tidier end state but pays for it in state churn: converting a single-instance resource to `for_each` changes its address (`aws_lb_listener_rule.api_routes` → `aws_lb_listener_rule.api_routes["http"]`), and Terraform plans a destroy/create for the old address unless `moved` blocks map every address. That makes the seam's zero-diff property depend on a complete and correct `moved` map — six source addresses across four resources once the `count`-gated analytics and metabase rules are included — verified in a checkout that cannot render a plan. (b) leaves every existing state address untouched and every existing attribute value unchanged, so the zero-diff property follows from the resources not being edited in any way that reaches state, not from a mapping being right. The master plan independently confirms this shape: CH-005 is specified to remove "the transitional rule duplication introduced by CH-001", so duplication is the sanctioned intermediate, not a workaround. Priority collision is a non-issue — ALB listener-rule priorities are namespaced per listener, so the twins reuse 90, 100, 50, and 60 unchanged, which keeps the parity between each pair readable at a glance.

### 2. Delete `local.listener_arn` rather than keep it

- **Options considered**: keep the local for future use; keep it but stop consuming it; delete it.
- **Approach chosen**: delete `infra/modules/alb/main.tf:174`.
- **Rationale**: the local is the coupling. Its only purpose is to re-parent rules when a certificate appears, which is precisely the behavior CH-001 removes; leaving it defined and unconsumed leaves a loaded expression that the next person to add a listener rule will reach for by pattern-match. Locals hold no state, so removing it cannot produce a plan diff — this deletion is free in a way the resource-level changes are not. Nothing outside `infra/modules/alb/` can reference it.

### 3. Guard the flag with a `lifecycle.precondition` on `aws_lb_listener.http`

- **Options considered**: (a) a cross-variable `validation` block on `http_to_https_redirect_enabled` referencing `var.certificate_arn`; (b) `lifecycle.precondition` on `aws_lb_listener.https`; (c) `lifecycle.precondition` on `aws_lb_listener.http`; (d) no guard.
- **Approach chosen**: (c), with condition `var.http_to_https_redirect_enabled == false || var.certificate_arn != ""` and an error message naming both variables and stating that a port-80 redirect requires an HTTPS listener to redirect to.
- **Rationale**: (d) loses because the flag's whole point is that it is independent of `certificate_arn`, and independence makes the combination "redirect on, no certificate" newly reachable — port 80 would 301 to a port that no listener serves. (a) loses on version: cross-variable `validation` shipped in Terraform 1.9, `infra/versions.tf:2` pins `>= 1.7.0`, and both CI (`ci.yml:380-387`) and deploy (`deploy-web.yml:303-310`) run 1.7, so the block would fail there even though the constraint has no upper bound. (b) loses on the exact case it needs to catch: `aws_lb_listener.https` has `count = var.certificate_arn != "" ? 1 : 0`, so with no certificate the resource has zero instances and its precondition never evaluates — the guard would be absent precisely when the misconfiguration is present. (c) attaches to a resource that always exists. `lifecycle.precondition` shipped in Terraform 1.2 and is already the module's established answer to this class of problem: the `metabase_host` rule (:239-266) carries `lifecycle { precondition { condition = var.metabase_host != "" ... } }` for the same reason.

### 4. Keep `certificate_arn` as the sole gate on the HTTPS listener

- **Options considered**: gate `aws_lb_listener.https` on the new flag as well; leave `count = var.certificate_arn != "" ? 1 : 0` unchanged.
- **Approach chosen**: leave it unchanged.
- **Rationale**: locked decision 4 requires that enabling a certificate never implicitly change port-80 behavior. It does not require the converse. A certificate existing is exactly the condition under which an HTTPS listener should exist, and coupling the listener's existence to the redirect flag would make the flag do two jobs again — the mistake this seam is undoing. The decoupling is one-directional by design: `certificate_arn` governs port 443, `http_to_https_redirect_enabled` governs port 80.

### 5. Root plumbing defers; it does not land here

- **Options considered**: add the `http_to_https_redirect_enabled` pass-through to `infra/main.tf` and `infra/variables.tf` now (the master plan lists root plumbing as a likely-touch for CH-001); defer it.
- **Approach chosen**: defer. The module variable defaults to `false` and the root `module "alb"` block passes nothing for it.
- **Rationale**: the scope's boundary excludes root `infra/*.tf` edits, and the known-unknown instructs re-carving rather than stretching if root wiring proves necessary. It does not: a module variable with a default is complete without a caller, and the root pass-through would be inert wiring for a flag no tfvars file sets. The pass-through has a natural owner — CH-005 is the seam that enables the redirect in production, and that is the first moment an operator needs to set the flag from outside the module. Landing it here would also widen the seam's diff into the root module, which is where the ~30 `-var` values from `deploy-web.yml:400-451` are consumed, for no behavioral gain. **Decision rule for the implementer**: if implementation discovers that the module cannot be validated without a root change, stop and re-carve — do not add root files to this seam.

### 6. Keep the two-`dynamic`-block shape on the port-80 default action

- **Options considered**: replace the two `dynamic "default_action"` blocks with a single static block driven by conditional expressions; keep both blocks and re-key their `for_each`.
- **Approach chosen**: keep both blocks; change only the `for_each` predicates.
- **Rationale**: a redirect action and a forward action are different block bodies, not different values of the same attribute, so a single static block cannot express the choice. Re-keying the predicates is also the minimum edit: the redirect body (301 to port 443) and the forward body (to `aws_lb_target_group.web`) stay byte-identical, which keeps the diff reviewable as a two-line predicate change rather than a rewrite of :118-149.

## Proposed Code Changes

### `infra/modules/alb/variables.tf`

Add one variable. Advances CH-001.

```hcl
variable "http_to_https_redirect_enabled" {
  type    = bool
  default = false
}
```

The name follows the module's existing predicate convention (`analytics_enabled`, `metabase_enabled`). Default `false` is required by locked decision 4 — the redirect is opt-in, and no live workspace opts in. The description must state that the flag controls only the port-80 default action and that enabling it requires a certificate.

### `infra/modules/alb/main.tf`

All entries advance CH-001.

1. **`aws_lb_listener.http` (:118-149) — re-key both `default_action` blocks.** The redirect block's `for_each` becomes `var.http_to_https_redirect_enabled ? [1] : []`; the forward block's becomes `var.http_to_https_redirect_enabled ? [] : [1]`. Both block bodies are unchanged. `var.certificate_arn` no longer appears anywhere in this resource. Invariant: exactly one of the two blocks is active for any input, which the mutually exclusive predicates guarantee.
2. **`aws_lb_listener.http` — add `lifecycle { precondition { ... } }`.** Condition `var.http_to_https_redirect_enabled == false || var.certificate_arn != ""`. Error message names both variables. Placement rationale is Design Decision 3.
3. **`locals` (:174) — delete `listener_arn`.** The block is removed if `listener_arn` is its only member; otherwise only that entry is removed. After this change `local.listener_arn` must have zero references in the module.
4. **`aws_lb_listener.https` (:152-171) — unchanged.** Explicitly stated so the implementer does not re-gate it on the new flag.
5. **The four existing `aws_lb_listener_rule` resources — set `listener_arn = aws_lb_listener.http.arn`.** Applies to `auth_complete_to_web` (:178-195), `api_routes` (:198-214), `analytics_host` (:217-236), and `metabase_host` (:239-266). No other attribute of these four resources changes: priorities stay 90, 100, 50, 60; conditions, target groups, `count` expressions on the analytics and metabase rules, and the `metabase_host` precondition all stay exactly as they are. **Invariant: none of these four resources may gain or lose `count` or `for_each`, and none may be renamed** — their state addresses are frozen, and that freezing is what makes the seam inert.
6. **Add four HTTPS twin rules.** Named `auth_complete_to_web_https`, `api_routes_https`, `analytics_host_https`, `metabase_host_https`, each with `listener_arn = aws_lb_listener.https[0].arn` and each otherwise a copy of its counterpart — same priority number, same conditions, same target group, and for `metabase_host_https` the same `lifecycle.precondition` on `var.metabase_host`. Gating:

   | Twin | `count` |
   | --- | --- |
   | `auth_complete_to_web_https` | `var.certificate_arn != "" ? 1 : 0` |
   | `api_routes_https` | `var.certificate_arn != "" ? 1 : 0` |
   | `analytics_host_https` | `var.certificate_arn != "" && var.analytics_enabled ? 1 : 0` |
   | `metabase_host_https` | `var.certificate_arn != "" && var.metabase_enabled ? 1 : 0` |

   Every twin's `count` is 0 in both live workspaces because `certificate_arn` is unset in both. Each twin carries a `# TODO @agent: CH-005 will remove this` comment (see Deferred Cleanup).

### `infra/modules/alb/outputs.tf`

Unchanged. The module exports `alb_dns_name` and `alb_zone_id` only, no listener address is exported, and no consumer needs one — stated so the implementer does not add a listener output "for CH-002".

## Production Deploy Safety

- The PR targets `feat/rl412`, not `main`. Merging this seam's PR does not trigger `deploy-web.yml`; that fires when base PR #455 reaches `main`, at which point the staging workspace applies automatically with no approval step between `plan` and `apply` (`deploy-web.yml:400-451`). The zero-diff property is therefore the whole of the deploy safety story, and it is what the human report gate must accept.
- Prod applies only on manual dispatch, so no prod change can occur as a side effect of this stack merging.
- Nothing in this seam is enabled by default: `http_to_https_redirect_enabled` defaults to `false`, no tfvars file sets it, and the root module does not pass it. The redirect is unreachable in both live workspaces until CH-005.
- Rebase onto `origin/main` if #455 merges before this PR, per **Branching Strategy**.

## Test Plan

The module has no automated test harness; the infra job at `ci.yml:380-387` runs `terraform validate` only. The Rust build/test job at `ci.yml:212-241` is unrelated and must not be invoked for this seam.

**Commands the implementer runs.** All use a Terraform 1.7.x binary invoked by explicit path — the bare `terraform` on this checkout's PATH is 1.5.7 and fails the `>= 1.7.0` constraint at `infra/versions.tf:2` before reaching this seam's syntax. `infra/versions.tf` must not be edited to accommodate the local binary.

1. `cd infra && terraform init -backend=false && terraform validate` — mirrors `ci.yml:380-387`. Expected: `Success! The configuration is valid.`
2. `terraform fmt -check -recursive infra/modules/alb` — expected: no output.
3. `grep -rn "local.listener_arn" infra/modules/alb/` — expected: no matches, proving change 3 is complete.
4. `grep -c "^resource \"aws_lb_listener_rule\"" infra/modules/alb/main.tf` — expected: `8`.

**Structural zero-diff proof table.** The report must carry a table with one row per changed expression, giving its value before and after under the inputs both live workspaces actually carry (`certificate_arn = ""`, `http_to_https_redirect_enabled = false`, `analytics_enabled` and `metabase_enabled` at their workspace values). Rows required: the port-80 redirect block's `for_each`; the port-80 forward block's `for_each`; `aws_lb_listener.https.count`; the `listener_arn` of each of the four existing rules; the `count` of each of the four twins. Every row must show before and after resolving to the same value, and the four rule rows must additionally state that the resource address is unchanged. This follows the evidence shape of `docs/plans/2026-07-06-analytics-collector.md` seam 0022.

**Operator gate (not runnable here).** `terraform plan` against the staging workspace and against the prod workspace, each expecting `No changes. Your infrastructure matches the configuration.` This checkout has state-backend and lock-table access but not the ~30 `-var` values or the Stripe, Temporal, and Cloudflare provider credentials supplied by `deploy-web.yml:400-451`, so it cannot render either plan. Both plans are the human report gate's evidence and must be produced before the final commit.

**Slow-path verification**: not applicable — there is no slow path for this module beyond the plans named above, and those are gated rather than optional.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| The structural zero-diff argument is wrong and a rendered plan shows a diff | The unattended staging apply (`deploy-web.yml:400-451`) destroys and recreates the four routing rules; `/auth/complete`, `/api/*`, `/health`, `/auth/*` and the analytics and metabase hosts break until recreation completes | Agent must confirm with user | Addressed — Tier 3, with both workspace plans required at the human report gate |
| Implementer converts the four existing rules to `for_each` for symmetry with the twins | Every rule's state address changes; Terraform plans destroy/create for the old addresses absent a complete `moved` map, turning an inert seam into a live one | Agent may decide | Addressed — Design Decision 1 and the frozen-address invariant in Proposed Code Changes item 5 |
| `http_to_https_redirect_enabled = true` is set while `certificate_arn` is unset | Port 80 issues a 301 to port 443 where no listener exists; every request to the ALB fails | Agent must check instructions | Addressed — precondition on `aws_lb_listener.http`, Design Decision 3 |
| The redirect is enabled while Cloudflare still fetches the origin over plain HTTP | Infinite redirect loop for every proxied request, per the risk register | Agent must ask user what to do | Deferred to CH-005 — the module has no Cloudflare input and cannot detect this; the flag ships `false` and CH-005 is the human-gated enable |
| Twin rules are added but CH-005 never removes them | Two maintained copies of every routing rule drift apart | Agent may decide | Addressed — `# TODO @agent: CH-005` on each twin, Deferred Cleanup |
| Reusing priorities 90, 100, 50, 60 on the twins collides with the originals | Apply fails on duplicate priority | Agent may decide | Addressed — priorities are namespaced per listener, so the same number may exist on two listeners |
| Verification is run with the PATH `terraform` (1.5.7) | `init` fails the `>= 1.7.0` constraint at `infra/versions.tf:2`; the failure is misread as a defect in this seam, or the constraint is "fixed" by editing `versions.tf` | Agent may decide | Addressed — Test Plan pins a 1.7.x binary and forbids editing `versions.tf` |
| Once CH-005 enables the redirect, port-80 rules still match first, so only unmatched paths are redirected | The redirect appears to "not work" for `/api/*`, `/health`, `/auth/*` and the analytics and metabase hosts | Agent may decide | Deferred to CH-005 — flagged here because it is a direct consequence of keeping port 80's rule set, and it is why CH-005 pairs the enable with removing the duplication |
| Root pass-through turns out to be required for this seam | Boundary stretch into `infra/main.tf` and `infra/variables.tf` | Agent must confirm with user | Addressed — Design Decision 5 pins the stop-and-re-carve rule |

## Deferred Cleanup

The four HTTPS twin rules in `infra/modules/alb/main.tf` — `auth_complete_to_web_https`, `api_routes_https`, `analytics_host_https`, `metabase_host_https` — are transitional. They exist so that port 80 keeps its full rule set while a future HTTPS listener carries the same rules, which is CH-001's acceptance criterion; they duplicate the four originals for as long as both listeners must be served. CH-005 removes the duplication when it enables the redirect in production as a human-gated step. Each twin resource carries `# TODO @agent: CH-005 will remove this` (HCL comment syntax) as its first line.
