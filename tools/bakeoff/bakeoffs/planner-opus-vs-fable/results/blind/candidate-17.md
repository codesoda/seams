---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB redirect decoupled behind explicit opt-in flag"
tier: 2
tier_rationale: "Tier 2 per locked decision 7: pure conditional restructure that verifiably changes no live behavior — certificate_arn is unset in both workspaces and the new flag defaults to false, so every changed expression renders identically today."
checklist_ids: ["CH-001"]
branch: "feat/rl412-0001-alb-redirect-flag"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from feat/rl412, PR targets feat/rl412; rebase onto origin/main if #455 merges first."
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "CH-001 must break the coupling between certificate_arn presence and port-80 behavior before CH-002 lands a certificate, because today a cert appearing simultaneously flips port 80 to a 301 redirect and reparents every listener rule — the redirect-loop precursor named in the risk register."
summary: "Gates the port-80 HTTP→HTTPS redirect behind a new enable_http_redirect flag defaulting to false, pins the four existing listener rules to the port-80 listener, and adds cert-gated HTTPS twins of those rules — all rendering zero-diff today."
key_points:
  - "New module variable enable_http_redirect (default false) becomes the only control of the port-80 default action; certificate_arn no longer touches port-80 behavior."
  - "local.listener_arn is deleted; existing rules pin to the HTTP listener and four new *_https twin rules (count-gated on certificate_arn) attach to the HTTPS listener — the transitional duplication CH-005 removes."
  - "Verification is terraform validate (TF ≥ 1.7) plus a per-expression zero-diff rendering proof; remote-state plan is an operator gate per the seam-0022 precedent."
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

Today, adding a TLS certificate to the load balancer would silently do three things at once: turn on HTTPS, force all plain-HTTP visitors into a redirect, and move every routing rule off the plain-HTTP port. Because our CDN currently talks to the origin over plain HTTP, that redirect would put every request into an infinite loop. This seam makes the redirect its own explicit switch, off by default, and ensures the plain-HTTP port keeps its full routing rules no matter what — so a certificate can land later (CH-002) without changing anything visitors experience. Nothing is user-visible now: with the switch off and no certificate present, the infrastructure renders exactly as it does today.

## Discovery Summary

- Port-80 behavior is triple-coupled to `certificate_arn` today: the redirect default action (`aws_lb_listener.http`, main.tf:118-149), the HTTPS listener's existence (`aws_lb_listener.https`, :152-171), and rule placement via `locals.listener_arn` (:174) all key on `var.certificate_arn != ""`.
- The rule-placement coupling is the hidden recreate hazard: `listener_arn` on `aws_lb_listener_rule` is ForceNew, so a cert appearing would destroy and recreate all four rules on the HTTPS listener, leaving port 80 with only its default action.
- `certificate_arn` is unset in both live tfvars (staging, prod); its only other occurrence is a commented sample in `infra/terraform.tfvars.example`. Every cert-keyed conditional therefore renders the same value today, which is what makes a zero-diff restructure possible.
- Root `infra/main.tf` passes nothing listener- or redirect-related to the module beyond `certificate_arn`, and no file outside `infra/modules/alb/` references any listener or rule address — the blast radius is genuinely module-local.
- Version constraints matter for the guard mechanism: cross-variable `validation` needs Terraform ≥ 1.9, but `infra/versions.tf:2` requires only `>= 1.7.0`, CI runs 1.7, and this checkout's PATH terraform is 1.5.7. `lifecycle.precondition` (TF 1.2) is the available guard, and the module already uses it on `metabase_host` (:239-266).

## Seam Boundary

- **Smallest slice now**: one commit to `infra/modules/alb/main.tf` and `infra/modules/alb/variables.tf` that (a) adds `enable_http_redirect`, (b) rekeys the port-80 default actions on it, (c) pins the four existing rules to the HTTP listener, and (d) adds four cert-gated HTTPS twin rules. `outputs.tf` is untouched — it exports only `alb_dns_name` and `alb_zone_id`, neither affected.
- **Checklist coverage**: CH-001 in full at the module level.
- **Explicit non-scope**: ACM/Cloudflare/DNS resources (CH-002); root `infra/main.tf` / `infra/variables.tf` pass-through and any tfvars edit (deferred, see Design Decision 1); enabling the redirect anywhere (CH-005); removing the rule duplication this seam introduces (CH-005 cleanup); SG changes (CH-006); docs (CH-007).
- **Why this is not smaller**: the flag, the rekeyed default actions, and the rule pinning are one atomic invariant — landing the flag without unpinning rules from `local.listener_arn` would leave the reparenting hazard live, and landing rule pinning without the flag would leave the redirect cert-coupled, violating locked decision 4 either way.

## Tier Rationale and Gates

- **Tier evidence**: locked decision 7 defaults RL-412 to Tier 3 but permits Tier 2 for a seam that "verifiably changes no live behavior." This seam qualifies on two independent facts: `certificate_arn` is empty in both live workspaces, and the new flag defaults to `false`. The Proposed Code Changes section carries a per-expression rendering proof showing every changed conditional evaluates to its current value under those inputs; no resource is added, changed, destroyed, or renamed in state.
- **Gate impact**: Tier 2 requires seam-plan-reviewer approval before implementation and report-reviewer approval before commit; no human `/discuss` gate. The reviewer is expected, per locked decision 7, to attack the Tier 2 call — the rendering proof and the operator-gate plan (below) are the material to attack.
- **Risk alignment**: every row in Identified Risks is either structurally addressed by a pinned decision or explicitly deferred to a named operator gate. The residual risk (undetected state drift making "zero-diff" false in a live workspace) is bounded by the deploy path: this PR targets `feat/rl412`, which triggers no deploy; staging auto-apply fires only when the stack later merges to `main`, and the operator gate in Production Deploy Safety sits before that merge.

## Design Decisions

### 1. Root plumbing for the new flag: defer, do not re-carve

- **Options considered**: (a) wire `enable_http_redirect` through root `infra/main.tf`/`infra/variables.tf` now; (b) declare the variable in the module only, defaulting `false`, and defer root wiring.
- **Approach chosen**: (b).
- **Rationale**: the scope's known-unknown instructs re-carving only "if the plan concludes root wiring is required now." It is not required: a module variable with a default needs no caller pass-through, and no live workspace can flip the flag until CH-005's human-gated enablement — which must touch root plumbing and tfvars anyway. Wiring root now would violate the boundary ("no root infra/*.tf or tfvars edits") for zero functional gain. Root pass-through lands with CH-005 or an immediately preceding plumbing seam.

### 2. Redirect gate: flag alone, with a precondition guard against cert-less enablement

- **Options considered**: (a) redirect keyed on `var.enable_http_redirect` alone; (b) redirect keyed on `var.enable_http_redirect && var.certificate_arn != ""`.
- **Approach chosen**: (a), plus a `lifecycle.precondition` on `aws_lb_listener.http` requiring `!var.enable_http_redirect || var.certificate_arn != ""`.
- **Rationale**: (b) re-couples port-80 behavior to cert presence — removing a cert would silently switch port 80 from redirect back to forward, exactly the implicit behavior change locked decision 4 forbids. (a) makes the flag the sole behavioral input; the precondition converts the one nonsensical combination (redirect on, no cert, so port 443 has no listener) into a plan-time error instead of a silent black hole. A cross-variable `validation` block cannot express this under the repo's `>= 1.7.0` constraint (needs TF 1.9); `precondition` ships in TF 1.2 and follows the module's existing `metabase_host` precedent.

### 3. Dual-listener rules: twin resources, not for_each conversion

- **Options considered**: (a) convert each `aws_lb_listener_rule` to `for_each` over the set of active listeners, with `moved` blocks mapping every old address; (b) keep the four existing rules pinned to `aws_lb_listener.http.arn` and add four new cert-gated `*_https` twin resources.
- **Approach chosen**: (b).
- **Rationale**: three reasons (a) loses. First, `for_each` conversion renames every rule's state address; even with correct `moved` blocks the plan is not literally clean, and one missed mapping means destroy/create of a live rule. Second, `analytics_host` and `metabase_host` already use `count` — folding their enable flags into `for_each` key sets multiplies the conditional surface for no benefit. Third, the master plan already names this seam's mechanism: CH-005 "removes the transitional rule duplication introduced by CH-001" — the plan of record expects duplicated rule resources, and (b) produces exactly that, trivially removable later by deleting four resources. Same-number priorities on both listeners are safe because ALB priorities are namespaced per listener.

### 4. Fate of `local.listener_arn`: delete it

- Only reasonable approach. The local exists solely to reparent rules on cert appearance — the behavior this seam eliminates. Redefining it as a constant alias of `aws_lb_listener.http.arn` would preserve a misleadingly-named indirection; deleting it and pinning each rule directly is the honest form. Rendered value is identical today (cert unset ⇒ the local already evaluates to `aws_lb_listener.http.arn`), so the attribute does not change in state and ForceNew does not fire.

## Proposed Code Changes

### `infra/modules/alb/variables.tf` (CH-001)

- Add variable `enable_http_redirect`: `type = bool`, `default = false`, description stating it is the sole control of the port-80 HTTP→HTTPS redirect per master-plan locked decision 4 and that enabling it requires `certificate_arn` to be set.
- No other variable changes. No `validation` block on it (cross-variable validation unavailable at TF 1.7; the guard lives on the listener resource per Design Decision 2).

### `infra/modules/alb/main.tf` (CH-001)

**`aws_lb_listener.http` (:118-149)** — rekey both dynamic default_action blocks and add the guard:

- Redirect block: `for_each = var.enable_http_redirect ? [1] : []` (was `var.certificate_arn != "" ? [1] : []`). Redirect body unchanged (301 to port 443).
- Forward block: `for_each = var.enable_http_redirect ? [] : [1]` (was `var.certificate_arn == "" ? [1] : []`). Forward target unchanged (`aws_lb_target_group.web`).
- Invariant: the two conditions are exact complements of one boolean — exactly one default action exists for every input, with no reachable zero-action or two-action state.
- Add `lifecycle { precondition { condition = !var.enable_http_redirect || var.certificate_arn != "" } }` with an error message naming the flag and the missing cert.

**`aws_lb_listener.https` (:152-171)** — unchanged. `count = var.certificate_arn != "" ? 1 : 0` stays; cert presence gating the 443 listener's existence is legitimate (locked decision 4 constrains only port-80 behavior).

**`locals` (:174)** — delete `listener_arn`.

**Existing four rules (:178-266)** — in each of `aws_lb_listener_rule.auth_complete_to_web`, `.api_routes`, `.analytics_host`, `.metabase_host`: replace `listener_arn = local.listener_arn` with `listener_arn = aws_lb_listener.http.arn`. No other attribute changes; the `metabase_host` precondition stays.

**New four twin rules (CH-001, transitional — CH-005 removes)** — add:

| Address | `count` | Priority | Mirrors |
|---|---|---|---|
| `aws_lb_listener_rule.auth_complete_to_web_https` | `var.certificate_arn != "" ? 1 : 0` | 90 | forward to `aws_lb_target_group.web`, path `/auth/complete` |
| `aws_lb_listener_rule.api_routes_https` | `var.certificate_arn != "" ? 1 : 0` | 100 | forward to `aws_lb_target_group.api`, paths `["/api/*", "/health", "/auth/*"]` |
| `aws_lb_listener_rule.analytics_host_https` | `var.certificate_arn != "" && var.analytics_enabled ? 1 : 0` | 50 | forward to `aws_lb_target_group.analytics[0]`, host-header `var.analytics_host` |
| `aws_lb_listener_rule.metabase_host_https` | `var.certificate_arn != "" && var.metabase_enabled ? 1 : 0` | 60 | forward to `aws_lb_target_group.metabase[0]`, host-header `var.metabase_host`, replicate the `metabase_host != ""` precondition |

- Each sets `listener_arn = aws_lb_listener.https[0].arn`. The `[0]` index is safe: every twin's `count` condition implies the listener's `count` condition, so the twin exists only when `aws_lb_listener.https[0]` exists.
- Invariant satisfying CH-001 acceptance: for any input, the port-80 listener carries all applicable rules, and whenever the HTTPS listener exists it carries the same applicable rules at the same priorities.

**Zero-diff rendering proof** (inputs as live today: `certificate_arn = ""`, `enable_http_redirect` absent ⇒ `false`):

| Expression | Renders before | Renders after |
|---|---|---|
| http redirect block for_each | `[]` (cert empty) | `[]` (flag false) |
| http forward block for_each | `[1]` (cert empty) | `[1]` (flag false) |
| `aws_lb_listener.https` count | `0` | `0` (unchanged) |
| existing rules' `listener_arn` | `aws_lb_listener.http.arn` via local | `aws_lb_listener.http.arn` literal |
| four `*_https` rule counts | n/a | `0` — no resources |
| new precondition | n/a | `!false || … ⇒ true` — passes |
| deleted local, new variable | n/a | no state footprint |

No state address changes, no attribute value changes, no resource count changes ⇒ `terraform plan` in both workspaces is a no-op.

## Production Deploy Safety

- This PR targets `feat/rl412` (stacked on #455); merging it triggers no deploy — `deploy-web.yml` fires on `main` (staging, auto plan+apply with no approval gap) and manual dispatch (prod).
- The exposure window is the eventual `feat/rl412` → `main` merge, where staging auto-applies. Operator gate, following the `docs/plans/2026-07-06-analytics-collector.md` seam-0022 precedent: before that merge, an operator with the full `-var` set and provider credentials runs `terraform plan` against the staging workspace and confirms "no changes"; prod's manual dispatch gets the same check at dispatch time. This gate is recorded on the stack merge, not this seam's report — this checkout can reach the S3 backend but lacks the ~30 `-var` values and Stripe/Temporal/Cloudflare credentials `deploy-web.yml:400-451` supplies, so a real remote plan is not runnable here (known-unknown 3 resolved: validate plus the rendering proof gates this seam; remote plans are operator gates).

## Test Plan

- No test framework exists for this module in the pack; verification is Terraform-native.
- `terraform -chdir=infra init -backend=false && terraform -chdir=infra validate` — must run under Terraform ≥ 1.7.0; the PATH default 1.5.7 fails `infra/versions.tf:2` `required_version`, so the implementer uses a ≥ 1.7 binary locally, and the CI infra job (`ci.yml:380-387`, TF 1.7) is the authoritative pass.
- Reproduce the zero-diff rendering proof table in the seam report against the final diff, expression by expression.
- Manual review assertion for the reviewer: grep the final `infra/modules/alb/main.tf` for `local.listener_arn` (zero occurrences) and for `certificate_arn` inside `aws_lb_listener.http` (only the precondition, never a default_action key).
- Slow-path (remote-state `terraform plan` in both workspaces) recommended but deferred to the operator gate above — not executable from this checkout.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Implementer converts rules to `for_each` instead of twin resources | State-address renames; a missed `moved` mapping destroys/recreates a live listener rule | Agent may decide | Addressed — twin-resource approach pinned (Design Decision 3) |
| Guard written as cross-variable `validation` block | Fails under TF 1.7 (needs 1.9); CI validate breaks | Agent may decide | Addressed — `precondition` pinned (Design Decision 2) |
| A changed expression does not render identically in a live workspace (state drift vs tfvars) | Staging auto-applies a real change on stack merge to `main` | Agent must confirm with user | Deferred — operator-gate staging plan before `feat/rl412` → `main` (Production Deploy Safety) |
| Twin rule indexes `https[0]` when listener count is 0 | Plan-time index error once cert lands (CH-002) | Agent may decide | Addressed — every twin `count` implies the listener count condition |
| Flag enabled while CDN still fetches origin over HTTP | Infinite redirect loop for every proxied request (risk register) | Agent must confirm with user | Deferred to CH-005 — enablement is human-gated there; this seam keeps the flag `false` everywhere and adds the cert precondition |
| PR #455 merges before this PR | Stale base branch | Agent may decide | Addressed — rebase onto `origin/main` per merge_strategy |

## Deferred Cleanup

- Four `aws_lb_listener_rule.*_https` twin resources in `infra/modules/alb/main.tf` duplicate the port-80 rule set. Needed now so a future HTTPS listener carries the full rule set the moment it exists (CH-001 acceptance). CH-005 removes the duplication. Each twin carries `# TODO @agent: CH-005 will remove this transitional rule duplication`.

## Dependencies

- Stacked on PR #455 (`feat/rl412` base); no prior RL-412 seam required. CH-002 depends on this seam being merged into the stack before any certificate work begins.
