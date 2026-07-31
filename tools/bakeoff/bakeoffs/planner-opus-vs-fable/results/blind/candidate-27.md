---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB redirect opt-in flag and per-listener rule split"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** because the only pre-merge evidence obtainable from this checkout is structural, and merging to `main` auto-applies the staging workspace with no approval step between plan and apply."
checklist_ids: ["CH-001"]
branch: "feat/rl412-ch-001-alb-redirect-flag"
pr_strategy: "one_pr_per_seam"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from `feat/rl412`, PR targets `feat/rl412`; rebase onto `origin/main` if #455 merges first."
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "The ALB module currently derives both port-80 behavior and listener-rule placement from `var.certificate_arn`, so the first apply that lands a certificate would simultaneously turn port 80 into a 301 and reparent all four listener rules onto the HTTPS listener. This seam breaks that coupling before any certificate exists: the redirect moves behind its own opt-in flag, and the rule set is split into an HTTP-attached copy and a certificate-gated HTTPS-attached copy, so the redirect and the rules can be enabled independently and by separate checklist items."
summary: "Put the ALB port-80 HTTP→HTTPS redirect behind an explicit opt-in flag and give the HTTPS listener its own rule copies, with zero rendered-plan change in both live workspaces."
key_points:
  - "New module variable `http_to_https_redirect_enabled` (bool, default false) is the sole control of the port-80 redirect; `certificate_arn` no longer appears in `aws_lb_listener.http`."
  - "Rules are duplicated into `*_https` twins gated on `local.https_enabled` rather than converted to `for_each`, so no resource state address changes and no `moved` blocks are needed."
  - "Zero-diff is proven structurally in CI and confirmed by an operator `terraform plan` against both workspaces at the human gate."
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
created_at: "2026-07-24"
---

# Seam Plan: 0001 - ALB redirect opt-in flag and per-listener rule split

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

The load balancer's HTTP→HTTPS redirect becomes an explicit switch that an operator turns on deliberately, instead of something that turns itself on the moment a TLS certificate is attached. Routing rules are also given a second copy pre-attached to the future HTTPS listener, so port 80 keeps serving its full rule set while HTTPS is being brought up. This is done now because the CDN in front of these hosts still fetches the origin over plain HTTP, and an origin-side 301 under those conditions produces an infinite redirect loop on every proxied request; the switch must exist and be off before a certificate can land in CH-002.

Nothing changes observably. Both live workspaces leave `certificate_arn` unset and the new flag defaults to off, so the rendered infrastructure is byte-identical before and after.

Tier 3 detail: the risky change is the rewrite of the two `dynamic "default_action"` blocks on `aws_lb_listener.http` in `infra/modules/alb/main.tf:118-149`, which changes what predicate selects port-80 behavior. Blast radius is the ALB's port-80 default action and the four listener rules attached to it; if the structural zero-diff argument is wrong, the merge auto-applies to staging and destroys and recreates live listener rules. Certificates, Cloudflare, DNS, security groups, and any actual enabling of the redirect are out of scope.

## Discovery Summary

- All four `aws_lb_listener_rule` resources take `listener_arn = local.listener_arn` (`infra/modules/alb/main.tf:174`), and that local flips to `aws_lb_listener.https[0].arn` the moment `certificate_arn` is non-empty. `listener_arn` is ForceNew. So the single apply that first lands a certificate would destroy and recreate `auth_complete_to_web`, `api_routes`, and both conditional host rules, while simultaneously flipping port 80 to a 301. That combined blast is precisely what CH-001 exists to defuse.
- `certificate_arn` is unset in `infra/environments/staging/terraform.tfvars` and `infra/environments/prod/terraform.tfvars`, and its only other occurrence is a commented sample in `infra/terraform.tfvars.example`. Every certificate-keyed branch in the module is therefore inert in both live workspaces today, which is what makes a zero-diff restructure possible at all.
- Nothing outside `infra/modules/alb/` references `aws_lb_listener` or `aws_lb_listener_rule` addresses, and `infra/modules/alb/outputs.tf` exports only `alb_dns_name` and `alb_zone_id`. Listener and rule addressing is module-internal, so this seam cannot break a root-level reference.
- The comment above `metabase_host` states the repo pins Terraform `>= 1.5`, but `infra/versions.tf:2` reads `required_version = ">= 1.7.0"`. The comment is stale. Its conclusion still holds — cross-variable `validation` shipped in 1.9 and is unavailable at 1.7 — so `lifecycle.precondition` remains the only cross-variable guard mechanism available here. The comment is not edited by this seam; correcting it belongs to CH-007.
- The bare `terraform` on this checkout's PATH is 1.5.7, below the module's own `required_version`. Local verification requires a 1.7.x binary; see Test Plan for the decision rule when none is available.

## Seam Boundary

- **Smallest slice now**: one commit against `infra/modules/alb/main.tf` and `infra/modules/alb/variables.tf` — add `var.http_to_https_redirect_enabled`, rekey the two port-80 `dynamic "default_action"` blocks onto it, add a `lifecycle.precondition` on `aws_lb_listener.http`, replace `locals.listener_arn` with `locals.https_enabled`, repoint the four existing rules at `aws_lb_listener.http.arn`, and add four `*_https` rule twins gated on `local.https_enabled`.
- **Checklist coverage**: CH-001. This seam completes CH-001's module-side acceptance; it does not enable anything.
- **Explicit non-scope**: ACM certificates and Cloudflare validation records (CH-002); root `infra/main.tf` and `infra/variables.tf` pass-through plus tfvars flag flips (CH-005, see Design Decision 5); enabling the redirect anywhere (CH-005); removing the transitional rule duplication (CH-005); security group changes (CH-006); documentation (CH-007). `infra/modules/alb/outputs.tf` is not touched.
- **Why this is not smaller**: the flag and the rule split cannot be separated. Adding the flag alone leaves the rules still following `local.listener_arn`, so the reparenting hazard survives and CH-001's acceptance — "port 80 keeps its full rule set while a future HTTPS listener carries the same rules" — is unmet. Splitting the rules alone leaves port-80 behavior keyed on `certificate_arn`, violating locked decision 4. Either half alone also breaks the zero-diff argument's central claim, which is that *no* predicate governing a live resource still reads `certificate_arn` except the HTTPS listener's own existence.

## Tier Rationale and Gates

- **Tier evidence**: locked decision 7 defaults RL-412 to Tier 3 and permits Tier 2 only when a seam **verifiably** changes no live behavior. The scope's provisional Tier 2 is not sustained. The zero-diff claim is the entire safety argument of this seam, and this checkout cannot verify it: it lacks the ~30 `-var` values and the Stripe, Temporal, and Cloudflare provider credentials that `deploy-web.yml:400-451` supplies, and the PATH `terraform` is 1.5.7. The strongest evidence obtainable before merge is `terraform validate` plus a structural argument — that is an argument, not a verification. This maps to **Approval Tiers** Tier 3 rather than Tier 2's "mechanical no-behavior-change", because Tier 2's tolerance for asynchronous human review assumes a wrong call is discoverable before it reaches an environment, and here it is not.
- **Why the Tier 2 case loses**: seam 0022 of `docs/plans/2026-07-06-analytics-collector.md` did ship an inert infra-only seam on `terraform validate` plus a structural proof table, with remote-state plan checks left as operator gates. That precedent supports the *evidence shape* used below, not the tier. It relied on an operator gate, and merging to `main` here triggers `deploy-web.yml` against staging automatically with no gap between `terraform plan` and `terraform apply`. Tier 3 is the mechanism that puts a human in front of that apply; calling it Tier 2 would assert the operator gate exists while removing the only gate that creates it.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before implementation; report-reviewer approval plus a `/discuss` human approval before the final commit and any publication, per **Review Process**. The human plan gate is where the operator runs the two-workspace `terraform plan` named in the Test Plan; its "No changes" output is the gate evidence, and a non-empty diff routes back to this planner rather than to the implementer.
- **Risk alignment**: every row in the risk matrix below is a property of one surface — the port-80 default action and the rules hanging off it. The tier is not high because independent concerns were bundled; it is high because the one concern is applied automatically to staging on merge.

## Design Decisions

### 1. Dual-listener rule mechanism: parallel `*_https` resources

- **Options considered**: (a) convert each `aws_lb_listener_rule` to `for_each` over a listener-key set such as `["http", "https"]`, with `moved` blocks for every old address; (b) keep the four existing resources permanently attached to `aws_lb_listener.http` and add four new `*_https` resources gated on the certificate; (c) leave rule placement alone in this seam and duplicate later.
- **Approach chosen**: (b). The four existing addresses keep their names and become permanently HTTP-attached. Four new resources — `auth_complete_to_web_https`, `api_routes_https`, `analytics_host_https`, `metabase_host_https` — carry identical priorities, actions, and conditions against `aws_lb_listener.https[0].arn`.
- **Rationale**: (a) changes the state address of every rule, for example `aws_lb_listener_rule.api_routes` to `aws_lb_listener_rule.api_routes["http"]`, and Terraform plans a destroy and create for each old address unless a `moved` block maps it. That places the seam's entire safety on eight correctly-written `moved` blocks — four of which must also collapse a `count` index, since `analytics_host` and `metabase_host` are `count`-gated today — inside a seam whose merge auto-applies to staging. A single missed or mistyped mapping destroys and recreates live routing rules. (b) changes no state address at all, so the destroy-and-create failure mode is structurally unavailable rather than merely avoided; the only value that moves is `listener_arn`, and it moves from `local.listener_arn` to `aws_lb_listener.http.arn`, which are the same value while `certificate_arn` is unset. (c) fails CH-001's acceptance outright. The cost of (b) is four duplicated resource blocks, which the master plan already anticipates: CH-005 "removes the transitional rule duplication introduced by CH-001".
- **Boundary note**: the new resources are additional instances of `aws_lb_listener_rule`, a type already present in the module, and they render zero instances while `certificate_arn` is unset. This stays inside the scope's "no new AWS resource types" constraint.
- **Priorities**: the twins reuse 90, 100, 50, and 60 unchanged. ALB listener-rule priorities are namespaced per listener, so the same number on two listeners is legal.

### 2. Flag name, type, and semantics

- **Options considered**: `enable_https_redirect`, `redirect_http_to_https`, `http_to_https_redirect_enabled`.
- **Approach chosen**: `http_to_https_redirect_enabled`, `type = bool`, `default = false`, declared in `infra/modules/alb/variables.tf`.
- **Rationale**: the module's existing boolean inputs are `analytics_enabled` and `metabase_enabled`, so the `_enabled` suffix is the established local pattern and the alternatives break it. The name states the direction explicitly, which matters because the wrong direction is the outage. `default = false` is what keeps the root module free of changes in this seam and what makes the seam inert.
- **No `validation` block**: a single-variable validation on a bool asserts nothing, and the useful assertion is cross-variable, which requires Terraform 1.9 against a `>= 1.7.0` pin. Decision 3 handles it instead.

### 3. Guard against redirect-enabled-without-certificate

- **Options considered**: (a) the flag alone drives the redirect, with no guard; (b) an AND guard, so the redirect renders only when `var.http_to_https_redirect_enabled && var.certificate_arn != ""`; (c) the flag alone drives the redirect, plus a `lifecycle.precondition` on `aws_lb_listener.http` rejecting the flag-on / certificate-empty combination at plan time.
- **Approach chosen**: (c). The precondition condition is `!var.http_to_https_redirect_enabled || var.certificate_arn != ""`, with an error message naming both inputs.
- **Rationale**: (a) lets an operator redirect port 80 to a port that has no listener, since `aws_lb_listener.https` renders zero instances without a certificate; every request would then be 301'd into a refused connection. (b) prevents that, but silently: the CH-005 operator flips the flag, sees a successful apply, and gets no redirect and no message. Silent no-ops on a flag whose whole purpose is a deliberate human-gated cutover are worse than a failed plan. (c) keeps the flag as the single source of port-80 behavior, which is what locked decision 4 requires, while making the broken combination a loud plan-time failure. `lifecycle.precondition` shipped in Terraform 1.2 and is already used in this module on `metabase_host`, so the mechanism and the version floor are both established here.
- **Not an implicit coupling**: locked decision 4 forbids a certificate from implicitly changing port-80 behavior. A precondition never changes behavior; it refuses to plan. Adding a certificate still cannot turn the redirect on.

### 4. Replace `locals.listener_arn` with `locals.https_enabled`

- **Options considered**: (a) leave `locals.listener_arn` in place and simply stop using it; (b) delete it and have each resource reference its listener directly; (c) delete it and add `locals.https_enabled = var.certificate_arn != ""` used by both the HTTPS listener's `count` and the four `*_https` rules' `count`.
- **Approach chosen**: (c).
- **Rationale**: `local.listener_arn` encodes "whichever listener currently exists", and that expression *is* the reparenting hazard. Leaving it, as in (a), leaves a loaded gun for the next editor who needs a listener ARN. (b) removes the hazard but re-states the predicate `var.certificate_arn != ""` in five places, where a future edit can desynchronize the HTTPS listener from its own rules. (c) makes the invariant textual: the HTTPS listener and its four rules read one local, so they cannot disagree about whether HTTPS exists. Substituting `local.https_enabled ? 1 : 0` for the identical inline expression on `aws_lb_listener.https` is value-identical and therefore diff-free, and locals hold no state so removing `listener_arn` cannot move a resource address.

### 5. Root plumbing defers to CH-005

- **Options considered**: (a) add the pass-through in `infra/main.tf` and `infra/variables.tf` now; (b) defer all root wiring; (c) conclude root wiring is required now and re-carve the seam, as the scope's `known_unknowns` instructs.
- **Approach chosen**: (b). Root `infra/main.tf`'s `module "alb"` block passes nothing for the new variable and is not edited.
- **Rationale**: the variable's `default = false` makes omission legal, and the module renders identically whether the root passes `false` or passes nothing. Root plumbing exists only to let a tfvars value reach the flag, and the only reason to set that value is to turn the redirect on — which is CH-005's human-gated step and explicitly non-scope here. Adding an unusable pass-through now would put root files in a seam whose zero-diff proof is workspace-wide, for no behavioral gain. This resolves the scope's first known unknown as "defer"; no re-carve under (c) is needed, because nothing in this seam's acceptance requires a root-reachable value.

### 6. Zero-diff proof standard

- **Options considered**: (a) `terraform plan` against both live workspaces with real backends and credentials, run by the implementer; (b) `terraform validate` plus a structural proof table only; (c) `terraform validate` plus a structural proof table produced by the implementer, with the two-workspace `terraform plan` run by an operator at the Tier 3 human gate.
- **Approach chosen**: (c).
- **Rationale**: (a) is impossible from this checkout, which has an AWS identity for the S3 state backend and the DynamoDB lock table but not the `-var` values or the Stripe, Temporal, and Cloudflare provider credentials supplied by `deploy-web.yml:400-451`; a plan attempted without them fails on provider configuration, not on the ALB module, and proves nothing. (b) alone is the seam-0022 shape and is sufficient for its evidence value, but it leaves no check between merge and the automatic staging apply. (c) uses the Tier 3 gate that this seam already requires to carry the one check that (b) is missing, at no extra process cost. This resolves the scope's third known unknown.

## Proposed Code Changes

All changes are inside `infra/modules/alb/`. They advance CH-001 only.

### `infra/modules/alb/variables.tf`

Add one variable. This is the seam's entire public-interface change.

```hcl
variable "http_to_https_redirect_enabled" {
  type    = bool
  default = false
}
```

Description text is the implementer's; it must state that the flag is independent of `certificate_arn` and that enabling it without a certificate fails the plan.

### `infra/modules/alb/main.tf` — `aws_lb_listener.http` (:118-149)

Rekey both `dynamic "default_action"` blocks off `certificate_arn` and onto the new flag:

- redirect block: `for_each = var.http_to_https_redirect_enabled ? [1] : []`
- forward block: `for_each = var.http_to_https_redirect_enabled ? [] : [1]`

The redirect's 301-to-443 target and the forward's target group `aws_lb_target_group.web` are unchanged. Add `lifecycle { precondition { condition = !var.http_to_https_redirect_enabled || var.certificate_arn != "" ... } }` per Design Decision 3.

**Invariants** the implementer must preserve:

1. `aws_lb_listener.http` renders exactly one `default_action` for every combination of inputs. The two `for_each` expressions are exact complements; they must stay written as complements of the same single predicate, not as two independently-derived conditions.
2. After this change, `var.certificate_arn` appears in `aws_lb_listener.http` only inside the precondition, and nowhere in either `default_action`.

### `infra/modules/alb/main.tf` — locals (:174)

Delete `listener_arn`. Add `https_enabled = var.certificate_arn != ""`.

### `infra/modules/alb/main.tf` — `aws_lb_listener.https` (:152-171)

Change `count` to `local.https_enabled ? 1 : 0`. Port, `certificate_arn`, and the default forward to `aws_lb_target_group.web` are unchanged.

### `infra/modules/alb/main.tf` — the four existing rules (:178-266)

Change `listener_arn` from `local.listener_arn` to `aws_lb_listener.http.arn` on `auth_complete_to_web`, `api_routes`, `analytics_host`, and `metabase_host`. No other attribute changes. `analytics_host` keeps `count = var.analytics_enabled ? 1 : 0`, `metabase_host` keeps `count = var.metabase_enabled ? 1 : 0` and its existing `lifecycle.precondition` on `var.metabase_host`.

### `infra/modules/alb/main.tf` — four new HTTPS twins

Add, adjacent to their HTTP counterparts, with `listener_arn = aws_lb_listener.https[0].arn`:

| Address | `count` | Priority | Action target | Condition |
| --- | --- | --- | --- | --- |
| `aws_lb_listener_rule.auth_complete_to_web_https` | `local.https_enabled ? 1 : 0` | 90 | `aws_lb_target_group.web` | path pattern `/auth/complete` |
| `aws_lb_listener_rule.api_routes_https` | `local.https_enabled ? 1 : 0` | 100 | `aws_lb_target_group.api` | paths `["/api/*", "/health", "/auth/*"]` |
| `aws_lb_listener_rule.analytics_host_https` | `var.analytics_enabled && local.https_enabled ? 1 : 0` | 50 | `aws_lb_target_group.analytics[0]` | host header `var.analytics_host` |
| `aws_lb_listener_rule.metabase_host_https` | `var.metabase_enabled && local.https_enabled ? 1 : 0` | 60 | `aws_lb_target_group.metabase[0]` | host header `var.metabase_host` |

**Invariants**:

3. Each `*_https` rule renders if and only if `local.https_enabled` is true and its twin's own `count` predicate is true. An HTTPS rule must never outlive the HTTPS listener it attaches to.
4. `metabase_host_https` carries the same `lifecycle.precondition` on `var.metabase_host != ""` as `metabase_host`. The guard must not be bypassable by routing through the HTTPS listener.
5. Priorities, actions, and conditions are identical between each twin pair. Divergence is the failure mode CH-005 inherits.

Indexing `aws_lb_listener.https[0].arn` under a `count`-gated resource follows the pattern already present at `main.tf:174`, which resolves correctly in both live workspaces today with `certificate_arn` unset.

### Not changed

`infra/modules/alb/outputs.tf`, `infra/versions.tf`, root `infra/*.tf`, both workspace tfvars files, `infra/terraform.tfvars.example`, and the stale `>= 1.5` comment above `metabase_host`.

## Production Deploy Safety

Per **Branching Strategy**, this seam stacks: branch from `feat/rl412`, PR targets `feat/rl412`, rebase onto `origin/main` if #455 merges first. Nothing here may be pushed or published before the Tier 3 report gate.

Merging to `main` triggers `deploy-web.yml` against the staging workspace automatically, and `deploy-web.yml:400-451` runs `terraform plan` and `terraform apply` consecutively with no approval step between them. There is therefore no post-merge opportunity to inspect the staging plan. The two-workspace operator plan named below must be complete and clean before the human approves the final commit. Prod runs only on manual dispatch and is not reached by this merge.

## Test Plan

The repo has no Terraform test harness; `ci.yml:380-387` runs `terraform init -backend=false && terraform validate` in `infra/` under `terraform_version: "1.7"`, and that is the full automated surface. The Rust build and test job at `ci.yml:212-241` is unrelated to this seam and is not expected to change.

Implementer-run, in order:

1. `terraform -chdir=infra fmt -check -recursive`
2. `terraform -chdir=infra init -backend=false && terraform -chdir=infra validate` — mirrors `ci.yml:380-387` exactly.

**Version decision rule.** Both commands must run under a 1.7.x binary. The PATH `terraform` is 1.5.7, below `infra/versions.tf:2`'s `required_version = ">= 1.7.0"`. If no 1.7.x binary is obtainable, the implementer records "validate not run locally; deferred to `ci.yml:380-387`" in the report and stops. Under no circumstance may `infra/versions.tf` be edited, or a constraint relaxed, to make 1.5.7 run — that would be an out-of-boundary change to a file this seam does not own, and it would silently drop the repo's floor.

3. **Structural proof table**, produced by the implementer into the seam report, following the seam-0022 precedent from `docs/plans/2026-07-06-analytics-collector.md`. One row per affected address — `aws_lb_listener.http`, `aws_lb_listener.https`, and all eight rule addresses — with three columns: the predicate before, the predicate after, and the rendered result under `certificate_arn = ""` and `http_to_https_redirect_enabled = false`. Expected outcome: `aws_lb_listener.http` renders one forward default action before and after; `aws_lb_listener.https` renders zero instances before and after; the four existing rules render with `listener_arn` equal to `aws_lb_listener.http.arn` before and after; the four `*_https` rules render zero instances.

**Operator gate, at the Tier 3 human plan approval.** An operator with the `deploy-web.yml:400-451` variable set and provider credentials runs `terraform plan` against the staging workspace and then the prod workspace on this branch. Expected outcome for both: no changes, zero to add, change, or destroy. Any non-empty diff — including any diff on `aws_lb_listener.http` from the added precondition — is a stop condition that routes back to this plan, not a finding for the implementer to patch.

Slow-path verification is not applicable; the repo's slow paths are the Rust suite and bugatti, neither of which exercises Terraform.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Structural zero-diff argument is wrong and the merge auto-applies to staging | Live listener rules destroyed and recreated; staging routing drops during the apply | Agent must confirm with user | Addressed — Tier 3 human gate carries the two-workspace operator `terraform plan`, per Test Plan |
| An implementer chooses `for_each` over the twin-resource shape and omits a `moved` block | Terraform plans destroy/create for every unmapped rule address | Agent must check instructions | Addressed — Design Decision 1 pins the twin-resource shape and forbids address changes |
| Flag enabled with no certificate | Port 80 301s to a port with no listener; total request failure | Agent must confirm with user | Addressed — `lifecycle.precondition` on `aws_lb_listener.http` fails the plan, per Design Decision 3 |
| Twin rules drift apart when a future rule is added or edited | HTTP and HTTPS listeners route differently; the divergence surfaces only after CH-005 cuts over | Agent must check instructions | Addressed — Invariant 5 plus the Deferred Cleanup marker; CH-005 removes the duplication |
| `*_https` rules render while `aws_lb_listener.https` does not | Plan or apply error on a dangling `listener_arn` reference | Agent may decide | Addressed — Invariant 3, single `local.https_enabled` predicate shared with the listener's `count` |
| Redirect flag defaults to true, or the two `default_action` predicates stop being complements | Port 80 redirects immediately on merge; with the CDN fetching the origin over HTTP this is an infinite redirect loop on every proxied request | Agent must confirm with user | Addressed — `default = false` and Invariants 1 and 2; verified by the operator plan |
| Local `terraform` 1.5.7 used for validate | Init fails on `required_version`, or a tempting fix edits `infra/versions.tf` | Agent may decide | Addressed — Test Plan version decision rule |
| Root plumbing is genuinely needed now rather than at CH-005 | CH-005 has to add plumbing before it can flip the flag | Agent may decide | Addressed — Design Decision 5; module default makes omission legal |

## Deferred Cleanup

The four `*_https` rules and their HTTP twins are a transitional duplicated rule set. They exist because port 80 must keep serving its full rule set while HTTPS is stood up, and both listeners must carry the same routing until the cutover.

Mark the duplication with a single Terraform comment above the `*_https` group — HCL comments use `#`:

```
# TODO @agent: CH-005 removes this transitional rule duplication.
# Until then every rule change must be applied to both twins.
```

CH-005 enables the redirect in production as a human-gated step and removes the duplication, deciding at that point which side is deleted. Nothing in this seam presumes that decision.
