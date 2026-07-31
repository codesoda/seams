---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB redirect decoupled behind explicit opt-in flag"
tier: 2
tier_rationale: "Tier 2 per locked decision 7's carve-out: every changed expression renders identically with certificate_arn unset in both live workspaces and the new flag defaulting false, so the seam verifiably changes no live behavior."
checklist_ids: ["CH-001"]
branch: "feat/rl412-0001-alb-redirect-flag"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from feat/rl412, PR targets feat/rl412; rebase onto origin/main and retarget main if #455 merges first."
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "Plans the module-internal restructure that removes the certificate_arn-keyed coupling in infra/modules/alb before CH-002 can issue a certificate; without it, the first cert silently flips port-80 to a 301 and re-parents every listener rule onto port 443."
summary: "Adds enable_http_redirect to the ALB module, keys the port-80 redirect on it instead of certificate_arn, pins the four listener rules to the HTTP listener, and adds inert HTTPS twin rules."
key_points:
  - "Existing rules stay at their current state addresses pinned to aws_lb_listener.http; duplicated _https twins (count 0 today) carry the future 443 rule set — no for_each conversion, no moved blocks."
  - "A lifecycle precondition on the HTTP listener blocks enable_http_redirect=true while certificate_arn is empty; root wiring for the flag is deliberately deferred."
  - "Zero-diff is proven by terraform validate (Terraform 1.7, matching CI) plus a rendered-value proof table; a real remote-state plan is impossible from this checkout and stays an operator gate, per the analytics-collector seam 0022 precedent."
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

# Seam Plan: 0001 - ALB redirect decoupled behind explicit opt-in flag

Front matter above is the skim index. Sections below are the full reviewable body.

## Human Summary

This seam makes the load balancer's HTTP-to-HTTPS redirect an explicit switch instead of an automatic side effect of installing a certificate. Today, the first certificate anyone configures would silently start redirecting all plain-HTTP traffic — and because our CDN fetches the origin over plain HTTP, that would put every proxied request into an infinite redirect loop. It also arranges routing rules so that when a certificate does arrive later, port 80 keeps its full rule set while the new HTTPS listener gets an identical copy. This unblocks the certificate work (CH-002) without the loop hazard; actually turning the redirect on stays a separate human-gated step (CH-005). Nothing changes observably: staging and production render byte-identical infrastructure after this seam.

## Discovery Summary

- The hazard is fully concentrated in three constructs of `infra/modules/alb/main.tf`: the two `certificate_arn`-keyed `dynamic "default_action"` blocks in `aws_lb_listener.http` (:118-149), the `count` on `aws_lb_listener.https` (:152-171), and `locals.listener_arn` (:174), which re-parents all four `aws_lb_listener_rule` resources onto the HTTPS listener the moment a cert lands. `listener_arn` is ForceNew, so that re-parent is a destroy/create of every live rule and empties port 80's rule set — two live-behavior changes hiding behind one variable.
- Surprise: cross-variable `validation` blocks are unavailable — they need Terraform ≥ 1.9 and `infra/versions.tf:2` pins `>= 1.7.0`. The `metabase_host` rule (:239-266) already establishes the workaround pattern: `lifecycle { precondition }` (Terraform ≥ 1.2).
- Surprise: the bare `terraform` on this checkout's PATH is 1.5.7, which fails `required_version = ">= 1.7.0"` at init. Local verification requires a 1.7.x binary matching CI (`ci.yml:380-387`).
- No file outside `infra/modules/alb/` references any `aws_lb_listener` or `aws_lb_listener_rule` address, and `outputs.tf` exposes only `alb_dns_name`/`alb_zone_id` — the restructure has no external consumers to break and `outputs.tf` needs no changes.

## Seam Boundary

- **Smallest slice now**: one commit touching `infra/modules/alb/main.tf` and `infra/modules/alb/variables.tf` only — add `enable_http_redirect`, re-key the port-80 default actions on it, guard the invalid combination, pin the four existing rules to the HTTP listener, delete `locals.listener_arn`, and add four inert `_https` twin rules.
- **Checklist coverage**: CH-001. Tagging is traceability, not full-item completion: the master plan lists root `infra/main.tf`/`infra/variables.tf` plumbing as a likely-touch for CH-001, and this seam deliberately excludes it (see Design Decision 3).
- **Explicit non-scope**: ACM/Cloudflare/DNS resources (CH-002); root pass-through wiring and any tfvars edits (deferred — the flag is unreachable from workspace tfvars until then, which is intended); enabling the redirect anywhere (CH-005); removing the rule duplication this seam introduces (CH-005); SG changes (CH-006); docs (CH-007).
- **Why this is not smaller**: the flag without the re-keyed listener changes nothing; the re-key without the precondition ships an outage foot-gun; the rule re-pin without the `_https` twins fails CH-001's acceptance that "a future HTTPS listener carries the same rules". Splitting the twins into a second seam would double review overhead on two halves that are each inert (count 0 / flag false) with no risk reduction.

## Tier Rationale and Gates

- **Tier evidence**: locked decision 7 defaults RL-412 to Tier 3 but allows Tier 2 when the seam "verifiably changes no live behavior". Every leg of that claim is enumerable: `certificate_arn` is unset in both live workspace tfvars, so the port-80 default action renders `forward` before and after the re-key; `local.listener_arn` already resolves to `aws_lb_listener.http.arn` today, so replacing it with the literal reference changes no rendered attribute and no state address; `enable_http_redirect` defaults `false` and is not passed by root `infra/main.tf`; every new `_https` rule has `count = 0` under live inputs; `aws_lb_listener.https` is untouched; deleting an unused local touches no state.
- **The verifiability leg, stated honestly**: proof is `terraform validate` plus the rendered-value table in the Test Plan, not a remote-state `terraform plan` — this checkout lacks the ~30 `-var` values and the Stripe/Temporal/Cloudflare provider credentials that `deploy-web.yml:400-451` supplies, so a real root plan cannot execute here. Precedent: `docs/plans/2026-07-06-analytics-collector.md` seam 0022 shipped an inert infra-only seam on exactly this basis, with remote-state plan checks left as operator gates. If the reviewer rejects structural proof as insufficient under locked decision 7, the correct move is raising to Tier 3, not shrinking the seam.
- **Gate impact**: Tier 2 — plan-reviewer approval before implementation, report-reviewer approval before commit; no human `/discuss` gate.
- **Risk alignment**: all four scope risk flags are precursor or process risks, addressed in the matrix below; none requires a live-behavior change in this seam, which is what keeps a single seam at Tier 2 rather than signaling a bundle to split.

## Design Decisions

### 1. Dual-listener rule mechanism: duplicated `_https` twins, not `for_each` conversion

- **Options considered**: (a) convert each `aws_lb_listener_rule` to `for_each` over the applicable listeners with `moved` blocks mapping every old address; (b) pin the four existing rules to `aws_lb_listener.http.arn` and add four parallel `_https` resources gated on `certificate_arn`.
- **Approach chosen**: (b).
- **Rationale**: converting to `for_each` changes every state address (`aws_lb_listener_rule.api_routes` → `...api_routes["http"]`) and plans a destroy/create for each unless every `moved` block — including the `count`-to-`for_each` mapping for `analytics_host[0]` and `metabase_host[0]` — is exactly right; one mis-mapped address breaks the zero-diff requirement and recreates a live rule. Option (b) leaves every live state address and every rendered attribute untouched, because `local.listener_arn` already equals `aws_lb_listener.http.arn` in both workspaces. The master plan has already priced in option (b): CH-005 explicitly "removes the transitional rule duplication introduced by CH-001", so duplication is the sanctioned transitional shape, not debt this seam invents.

### 2. Guard mechanism: `lifecycle.precondition` on the HTTP listener

- **Options considered**: cross-variable `validation` block on `enable_http_redirect`; `lifecycle.precondition` on `aws_lb_listener.http`; no guard.
- **Approach chosen**: precondition on `aws_lb_listener.http` with condition `var.certificate_arn != "" || !var.enable_http_redirect`.
- **Rationale**: cross-variable validation requires Terraform ≥ 1.9 and the repo pins `>= 1.7.0` — unavailable, as the existing in-file comment near `metabase_host` already records. No guard means `enable_http_redirect = true` with an empty `certificate_arn` would 301 all port-80 traffic to a port 443 with no listener: a total outage from one flag flip. The precondition follows the module's own `metabase_host` precedent and fails the plan before any such apply.

### 3. Root plumbing: defer (resolves scope known-unknown 1)

- **Options considered**: wire `enable_http_redirect` through root `infra/main.tf`/`infra/variables.tf` now; defer all root wiring; re-carve the seam.
- **Approach chosen**: defer; no re-carve.
- **Rationale**: the decision rule in the scope says re-carve only "if the plan concludes root wiring is required now". It is not: with `default = false`, the module is complete, valid, and inert without any caller change — root `infra/main.tf` passes nothing listener-related today and continues to pass nothing. The flag first needs to be reachable at CH-005, which is human-gated and already owns the tfvars flip; wiring lands with the seam that needs it. Deferring also keeps this seam inside the approved boundary ("no root infra/*.tf or tfvars edits") instead of stretching it.

### 4. Zero-diff proof standard: validate plus structural proof, remote plan as operator gate (resolves scope known-unknown 3)

- **Options considered**: real `terraform plan` against both workspace backends; `terraform validate` plus a rendered-value proof table.
- **Approach chosen**: validate plus proof table, with the remote-state plan named as an explicit operator gate before `feat/rl412` merges to `main`.
- **Rationale**: the checkout's AWS identity reaches the S3 backend and lock table but lacks the `-var` values and third-party provider credentials `deploy-web.yml:400-451` requires, so a root plan cannot run here; faking those inputs would itself invalidate the proof. Seam 0022 of the analytics-collector plan is direct precedent for this standard on an inert infra seam.

### 5. Kept as-is, deliberately

- `aws_lb_listener.https` keeps `count = var.certificate_arn != "" ? 1 : 0`: a 443 listener cannot exist without a certificate, and locked decision 4 constrains port-80 behavior, not 443 existence. Only reasonable approach.
- `locals.listener_arn` is deleted rather than retained: after the re-pin it is unreferenced, locals hold no state, and keeping the conditional preserves the exact trap this seam exists to remove. Only reasonable approach.

## Proposed Code Changes

All changes advance CH-001.

### `infra/modules/alb/variables.tf`

- Add `variable "enable_http_redirect"`: `type = bool`, `default = false`, description stating that enabling it requires `certificate_arn` to be set and that it controls the port-80 301 redirect per locked decision 4. The `false` default is load-bearing: it is what keeps the seam zero-diff and the flag decoupled from certificate arrival.
- No changes to any existing variable.

### `infra/modules/alb/main.tf`

- `aws_lb_listener.http` (:118-149): re-key the two `dynamic "default_action"` blocks — redirect block `for_each = var.enable_http_redirect ? [1] : []`, forward block `for_each = var.enable_http_redirect ? [] : [1]`. The redirect action body (301 to port 443) and the forward target (`aws_lb_target_group.web`) are byte-for-byte unchanged; only the keys change. Add the lifecycle precondition from Design Decision 2 with an error message naming the redirect-loop/outage hazard.
- `locals` (:174): delete `listener_arn`.
- `aws_lb_listener_rule.auth_complete_to_web`, `.api_routes`, `.analytics_host`, `.metabase_host` (:178-266): change `listener_arn = local.listener_arn` to `listener_arn = aws_lb_listener.http.arn`. No other attribute changes; state addresses unchanged.
- Add four new rules attached to `aws_lb_listener.https[0].arn`, named with an `_https` suffix:
  - `auth_complete_to_web_https` — priority 90, `count = var.certificate_arn != "" ? 1 : 0`.
  - `api_routes_https` — priority 100, `count = var.certificate_arn != "" ? 1 : 0`.
  - `analytics_host_https` — priority 50, `count = var.certificate_arn != "" && var.analytics_enabled ? 1 : 0`.
  - `metabase_host_https` — priority 60, `count = var.certificate_arn != "" && var.metabase_enabled ? 1 : 0`, replicating the `metabase_host` lifecycle precondition.
- **Invariant**: each `_https` twin is attribute-identical to its port-80 twin — same priority, actions, and conditions — differing only in `listener_arn` and the `count` expression. This is CH-001's acceptance mechanism ("a future HTTPS listener carries the same rules"); reusing the same priority numbers is safe because ALB priorities are namespaced per listener.
- Each `_https` rule carries `# TODO @agent: CH-005 will remove this` (see Deferred Cleanup).

### Not changed

- `infra/modules/alb/outputs.tf`, `aws_lb.main`, all target groups, `aws_lb_listener.https`, everything outside the module.

## Production Deploy Safety

Merging this PR into `feat/rl412` triggers no deploy: `deploy-web.yml` runs only on merge to `main` (staging, automatically, with no gap between `plan` and `apply`) or manual dispatch (prod). Staging exposure therefore occurs only when `feat/rl412` later merges to `main`, at which point the zero-diff property makes the automatic apply a no-op. Required operator gate before that merge: someone with the deploy credentials runs `terraform plan` against the staging workspace and confirms no changes for `module.alb` — the remote-plan check this seam cannot run itself (Design Decision 4).

## Test Plan

- Verification command: `cd infra && terraform init -backend=false && terraform validate` — must run under a Terraform 1.7.x binary matching `ci.yml:380-387`. The PATH's 1.5.7 fails `required_version` at init; the implementer obtains a 1.7.x binary and must not edit `infra/versions.tf` to dodge the pin.
- Scope check: `git diff --name-only feat/rl412` lists exactly `infra/modules/alb/main.tf` and `infra/modules/alb/variables.tf`.
- The seam report must include a rendered-value proof table with one row per changed expression, showing old vs new rendered value under live inputs (`certificate_arn = ""`, `enable_http_redirect` unset → `false`): port-80 default action `forward` → `forward`; each rule's `listener_arn` value unchanged; each `_https` rule `count` = 0; precondition evaluates `true`.
- Guard-fires-when-invalid is not locally testable: preconditions evaluate at plan time and no plan can run here; the precondition's first live evaluation is CH-005's human-gated flip. Recorded as accepted in the risk matrix.
- Slow-path verification (remote-state plans in both workspaces) is recommended but deferred to the operator gate in Production Deploy Safety, per the seam 0022 precedent.
- CI: the infra job (`terraform validate` at 1.7) must pass on the PR.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Zero-diff claim wrong; drift auto-applies to staging when `feat/rl412` merges `main` | Unreviewed live ALB change with no plan/apply gap | Agent must check instructions | Addressed — proof table + validate + operator remote-plan gate before the `main` merge |
| A future cert re-parents live rules (ForceNew `listener_arn`), emptying port 80 | Destroy/create of live rules; routing outage during cert rollout | Agent may decide | Addressed — rules pinned to `aws_lb_listener.http.arn`; `_https` twins are new resources, no re-parent ever occurs |
| `enable_http_redirect = true` with empty `certificate_arn` | 301 to a dead port 443; total outage | Agent may decide | Addressed — precondition on `aws_lb_listener.http` (Design Decision 2) |
| Redirect enabled while Cloudflare still fetches origin over HTTP | Infinite redirect loop for all proxied requests | Agent must confirm with user | Deferred to CH-005 — flag defaults `false`, unreachable from tfvars, and CH-005 is human-gated |
| `_https` twins drift from port-80 twins before CH-005 | 443 rule set diverges from 80 on cert arrival | Agent may decide | Addressed — attribute-identity invariant pinned in Proposed Code Changes; report reviewer checks it |
| Implementer edits `versions.tf` or uses 1.5.7 to force validate | Verification meaningless or CI mismatch | Agent may decide | Addressed — 1.7.x binary pinned; `versions.tf` edit forbidden |
| Reviewer concludes root wiring belongs in CH-001 now | Boundary stretch or rework | Agent must check instructions | Addressed — decision rule pinned: defer stands unless reviewer overturns, in which case re-carve per scope, not stretch |

## Deferred Cleanup

- The four `_https` twin rules in `infra/modules/alb/main.tf` are transitional duplication; the master plan assigns their removal to CH-005. Each carries `# TODO @agent: CH-005 will remove this`.

## Dependencies

- PR #455 (`feat/rl412`) must exist as the stack base; if it merges first, rebase onto `origin/main` and retarget `main` per front matter. No prior seams.
