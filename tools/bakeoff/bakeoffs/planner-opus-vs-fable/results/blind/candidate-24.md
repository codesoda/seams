---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB port-80 redirect and rule placement behind an explicit opt-in flag"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** behavior-change category: the seam rewrites the `listener_arn` expression on four live `aws_lb_listener_rule` resources, a ForceNew attribute, and no agent-runnable command in this checkout can prove the rendered plan is empty."
checklist_ids: ["CH-001"]
branch: "feat/rl412-ch001-alb-redirect-flag"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from `feat/rl412`, PR targets `feat/rl412`; rebase onto `origin/main` if #455 merges first"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "CH-001 must sever two couplings that today both hang off `var.certificate_arn`: the port-80 default action and the listener that all four ALB listener rules attach to. Leaving them coupled means the CH-002 certificate would silently flip port 80 to a 301 redirect — an infinite loop while Cloudflare fetches the origin over HTTP — and simultaneously re-parent four live routing rules across a ForceNew attribute. This seam decouples both while keeping the rendered plan empty in staging and prod."
summary: "Adds an opt-in `http_redirect_enabled` flag controlling the port-80 default action, pins the existing four listener rules to the HTTP listener, and adds count-gated HTTPS twins for the future 443 listener."
key_points:
  - "Redirect keys on the new bool flag only; `certificate_arn` no longer influences port-80 behavior."
  - "Rule duplication is additive — no existing resource changes state address, so no `moved` blocks are needed."
  - "Zero-diff cannot be proven in this checkout; the Tier 3 human gate carries operator `terraform plan` output for both workspaces."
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

# Seam Plan: 0001 - ALB port-80 redirect and rule placement behind an explicit opt-in flag

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Makes the load balancer's "send HTTP visitors to HTTPS" behavior a switch someone
has to deliberately turn on, instead of something that happens by itself the moment
a TLS certificate is attached. It also makes the routing rules stay where they are
when that certificate arrives, by giving the future HTTPS listener its own copy of
the same rules.

This unblocks CH-002 (certificate issuance): with this seam in place, landing a
certificate can no longer flip port 80 into a redirect loop against the Cloudflare
zone that fetches this origin over plain HTTP.

Nothing changes observably. The new flag defaults to off, `certificate_arn` is unset
in both live workspaces, and the duplicated rules are count-gated to zero until a
certificate exists.

**Tier 3 detail.** The risky change is the `listener_arn` argument on the four
existing `aws_lb_listener_rule` resources in `infra/modules/alb/main.tf`, which moves
from `local.listener_arn` to `aws_lb_listener.http.arn`. `listener_arn` is ForceNew:
if that expression does not evaluate to the identical ARN it does today, Terraform
destroys and recreates every routing rule on the ALB. Blast radius is all ALB request
routing in the staging and prod workspaces, reached without an approval step because
merging to `main` runs `terraform plan` and `terraform apply` back to back against
staging. Out of scope: certificates, Cloudflare, DNS, security groups, root-module
plumbing, and turning the redirect on anywhere.

## Discovery Summary

`var.certificate_arn` is load-bearing in three independent places in
`infra/modules/alb/main.tf`, and CH-001 must untangle two of them. It keys both
`dynamic "default_action"` blocks on `aws_lb_listener.http` (:118-149), it keys
`count` on `aws_lb_listener.https` (:152-171), and it selects
`local.listener_arn` (:174), which every one of the four `aws_lb_listener_rule`
resources consumes. Only the first and third are in scope; gating the HTTPS listener
on certificate presence is correct and stays.

Three facts shape the design and are not guessable:

- No file outside `infra/modules/alb/` references any `aws_lb_listener` or
  `aws_lb_listener_rule` address, and `infra/modules/alb/outputs.tf` exports only
  `alb_dns_name` and `alb_zone_id`. `local.listener_arn` therefore has exactly four
  consumers, all inside the module.
- The in-file comment above `metabase_host` (:239-266) claims "this repo pins >= 1.5",
  but `infra/versions.tf:2` reads `required_version = ">= 1.7.0"`. The comment's
  conclusion still holds for a different reason: CI pins `terraform_version: "1.7"`
  (`ci.yml:380-387`, `deploy-web.yml:303-310`), so the cross-variable `validation`
  feature that shipped in Terraform 1.9 is unusable regardless of the stale number.
  The comment is not corrected here — a comment edit adds diff to a seam whose whole
  claim is inertness, and doc accuracy is CH-007's item.
- `aws_lb_listener_rule.metabase_host` already carries a `lifecycle.precondition`,
  so the guard mechanism this seam needs has a working precedent in the same file.

Surprise worth flagging to the reviewer: the bare `terraform` on this checkout's PATH
is 1.5.7, below `versions.tf`'s `>= 1.7.0` floor, so `terraform validate` cannot run
locally. The checkout *can* reach the S3 state backend and the DynamoDB lock table,
which makes an accidental `terraform plan` actively dangerous rather than merely
useless — it would take a lock against a live workspace while missing the ~30 `-var`
values `deploy-web.yml:400-451` supplies.

## Seam Boundary

- **Smallest slice now**: one commit touching `infra/modules/alb/variables.tf` (add
  `http_redirect_enabled`) and `infra/modules/alb/main.tf` (re-key the two port-80
  `dynamic "default_action"` blocks onto the flag, add a `lifecycle.precondition`
  guard to `aws_lb_listener.http`, delete `local.listener_arn`, pin the four existing
  rules to `aws_lb_listener.http.arn`, add four count-gated `*_https` twin rules).
  No `commit_slots` is declared; the change is not separable into a compiling,
  zero-diff intermediate.
- **Checklist coverage**: CH-001.
- **Explicit non-scope**: ACM certificates and Cloudflare validation records
  (CH-002); root `infra/main.tf` and `infra/variables.tf` pass-through plus tfvars
  flips (see Design Decision 5); enabling the redirect anywhere and removing the
  transitional duplication (CH-005); security-group changes (CH-006); documentation,
  including the stale `>= 1.5` comment (CH-007). No `infra/modules/alb/outputs.tf`
  change — nothing new is consumed outside the module.
- **Why this is not smaller**: splitting the flag from the rule duplication leaves an
  intermediate commit in which `local.listener_arn` still re-parents all four rules
  the instant a certificate lands, which is precisely the hazard CH-001 exists to
  remove. Splitting the four twin rules across commits leaves the HTTPS listener with
  a partial rule set, which fails the CH-001 acceptance criterion that the future
  HTTPS listener carry the same rules.

## Tier Rationale and Gates

- **Tier evidence**: Tier 3, "Behavior / Schema Change" per **Approval Tiers**. The
  seam rewrites a ForceNew attribute expression on four live resources. Locked
  decision 7 permits Tier 2 only when a seam "verifiably changes no live behavior";
  the operative word is *verifiably*. This checkout cannot produce the artifact that
  would verify it: `terraform validate` needs 1.7.0 and PATH has 1.5.7, and
  `terraform plan` needs the ~30 `-var` values and the Stripe, Temporal, and
  Cloudflare provider credentials that `deploy-web.yml:400-451` injects from
  environment secrets. What remains is a structural argument, which is evidence for
  a reviewer, not proof against state. Tier 2 is therefore declined even though the
  seam is designed to be inert.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before
  implementation; report-reviewer approval plus a `/discuss` human approval before
  the final commit and any push or PR. The plan gate is the intended home for the
  missing proof: approval should be conditioned on an operator running
  `terraform plan` against the staging and prod workspaces on this branch and
  confirming `No changes.` for both. That is the pinned answer to the scope's third
  known unknown — structural argument plus `terraform validate` is what the *agents*
  can produce, and it is not sufficient on its own for a live listener topology.
- **Risk alignment**: the matrix below is dominated by one scenario — a plan that is
  not actually empty — reached via `staging-auto-apply-on-merge`. That is a single
  concern, not bundled ones, so the tier reflects real risk rather than a seam that
  should be split. The precedent of seam 0022 in
  `docs/plans/2026-07-06-analytics-collector.md` (validate plus a structural proof
  table, remote-state plan checks left as operator gates) is followed for the
  *evidence shape*; the tier here is higher than an inert-infra seam would normally
  warrant because that seam's diff did not touch a ForceNew attribute on live rules.

## Design Decisions

### 1. Flag name, type, default, and semantics

- **Options considered**: (a) a bool `http_redirect_enabled` defaulting to `false`;
  (b) a string enum `http_default_action` with values `forward` and `redirect`;
  (c) reusing the existing `certificate_arn` plus a `redirect_override` escape hatch.
- **Approach chosen**: (a). `variable "http_redirect_enabled"` in
  `infra/modules/alb/variables.tf`, `type = bool`, `default = false`, description
  naming the redirect-loop hazard and pointing at CH-005 as the item that flips it.
- **Rationale**: (b) is more extensible but buys nothing — the ALB port-80 default
  action has exactly two states in this plan's whole arc, and a string variable needs
  its own validation block to reject typos, which a bool gets from the type system.
  (c) is the option locked decision 4 forbids by name: "Enabling a certificate must
  never implicitly change port-80 behavior." The `false` default is what keeps root
  plumbing out of this seam (Decision 5) and what makes the rendered plan empty.

### 2. Guarding redirect-without-certificate

- **Options considered**: (a) `lifecycle.precondition` on `aws_lb_listener.http`
  asserting `!var.http_redirect_enabled || var.certificate_arn != ""`; (b) a
  cross-variable `validation` block on `http_redirect_enabled`; (c) no guard, with
  the effective condition written as `var.http_redirect_enabled && var.certificate_arn != ""`
  so the redirect silently degrades to a forward when no certificate exists.
- **Approach chosen**: (a), with the error message stating that enabling the redirect
  without a certificate points port 80 at a listener that does not exist.
- **Rationale**: (b) is a Terraform 1.9 feature; CI runs 1.7 at `ci.yml:380-387` and
  `deploy-web.yml:303-310`, so a 1.9-only construct fails the infra job outright.
  `lifecycle.precondition` shipped in 1.2 and is already used on
  `aws_lb_listener_rule.metabase_host` in this same file, so it is both available and
  precedented. (c) loses on locked decision 4: re-introducing `certificate_arn` into
  the port-80 condition makes the flag's effect depend on certificate presence again,
  and a silent degrade hides the misconfiguration from the operator who set the flag.
  A hard plan-time error is the correct failure mode when the alternative is a
  redirect to nowhere.
- **Explicit limit**: the precondition cannot cover the actual production hazard.
  The redirect loop requires knowing how Cloudflare fetches the origin, and the ALB
  module has no Cloudflare provider and receives no input describing zone state.
  That check is a human gate at CH-005, not a Terraform expression, and the variable
  description says so.

### 3. Giving the future HTTPS listener the same rule set

- **Options considered**: (a) convert each of the four `aws_lb_listener_rule`
  resources to `for_each` over a listener map (`{http = …}`, plus `https` when a
  certificate exists) with `moved` blocks mapping every old address; (b) leave the
  four existing rules attached to the HTTP listener and add four new
  `*_https` resources, each `count`-gated on certificate presence; (c) refactor all
  four rules into a data-driven `locals` map of rule specifications iterated per
  listener.
- **Approach chosen**: (b). The existing blocks keep their names, bodies, priorities,
  and conditions; `listener_arn` becomes `aws_lb_listener.http.arn`. Four new
  resources — `auth_complete_to_web_https`, `api_routes_https`, `analytics_host_https`,
  `metabase_host_https` — carry `listener_arn = aws_lb_listener.https[0].arn` and
  duplicate their twin's priority, action, and conditions exactly.
- **Rationale**: (a) is the idiomatic Terraform answer and is rejected on the risk
  the pack states directly — converting a single-instance resource to `for_each`
  changes its state address, and Terraform plans destroy/create for the old address
  unless `moved` blocks map *every* address. Two of the four rules are `count`-based
  (`analytics_host`, `metabase_host`), so correctness would depend on index-to-key
  `moved` mappings that only bind when the corresponding `*_enabled` flag is true in
  that workspace. One missed or mis-keyed address destroys a live routing rule on the
  staging workspace, which auto-applies on merge with no gap between plan and apply.
  Option (b) changes zero state addresses and needs zero `moved` blocks, so the
  entire class of re-addressing failure is designed out rather than mitigated.
  (c) rewrites all four rule bodies, dissolves the `lifecycle.precondition` on
  `metabase_host` into a generic loop, and produces the largest diff of the three —
  unacceptable in a seam whose thesis is that nothing changed. The master plan's
  CH-005 text already anticipates (b): it removes "the transitional rule duplication
  introduced by CH-001."
- **Priority collision is not a defect**: the twins reuse priorities 90, 100, 50, and
  60. ALB listener-rule priorities are namespaced per listener, so the same number may
  exist on two listeners.
- **Twin fidelity is pinned, not derived**: `metabase_host_https` carries the same
  `lifecycle { precondition { condition = var.metabase_host != "" … } }` as its twin;
  `analytics_host_https` forwards to `aws_lb_target_group.analytics[0]` and
  `metabase_host_https` to `aws_lb_target_group.metabase[0]`. A twin that drops the
  precondition would let an empty host header reach the HTTPS listener at CH-002.

### 4. Count expressions on the twin rules

- **Options considered**: (a) gate each twin on certificate presence only; (b) gate
  each twin on certificate presence AND its own feature flag where one exists.
- **Approach chosen**: (b). `auth_complete_to_web_https` and `api_routes_https` use
  `count = var.certificate_arn != "" ? 1 : 0`. `analytics_host_https` uses
  `count = var.certificate_arn != "" && var.analytics_enabled ? 1 : 0`, and
  `metabase_host_https` the same with `var.metabase_enabled`.
- **Rationale**: (a) would create an analytics rule forwarding to
  `aws_lb_target_group.analytics[0]` in a workspace where `analytics_enabled` is
  false and that target group therefore has no instance — an unresolvable reference
  at plan time. The twin's count must be the conjunction of the listener's existence
  and its twin's own existence condition.

### 5. `local.listener_arn` and root-module plumbing

- **Options considered**: (a) delete `local.listener_arn` and reference
  `aws_lb_listener.http.arn` directly from the four HTTP-side rules; (b) redefine
  `local.listener_arn = aws_lb_listener.http.arn` and leave the references alone;
  (c) keep the local and add a second `local.https_listener_arn`.
- **Approach chosen**: (a). The local is removed.
- **Rationale**: after this seam the name is a lie — it implies a single listener
  choice in a module that now deliberately populates two. (b) preserves a misleading
  indirection whose only value is a smaller diff, and the diff difference is four
  lines. (c) adds an alias for `aws_lb_listener.https[0].arn` that reads no better
  than the expression it wraps. The deletion is safe: locals hold no state, and the
  local has exactly four consumers, all inside this module.
- **Root plumbing is deferred, and the boundary holds.** This resolves the scope's
  first known unknown. `http_redirect_enabled` defaults to `false`, and root
  `infra/main.tf`'s `module "alb"` block passes nothing listener- or redirect-related
  today, so the module is complete and inert without a root variable. Adding the root
  variable and the tfvars flip now would put a switch in the operator-facing surface
  that no seam is allowed to turn on until CH-005, and would drag `infra/variables.tf`
  and both workspace tfvars files into a boundary that says "no root `infra/*.tf` or
  tfvars edits". The plumbing belongs to CH-005, the seam that has a reason to set the
  value. No re-carve is required.

## Proposed Code Changes

### `infra/modules/alb/variables.tf` — CH-001

Add one variable. Contract:

```hcl
variable "http_redirect_enabled" {
  type    = bool
  default = false
  # description: names the CDN-origin redirect-loop hazard and CH-005 as the
  # item that flips this; states that Terraform cannot verify Cloudflare's
  # origin scheme.
}
```

No other variable changes. `certificate_arn` keeps its type, default, and every
other use.

### `infra/modules/alb/main.tf` — CH-001

Five edits, in file order:

1. **`aws_lb_listener.http` (:118-149)** — re-key both `dynamic "default_action"`
   blocks. The redirect block becomes
   `for_each = var.http_redirect_enabled ? [1] : []`; the forward block becomes
   `for_each = var.http_redirect_enabled ? [] : [1]`. Block bodies are unchanged: the
   301 to port 443 and the forward to `aws_lb_target_group.web` stay exactly as they
   are. `var.certificate_arn` no longer appears anywhere in this resource.
2. **`aws_lb_listener.http` — add `lifecycle { precondition { … } }`** with condition
   `!var.http_redirect_enabled || var.certificate_arn != ""` per Decision 2.
3. **`aws_lb_listener.https` (:152-171)** — unchanged. Its `count`, `certificate_arn`,
   port, and default forward all stay. Certificate presence still governs whether a
   443 listener exists; only port-80 *behavior* is decoupled.
4. **`locals` (:174)** — delete `listener_arn`. Set `listener_arn = aws_lb_listener.http.arn`
   on all four existing rules: `auth_complete_to_web` (:178-195), `api_routes`
   (:198-214), `analytics_host` (:217-236), `metabase_host` (:239-266). Nothing else
   in those four blocks changes — priorities 90, 100, 50, 60, their actions, their
   conditions, their `count` expressions, and the `metabase_host` precondition are all
   untouched.
5. **Add four twin rules** — `auth_complete_to_web_https`, `api_routes_https`,
   `analytics_host_https`, `metabase_host_https`. Each is a field-for-field copy of
   its twin with two differences: `listener_arn = aws_lb_listener.https[0].arn`, and
   the `count` expression from Decision 4. Each carries a
   `// TODO @agent: CH-005 will remove this` comment.

Invariant the implementer must hold across all five edits: with
`var.certificate_arn == ""` and `var.http_redirect_enabled == false`, every resource
address that exists today must still exist, at the same address, with the same
attribute values, and no new address may have an instance.

## Production Deploy Safety

Per **Branching Strategy**, this seam stacks on base PR #455: branch
`feat/rl412-ch001-alb-redirect-flag` cut from `feat/rl412`, PR targets `feat/rl412`,
rebased onto `origin/main` if #455 merges first. Merging this PR therefore does not
reach `main` and does not trigger `deploy-web.yml`.

The deploy hazard is inherited, not created: when the stack eventually merges to
`main`, `deploy-web.yml` runs `terraform plan` and `terraform apply` consecutively
against the staging workspace with no approval step between them. The seam's defense
is that the plan is empty — `certificate_arn` is unset in both
`infra/environments/staging/terraform.tfvars` and
`infra/environments/prod/terraform.tfvars`, its only other occurrence being a
commented sample in `infra/terraform.tfvars.example`, and `http_redirect_enabled`
defaults to `false` with no root plumbing to override it. The Tier 3 human gate is
where that claim is checked against real state rather than asserted.

No `terraform plan` or `terraform apply` is run from this checkout at any point. The
checkout has an AWS identity that reaches the S3 backend and the DynamoDB lock table
but lacks the `-var` values and provider credentials from `deploy-web.yml:400-451`,
so an attempt would take a lock against a live workspace and then fail.

## Test Plan

The Context Pack describes no Terraform test harness for this repository, so no
automated test is added; verification is static plus a structural proof, per
**Verification Policy**'s smallest-meaningful-loop default.

Commands, in order:

1. `terraform fmt -check -recursive infra/modules/alb` — formatting only. If the
   1.5.7 binary refuses this for any reason, record the exact output and continue; do
   not install or switch toolchains inside this seam.
2. `terraform -chdir=infra init -backend=false && terraform -chdir=infra validate` —
   **conditional**. Run this if and only if `terraform version` reports `>= 1.7.0`,
   satisfying `infra/versions.tf:2`. Otherwise record the version observed and skip;
   the authoritative validate is the CI infra job at `.github/workflows/ci.yml:380-387`,
   which pins `terraform_version: "1.7"` and runs exactly this command pair.
3. **Structural zero-diff proof table** in the seam report, one row per address,
   evaluated at `certificate_arn = ""` and `http_redirect_enabled = false`:

   | Address | Today | After | Plan entry |
   |---|---|---|---|
   | `aws_lb_listener.http` default action | forward to `web` (`certificate_arn == ""` branch) | forward to `web` (`!http_redirect_enabled` branch) | none |
   | `aws_lb_listener.https` | `count = 0` | `count = 0` | none |
   | `aws_lb_listener_rule.auth_complete_to_web` | `listener_arn = local.listener_arn` → `aws_lb_listener.http.arn` | `aws_lb_listener.http.arn` | none |
   | `aws_lb_listener_rule.api_routes` | same | same | none |
   | `aws_lb_listener_rule.analytics_host` | same | same | none |
   | `aws_lb_listener_rule.metabase_host` | same | same | none |
   | `aws_lb_listener_rule.*_https` (4) | absent | `count = 0` | none |

4. **Operator gate, at the Tier 3 human approval**: `terraform plan` against the
   staging workspace and against the prod workspace on this branch, each expected to
   report `No changes.` Not agent-runnable — see Production Deploy Safety.

Slow-path verification is not recommended: there is no e2e surface to exercise while
every changed resource plans to nothing.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|----------------|--------|
| The rewritten `listener_arn` expression does not evaluate to today's ARN | Terraform destroys and recreates all four ALB routing rules; staging applies it automatically on merge to `main` | Agent must confirm with user | Addressed — Decision 3 keeps every state address, plus the Tier 3 operator plan gate |
| A twin rule's `count` omits its feature flag | `analytics_host_https` or `metabase_host_https` references a target group with no instance; plan fails at CH-002 | Agent may decide | Addressed — Decision 4 pins both conjunctions |
| A twin rule drops `metabase_host`'s precondition | An empty `metabase_host` produces a host-header rule matching nothing once the 443 listener exists | Agent may decide | Addressed — twin fidelity pinned in Proposed Code Changes step 5 |
| Duplicate priorities across the two listeners are rejected | The 443 listener cannot be created at CH-002 | Agent may decide | Addressed — ALB priorities are namespaced per listener |
| Someone sets `http_redirect_enabled = true` while Cloudflare still fetches the origin over HTTP | Infinite redirect loop on every proxied request | Agent must confirm with user | Deferred to CH-005 — the module has no Cloudflare input and cannot detect this; the precondition covers only the missing-listener case |
| The guard is written as a cross-variable `validation` block | CI's Terraform 1.7 infra job fails; the feature needs 1.9 | Agent must check instructions | Addressed — Decision 2 pins `lifecycle.precondition` |
| `local.listener_arn` has a consumer outside the module | Deleting it breaks an unseen reference | Agent may decide | Addressed — no file outside `infra/modules/alb/` references `aws_lb_listener` or `aws_lb_listener_rule` addresses, and `outputs.tf` exports only `alb_dns_name` and `alb_zone_id` |
| Root plumbing is judged necessary during implementation | Boundary stretches into `infra/main.tf`, `infra/variables.tf`, and tfvars | Agent must ask user what to do | Addressed by Decision 5 — if the implementer nonetheless concludes root wiring is required, stop and re-carve rather than widen |

## Deferred Cleanup

The four `*_https` twin rules in `infra/modules/alb/main.tf` are transitional
duplication. They exist because CH-001 must satisfy "port 80 keeps its full rule set
while a future HTTPS listener carries the same rules" without re-parenting live rules
across a ForceNew attribute.

CH-005 removes the duplication. Once the redirect is enabled, port 80 serves only a
301 and its four rules are dead, so CH-005 deletes the HTTP-side originals; whether it
also renames the surviving `*_https` resources back to their base names via `moved`
blocks is CH-005's call, not this seam's.

Each of the four new blocks carries `// TODO @agent: CH-005 will remove this`.

## Dependencies

Base PR #455 (`feat/rl412`) must exist with its handoff recorded before this seam's
branch is cut, per **Branching Strategy**'s stacking sequence. No prior seam is
required.
