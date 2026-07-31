---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB redirect decouple: explicit opt-in flag, dual-listener rules"
tier: 2
tier_rationale: "Tier 2 per locked decision 7's carve-out: every changed expression renders identically under the live inputs (certificate_arn unset in both workspaces, new flag defaults false), so the seam verifiably changes no live behavior."
commit_slots: 1
checklist_ids: ["CH-001"]
branch: "rl412/0001-alb-redirect-flag"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from feat/rl412, PR targets feat/rl412; rebase onto origin/main if #455 merges first."
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "Today, attaching a certificate to the ALB module flips port 80 to a 301 redirect and re-parents every listener rule onto the HTTPS listener via locals.listener_arn. Landing any cert (CH-002) would therefore break HTTP routing while Cloudflare still fetches the origin over plain HTTP. This seam removes that coupling first so CH-002 can land inert."
summary: "Gates the ALB port-80 redirect behind a new default-off https_redirect_enabled flag, pins the existing listener rules to port 80, and adds cert-gated mirror rules for the future HTTPS listener — all zero-diff in both live workspaces."
key_points:
  - "Dual-listener rule mechanism is duplicate mirror resources (count-gated on certificate_arn), not for_each re-keying — no state-address changes, no moved blocks."
  - "Root infra/main.tf plumbing is deferred, not re-carved: module default false is sufficient because nothing may flip the flag before CH-005's human gate."
  - "Zero-diff proof is module-scoped terraform validate plus a structural rendering table (precedent: analytics-collector seam 0022); a real workspace plan is impossible from this checkout and stays an operator gate."
depends_on: []
expected_files:
  - infra/modules/alb/main.tf
  - infra/modules/alb/variables.tf
risk_flags: [alb-listener-topology, redirect-loop-hazard-precursor,
  listener-rule-reparenting-recreate, staging-auto-apply-on-merge]
requires_human_approval: false
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-24"
---

# Seam Plan: 0001 - ALB redirect decouple: explicit opt-in flag, dual-listener rules

Front matter above is the skim index. Sections below are the full reviewable body.

## Human Summary

- The load balancer currently turns on its HTTP-to-HTTPS redirect automatically the moment a certificate is attached, and simultaneously moves all routing rules off port 80. This seam makes the redirect an explicit switch that is off by default, and keeps port 80 fully routed even after a certificate exists.
- Why now: it removes the redirect-loop hazard before CH-002 lands any certificate — without this, the first cert would silently break every proxied request, because the CDN still fetches the origin over plain HTTP.
- What changes observably: nothing. The switch is off, no certificate exists in either environment, and the rendered infrastructure is byte-identical to today. Behavior first changes at CH-005, behind a human gate.

## Discovery Summary

- The coupling is threefold, all in `infra/modules/alb/main.tf`: (1) the two `dynamic "default_action"` blocks on `aws_lb_listener.http` key on `var.certificate_arn` (:118-149); (2) `aws_lb_listener.https` is count-gated on the same variable (:152-171); (3) `locals.listener_arn` (:174) re-parents all four `aws_lb_listener_rule` resources to the HTTPS listener when a cert appears. Only (1) and (3) are the hazard; (2) is correct and stays.
- `local.listener_arn` has exactly four consumers — the four listener rules. No file outside `infra/modules/alb/` references any `aws_lb_listener` or `aws_lb_listener_rule` address, and `outputs.tf` exports only `alb_dns_name` and `alb_zone_id`, so the local can be removed without external effect.
- Re-parenting is destructive: `listener_arn` on `aws_lb_listener_rule` is ForceNew, so today's design would destroy and recreate all live rules on cert attach. This confirms the `listener-rule-reparenting-recreate` risk flag and rules out any mechanism that changes rule state addresses.
- Surprise: the comment above `metabase_host` (:313-314) claims the repo pins Terraform ">= 1.5", but `infra/versions.tf:2` pins `>= 1.7.0`. The comment's conclusion still binds — cross-variable `validation` blocks need 1.9 — so guard logic must use `lifecycle.precondition` (1.2+), matching the existing `metabase_host` precedent. Leave the stale comment untouched; correcting it is not CH-001 work.
- Verification constraint: the PATH `terraform` is 1.5.7, below the root `required_version = ">= 1.7.0"`, so root-level `init`/`validate` cannot run from this checkout. The module directory carries no `required_version`, so module-scoped validate can. A real `terraform plan` against either workspace is also impossible here: the checkout lacks the ~30 `-var` values and the Stripe/Temporal/Cloudflare provider credentials that `deploy-web.yml:400-451` supplies.

## Seam Boundary

- **Smallest slice now**: one commit to `infra/modules/alb/main.tf` and `infra/modules/alb/variables.tf` that (a) adds `https_redirect_enabled` (bool, default `false`), (b) re-keys the port-80 default actions on that flag, (c) pins the four existing listener rules to `aws_lb_listener.http.arn` and deletes `locals.listener_arn`, (d) adds four cert-gated mirror rules for the HTTPS listener, and (e) adds a precondition forbidding the flag without a cert.
- **Checklist coverage**: CH-001 in full at module level.
- **Explicit non-scope**: ACM/Cloudflare/DNS resources (CH-002); root `infra/main.tf` / `infra/variables.tf` pass-through and any tfvars edit (deferred — see Design Decision 4); enabling the redirect anywhere (CH-005); removing the rule duplication this seam introduces (CH-005); SG changes (CH-006); docs (CH-007). `outputs.tf` is untouched — no new output is needed.
- **Why this is not smaller**: splitting the flag from the rule mirroring would leave an intermediate state where enabling a cert still re-parents or strands the port-80 rules, which is exactly the hazard CH-001 exists to remove; the five edits above are one coherent conditional restructure of a single listener topology.

## Tier Rationale and Gates

- **Tier evidence**: locked decision 7 defaults RL-412 to Tier 3 but permits Tier 2 for a seam that "verifiably changes no live behavior." The verification is enumerable because `certificate_arn` is `""` in both live tfvars and the new flag defaults `false`: under those inputs every changed expression renders to today's value (table in Test Plan), no resource is added or removed, and no state address changes because the mechanism deliberately avoids `for_each` conversion and re-parenting. This is infra-only, inert-by-construction change — Tier 2's no-live-behavior category.
- **Gate impact**: reviewer approval on this plan and on the report; no human gate. The plan reviewer is expected to critique the Tier 2 call against decision 7 — the rendering table and the state-address-preservation claim are the evidence to attack.
- **Risk alignment**: every High-looking row in the risk matrix is either structurally addressed by the zero-diff construction or explicitly deferred to CH-005's human gate; none requires bundled concerns to be split.

## Design Decisions

### 1. Dual-listener rule mechanism: duplicate mirror resources, not `for_each` re-keying

- **Options considered**: (a) convert the four rules to `for_each` over a listener map (`{http = ..., https = ...}`) with `moved` blocks; (b) keep the existing rules as-is, pinned to the HTTP listener, and add parallel `*_https` mirror resources count-gated on `var.certificate_arn != ""`; (c) keep a single rule set and leave `local.listener_arn` switching.
- **Approach chosen**: (b).
- **Rationale**: (c) is the bug — switching strands port 80 without rules the moment a cert lands, and `listener_arn` being ForceNew makes the switch a destroy/create of live rules. (a) changes every rule's state address (`api_routes` → `api_routes["http"]`), requiring a `moved` block per rule including the count-indexed `analytics_host[0]` / `metabase_host[0]`; a missed or wrong mapping plans a destroy/create of live rules, and even a correct mapping produces a plan with move entries rather than a clean no-change plan, weakening the Tier 2 zero-diff evidence. (b) leaves every live resource address and every live attribute value untouched, and it is the shape the master plan already anticipates: CH-005 is chartered to "remove the transitional rule duplication introduced by CH-001."

### 2. Rule anchoring: pin existing rules to `aws_lb_listener.http.arn`, delete `locals.listener_arn`

- **Options considered**: keep the local and repoint it to `aws_lb_listener.http.arn`; delete it and reference the listener directly.
- **Approach chosen**: delete the local; each of the four existing rules sets `listener_arn = aws_lb_listener.http.arn`.
- **Rationale**: the local's only purpose was the switching behavior being removed; its four rule consumers are its only consumers, so retaining it would preserve a one-line indirection whose historical semantics ("follows the cert") invite the original bug back. Rendered value is unchanged today (`local.listener_arn` already evaluates to `aws_lb_listener.http.arn` when `certificate_arn == ""`), so the pin is attribute-level zero-diff.

### 3. Guard mechanism: `lifecycle.precondition` on `aws_lb_listener.http`, not variable validation

- **Options considered**: cross-variable `validation` block on the new variable; `lifecycle.precondition` on the listener; no guard.
- **Approach chosen**: precondition on `aws_lb_listener.http`: enabling `https_redirect_enabled` while `certificate_arn == ""` fails the plan.
- **Rationale**: no guard allows a 301 to a port nothing listens on — a hard outage worse than the loop. Cross-variable validation requires Terraform 1.9; the repo pins `>= 1.7.0` and CI runs 1.7. Precondition ships in 1.2 and has in-file precedent on `metabase_host`. Direction matters and satisfies locked decision 4: a cert never implies the redirect (flag stays authoritative); the redirect merely requires a cert.

### 4. Root plumbing: defer, do not re-carve

- **Options considered**: wire `https_redirect_enabled` through root `infra/main.tf` / `infra/variables.tf` now (which the scope says forces a re-carve); defer all root wiring.
- **Approach chosen**: defer. The module variable defaults `false` and the root `module "alb"` block passes nothing redirect-related, so the module is complete and inert without root changes.
- **Rationale**: the scope's known-unknown asks whether root wiring "must land here." It must not: no environment may flip the flag before CH-005's human-gated enable, so root pass-through would be dead plumbing whose only effect is widening this seam's diff beyond `infra/modules/alb/` and diluting the zero-diff argument. CH-005 (or a dedicated wiring seam ahead of it) adds the pass-through when a caller actually exists. No re-carve is needed because the boundary is kept, not stretched.

### 5. Zero-diff proof: validate plus structural rendering table; real workspace plan stays an operator gate

- **Options considered**: `terraform plan` against both workspaces with real backends; `terraform validate` plus a structural proof table.
- **Approach chosen**: validate plus the table, per the precedent of analytics-collector seam 0022, which shipped an inert infra-only seam exactly this way.
- **Rationale**: a real plan is not executable from this checkout — provider credentials and ~30 `-var` values exist only as `deploy-web.yml` secrets — and root validate is blocked locally by the 1.5.7/`>= 1.7.0` version mismatch. The executable gates are module-scoped validate locally and the CI infra job (`terraform_version: "1.7"`, `init -backend=false && validate`) at root. A genuine `terraform plan` against staging before the stack merges `feat/rl412` → `main` is pinned as an operator gate in Production Deploy Safety.

### 6. Flag name: `https_redirect_enabled`

Only reasonable naming: the module's existing boolean toggles are `analytics_enabled` and `metabase_enabled`, so the `*_enabled` suffix is the established convention; `enable_https_redirect` would break it for no gain.

## Proposed Code Changes

All changes advance CH-001.

### `infra/modules/alb/variables.tf`

- Add `variable "https_redirect_enabled"`: type `bool`, default `false`, description stating it controls the port-80 301 redirect independently of `certificate_arn` and that enabling it requires a certificate. No `validation` block (Design Decision 3).

### `infra/modules/alb/main.tf`

- `aws_lb_listener.http` (:118-149): re-key the two `dynamic "default_action"` blocks — redirect block `for_each = var.https_redirect_enabled ? [1] : []`, forward block `for_each = var.https_redirect_enabled ? [] : [1]`. `certificate_arn` no longer appears in either key. Add `lifecycle { precondition { ... } }` with condition `!var.https_redirect_enabled || var.certificate_arn != ""` and an error message naming both variables.
- `locals.listener_arn` (:174): delete.
- `aws_lb_listener_rule.auth_complete_to_web`, `.api_routes`, `.analytics_host`, `.metabase_host` (:178-266): change only `listener_arn` to `aws_lb_listener.http.arn`. Counts, priorities, conditions, actions, and the `metabase_host` precondition are untouched.
- Add four mirror rules, each `listener_arn = aws_lb_listener.https[0].arn`, identical priority/conditions/actions to its original (priorities are namespaced per listener, so reuse is safe):
  - `aws_lb_listener_rule.auth_complete_to_web_https` — `count = var.certificate_arn != "" ? 1 : 0`.
  - `aws_lb_listener_rule.api_routes_https` — `count = var.certificate_arn != "" ? 1 : 0`.
  - `aws_lb_listener_rule.analytics_host_https` — `count = var.analytics_enabled && var.certificate_arn != "" ? 1 : 0`.
  - `aws_lb_listener_rule.metabase_host_https` — `count = var.metabase_enabled && var.certificate_arn != "" ? 1 : 0`. No duplicated precondition: the mirror can only exist when the original does, and the original's precondition already fails the plan for the invalid `metabase_host` combination.
- Mirrors gate on `certificate_arn`, not on the redirect flag: CH-001's acceptance requires the HTTPS listener to carry the full rule set whenever it exists, including the CH-002→CH-004 window where a cert is live but the redirect is still off and Cloudflare still fetches over HTTP.
- `aws_lb_listener.https`, `aws_lb.main`, all target groups: untouched.

Invariants the implementer must preserve:

1. No existing resource changes its state address; no `moved` blocks appear in the diff.
2. Under `certificate_arn = ""` and defaults, the rendered configuration of every pre-existing resource is attribute-identical to today.
3. `var.certificate_arn` appears in `aws_lb_listener.http` only inside the precondition.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Add https_redirect_enabled flag, pin port-80 rules, add cert-gated HTTPS mirror rules | infra/modules/alb/main.tf, infra/modules/alb/variables.tf | terraform -chdir=infra/modules/alb init -backend=false && terraform -chdir=infra/modules/alb validate |

## Production Deploy Safety

- PR targets `feat/rl412`, not `main`; merging it triggers no deploy — `deploy-web.yml` runs only on merge to `main` (staging, automatic) or manual dispatch (prod).
- When the stack eventually merges to `main`, staging auto-applies with no approval gap between `terraform plan` and `terraform apply`. This seam's safety there is the zero-diff construction: the apply must be a no-op.
- Operator gate, pinned now for the stack: before `feat/rl412` merges to `main`, an operator with deploy credentials runs `terraform plan` against the staging workspace and confirms "no changes" for all `module.alb` addresses. This closes the gap the local credential-less checkout cannot.

## Test Plan

No automated infra tests exist to update; verification is validate plus the structural proof.

Commands:

1. `terraform -chdir=infra/modules/alb init -backend=false && terraform -chdir=infra/modules/alb validate` — runs on the local 1.5.7 binary because the module carries no `required_version`; preconditions and dynamic blocks are supported well below 1.5.
2. `terraform fmt -check infra/modules/alb` — hygiene.
3. CI infra job (`ci.yml:380-387`) — authoritative root-graph validate at Terraform 1.7, exercised by the PR.

Structural zero-diff proof — the report must reproduce this table against the actual diff, evaluating every changed expression under the live inputs (`certificate_arn = ""`, `https_redirect_enabled` defaulted `false`):

| Config point | Rendered today | Rendered after this seam |
| --- | --- | --- |
| `aws_lb_listener.http` default action | forward to `web` (redirect branch empty: cert `== ""`) | forward to `web` (redirect branch empty: flag `false`) |
| `aws_lb_listener.http` precondition | n/a | evaluates `true` (flag `false`) |
| 4 existing rules, `listener_arn` | `local.listener_arn` → `aws_lb_listener.http.arn` | `aws_lb_listener.http.arn` literal — same ARN, same address |
| `aws_lb_listener.https` | `count = 0` | `count = 0`, untouched |
| 4 `*_https` mirror rules | absent | `count = 0` |

Slow-path (real staging plan): recommended but not runnable from this checkout; carried as the operator gate in Production Deploy Safety.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Re-keyed default_action blocks change the rendered port-80 action | Staging serves 301s or drops traffic on next `main` merge auto-apply | Agent may decide | Addressed — both branches keyed on the single flag; proof table row 1; report reviewer re-checks |
| A hidden consumer of `locals.listener_arn` breaks on deletion | `terraform validate` failure or unplanned diff | Agent may decide | Addressed — pack confirms the four rules are its only consumers and nothing outside the module references listener addresses |
| Mirror-rule mechanism accidentally re-keys existing rules (`for_each` creep) | Destroy/create of live listener rules on apply | Agent may decide | Addressed — invariant 1 forbids address changes; mirrors are new `count`-gated resources only |
| Flag enabled with no certificate | 301 to a closed port 443; total origin outage | Agent may decide | Addressed — precondition fails the plan (Design Decision 3) |
| Flag enabled while Cloudflare still fetches origin over HTTP | Infinite redirect loop for every proxied request | Agent must confirm with user | Deferred to CH-005 — the module has no Cloudflare zone input, so this is unenforceable in code; CH-005 is the human-gated enable |
| Zero-diff argument wrong against real state despite structural proof | Unexpected staging apply on `main` merge (no plan/apply gap) | Agent must check instructions | Addressed — operator-gate staging `terraform plan` before the stack merges to `main` (Production Deploy Safety), per seam 0022 precedent |
| Mirror rules collide with originals when a cert lands (CH-002) | Duplicate-priority apply error on the HTTPS listener | Agent may decide | Addressed — priorities are namespaced per listener; originals and mirrors live on different listeners |

## Deferred Cleanup

- Dual rule sets (four originals on port 80 + four `*_https` mirrors) in `infra/modules/alb/main.tf` are the transitional duplication the master plan assigns to CH-005 for removal once the redirect is enabled. The implementer adds `# TODO @agent: CH-005 will remove this (port-80 duplicate rule set retired when the redirect is enabled)` above the mirror-rule block.
- Root pass-through for `https_redirect_enabled` is intentionally absent (Design Decision 4); CH-005 or its wiring seam adds it. No in-code TODO — there is no transitional code to mark, only an absence.

## Dependencies

- PR #455 (`feat/rl412`) must exist as the stack base; branch from it, rebase onto `origin/main` if it merges first. No prior seam and no external state is required.
