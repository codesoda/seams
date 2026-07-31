---
artifact: seam_plan
issue: RL-412
seam_id: "0001"
title: "ALB redirect decouple: explicit opt-in flag, dual-listener rule duplication"
tier: 2
tier_rationale: "Tier 2 per locked decision 7: every changed expression evaluates identically with certificate_arn unset in both live workspaces, so the seam verifiably changes no live behavior."
commit_slots: 1
checklist_ids: ["CH-001"]
branch: "feat/rl412-0001-alb-redirect-flag"
pr_strategy: "single_pr"
seam_pr_shape: "stacked_pr"
merge_strategy: "Stack on PR #455 — branch from feat/rl412, PR targets feat/rl412; rebase onto origin/main if #455 merges first."
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "This seam exists because the ALB module couples the port-80 redirect and listener-rule placement to certificate_arn presence, so landing a certificate in CH-002 would implicitly flip port-80 behavior and reparent every listener rule — the exact hazard locked decision 4 forbids."
summary: "Restructure infra/modules/alb conditionals so the HTTP→HTTPS redirect is keyed to a new off-by-default http_redirect_enabled flag and port-80 listener rules stay pinned to port 80, with count-gated HTTPS duplicates for a future certificate."
key_points:
  - "Redirect default_action keyed purely on the new flag, never on certificate_arn; invalid flag-without-cert fails loudly via lifecycle precondition."
  - "Rules duplicated per listener via count-gated _https resources; locals.listener_arn deleted; no state address changes, no moved blocks."
  - "Zero-diff proven structurally (proof table in report) plus terraform validate under 1.7; remote-state plan left as an operator gate per seam 0022 precedent."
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

# Seam Plan: 0001 - ALB redirect decouple: explicit opt-in flag, dual-listener rule duplication

Front matter above is the skim index; sections below are the full reviewable body.

## Human Summary

The load balancer today decides whether to bounce plain-web traffic to the
secure port based on whether a certificate happens to be configured. This seam
gives that redirect its own switch, off by default, so that installing a
certificate later can never silently change how existing traffic is handled.
It is the first RL-412 item and it must land before any certificate does,
because the current wiring plus a proxied CDN fetching over plain HTTP would
send every request into an infinite redirect loop. Nothing changes observably:
both live environments render byte-identical infrastructure before and after.

## Discovery Summary

- The hazard is double: `aws_lb_listener.http` (:118-149) flips its default
  action from forward to 301 on `certificate_arn != ""`, and
  `locals.listener_arn` (:174) simultaneously reparents all four
  `aws_lb_listener_rule` resources onto the HTTPS listener. Since
  `listener_arn` is ForceNew, a cert landing today would destroy and recreate
  every rule *and* strip port 80 of its rule set in one apply.
- `certificate_arn` is unset in both live tfvars, so every conditional in the
  module currently resolves to its no-cert branch — the basis of the zero-diff
  argument.
- Root `infra/main.tf` passes nothing listener- or redirect-related to the
  module, and nothing outside `infra/modules/alb/` references listener or rule
  addresses; the module boundary is real.
- Surprise: the in-file comment above `metabase_host` claims the repo pins
  Terraform `>= 1.5`, but `infra/versions.tf:2` pins `>= 1.7.0`. Either way
  cross-variable `validation` (needs 1.9) is unavailable; the comment is
  stale, not load-bearing.
- Surprise: the bare `terraform` on PATH is 1.5.7, below the `>= 1.7.0`
  constraint, so local init/validate fails without a 1.7 binary; CI's infra
  job (`ci.yml:380-387`) runs the same validate under 1.7.

## Seam Boundary

- **Smallest slice now**: one commit restructuring conditionals in
  `infra/modules/alb/main.tf` and adding one variable to
  `infra/modules/alb/variables.tf`. `outputs.tf` is untouched — it exposes
  only `alb_dns_name`/`alb_zone_id` and this seam creates nothing a consumer
  needs.
- **Checklist coverage**: CH-001 only.
- **Explicit non-scope**: ACM/Cloudflare/DNS (CH-002); root
  `infra/main.tf`/`infra/variables.tf` pass-through and any tfvars flip
  (deferred, see Proposed Plan Changes); enabling the redirect anywhere
  (CH-005); removing the rule duplication this seam introduces (CH-005); SG
  changes (CH-006); docs (CH-007).
- **Why this is not smaller**: the flag, the default-action rekeying, and the
  rule-placement fix are one atomic invariant — splitting them leaves an
  intermediate state where either the redirect is still cert-coupled or the
  rules still reparent on cert arrival, and each half would fail the CH-001
  acceptance on its own.

Known-unknown resolution (root plumbing): root wiring is **not** required in
this seam. The flag defaults to `false`, root passes nothing, so the module is
correct and inert with zero root edits; nothing needs to flip the flag until
CH-005. The scope's re-carve trigger is not met. If implementation discovers a
root edit is unavoidable, stop and re-carve per the scope artifact — do not
stretch the boundary.

## Tier Rationale and Gates

- **Tier evidence**: Tier 2 under locked decision 7's escape hatch — the seam
  "verifiably changes no live behavior." Verification is structural: with
  `certificate_arn = ""` (true in both workspace tfvars) and
  `http_redirect_enabled` defaulting `false`, every changed expression
  evaluates to its current value, every new resource has `count = 0`, and no
  state address changes. The report must carry the per-expression proof table
  (see Test Plan); a Tier 2 claim resting on "trust me" would rightly fail
  reviewer critique.
- **Gate impact**: plan-reviewer approval before implementation and
  report-reviewer approval before commit; no human `/discuss` gate.
- **Risk alignment**: all four scope risk flags describe hazards this seam
  *removes* or *defers*, not hazards it exercises — the redirect stays off,
  rules keep their listener and their state addresses, and the stacked PR
  targets `feat/rl412` so no staging auto-apply fires on this merge.
- **Tier 3 trigger**: raise to Tier 3 if any changed expression cannot be
  shown identical under cert-unset in the proof table, or if root files must
  be touched. Either finding also voids the boundary, so it routes back
  through re-carve, not a silent tier bump.

## Design Decisions

### D1: Flag name and default — `http_redirect_enabled`, bool, default `false`

- **Options**: `http_redirect_enabled` (default false) vs
  `enable_http_redirect` vs no default (required input).
- **Chosen**: `variable "http_redirect_enabled"`, type `bool`, `default = false`,
  in `infra/modules/alb/variables.tf`.
- **Rationale**: the module's existing toggles are `analytics_enabled` and
  `metabase_enabled`, so the `*_enabled` suffix is the established pattern;
  `enable_*` would be a second convention for no gain. A required input loses
  outright: root passes nothing today, so a required variable breaks both
  workspaces and forces the root plumbing the scope defers. Default `false`
  is what makes the seam inert and the boundary hold.

### D2: Redirect keyed purely on the flag, invalid combo fails loudly

- **Options**: (a) key the redirect `default_action` on
  `var.http_redirect_enabled` alone, guarded by a `lifecycle.precondition`
  rejecting flag-true-with-cert-empty; (b) key it on
  `var.http_redirect_enabled && var.certificate_arn != ""` with no guard;
  (c) flag alone, no guard.
- **Chosen**: (a). In `aws_lb_listener.http`, the redirect dynamic block
  becomes `for_each = var.http_redirect_enabled ? [1] : []` and the forward
  block becomes `for_each = var.http_redirect_enabled ? [] : [1]`. Add to
  `aws_lb_listener.http` a
  `lifecycle { precondition }` with
  `condition = !var.http_redirect_enabled || var.certificate_arn != ""` and
  an error message naming both variables.
- **Rationale**: (b) recreates the exact coupling locked decision 4 forbids —
  with flag true and cert empty it silently forwards, and the moment CH-002
  lands a cert the redirect flips on with no operator action, which is
  "enabling a certificate implicitly changing port-80 behavior" verbatim.
  (c) allows applying a 301-to-443 with no HTTPS listener (its
  `count` is cert-gated), refusing all redirected traffic. (a) makes the
  invalid combination a plan-time error. Precondition, not variable
  `validation`: cross-variable validation needs Terraform 1.9 and the repo
  pins `>= 1.7.0` (`infra/versions.tf:2`); `metabase_host` (:239-266) already
  uses precondition for exactly this reason, so this follows in-module
  precedent. The module cannot see Cloudflare zone state (it has no
  Cloudflare provider or input), so the redirect-loop hazard itself cannot be
  guarded here — it is held off by the flag default and CH-005's human gate.

### D3: Rule placement — count-gated duplicate `_https` rules, delete `locals.listener_arn`

- **Options**: (a) keep `local.listener_arn` switching rules between
  listeners; (b) convert each rule to `for_each` over listeners with `moved`
  blocks; (c) pin the four existing rules to `aws_lb_listener.http.arn` and
  add four parallel count-gated `_https` rules on
  `aws_lb_listener.https[0].arn`.
- **Chosen**: (c).
- **Rationale**: (a) violates CH-001 acceptance — the instant a cert lands,
  all rules reparent to 443 (ForceNew destroy/create of every rule) and port
  80 is left with only its default action. (b) changes every state address
  (`api_routes` → `api_routes["http"]`), requiring a `moved` block per
  address including the count instances `analytics_host[0]` and
  `metabase_host[0]`; any missed mapping plans a destroy/create, and the plan
  output carries move notations that muddy the zero-diff proof this Tier 2
  call depends on. (c) touches no state address — the existing rules'
  `listener_arn` changes only in expression, from `local.listener_arn` to the
  literal `aws_lb_listener.http.arn`, which is the same resolved value while
  `certificate_arn` is unset, so no ForceNew fires. (c) is also what the
  master plan already expects: CH-005 is chartered to remove "the
  transitional rule duplication introduced by CH-001." Delete
  `locals.listener_arn` (:174) entirely — the four rules are its only
  consumers, it is the reparenting mechanism itself, and locals hold no
  state, so removal is diff-free.

### D4: Verification depth — CI validate plus structural proof, plan as operator gate

- **Options**: real `terraform plan` against both workspaces vs
  `terraform validate` under 1.7 plus a structural zero-diff proof table.
- **Chosen**: the latter, resolving the scope's third known unknown.
- **Rationale**: a real plan is not executable from this seat —
  `deploy-web.yml:400-451` supplies ~30 `-var` values plus Stripe, Temporal,
  and Cloudflare credentials this checkout lacks; AWS state access alone is
  insufficient. Precedent `docs/plans/2026-07-06-analytics-collector.md` seam
  0022 shipped an inert infra-only seam on exactly this basis: validate plus
  a structural proof table, remote-state plan checks left as operator gates.
  The proof here is fully enumerable (finite set of changed expressions, each
  with a decidable value under cert-unset), which is stronger than the
  general case.

## Proposed Code Changes

All changes advance CH-001.

### `infra/modules/alb/variables.tf`

- Add `variable "http_redirect_enabled"` — `type = bool`, `default = false`,
  description stating it controls the port-80 301 redirect and requires
  `certificate_arn` to be set (per D1). No other variable changes.

### `infra/modules/alb/main.tf`

- `aws_lb_listener.http` (:118-149): rekey both dynamic `default_action`
  blocks per D2 — redirect on `var.http_redirect_enabled ? [1] : []`,
  forward on `var.http_redirect_enabled ? [] : [1]`. Add the D2
  `lifecycle.precondition`. `var.certificate_arn` no longer appears anywhere
  in this resource except inside the precondition — invariant: no
  `default_action` content depends on `certificate_arn`.
- `locals` (:174): delete `listener_arn` (per D3).
- Existing four `aws_lb_listener_rule` resources (`auth_complete_to_web`,
  `api_routes`, `analytics_host`, `metabase_host`): change `listener_arn`
  from `local.listener_arn` to `aws_lb_listener.http.arn`. Nothing else in
  these resources changes — priorities, conditions, actions, `count`
  expressions, and the `metabase_host` precondition stay byte-for-byte.
- Add four new resources, each attached to `aws_lb_listener.https[0].arn`,
  mirroring its counterpart's priority, conditions, and forward action
  exactly (priorities are namespaced per listener, so reuse is legal):
  - `aws_lb_listener_rule.auth_complete_to_web_https` —
    `count = var.certificate_arn != "" ? 1 : 0`, priority 90, forward to
    `aws_lb_target_group.web`, path `/auth/complete`.
  - `aws_lb_listener_rule.api_routes_https` — same count gate, priority 100,
    forward to `aws_lb_target_group.api`, paths
    `["/api/*", "/health", "/auth/*"]`.
  - `aws_lb_listener_rule.analytics_host_https` —
    `count = var.certificate_arn != "" && var.analytics_enabled ? 1 : 0`,
    priority 50, forward to `aws_lb_target_group.analytics[0]`, host-header
    `var.analytics_host`.
  - `aws_lb_listener_rule.metabase_host_https` —
    `count = var.certificate_arn != "" && var.metabase_enabled ? 1 : 0`,
    priority 60, forward to `aws_lb_target_group.metabase[0]`, host-header
    `var.metabase_host`, duplicating the `metabase_host` lifecycle
    precondition.
  - `count`, not `for_each`, for consistency with every conditional resource
    in this module (`aws_lb_listener.https`, `analytics_host`,
    `metabase_host`) and to avoid keyed addresses.
  - Each duplicate carries the Deferred Cleanup TODO comment (below).
- `aws_lb_listener.https` (:152-171), `aws_lb.main`, all target groups:
  untouched.

Module invariants after this seam:

1. No expression in `aws_lb_listener.http`'s `default_action` blocks
   references `var.certificate_arn`.
2. Every rule with an `_https`-suffixed name is a content-identical mirror of
   its port-80 counterpart except for `listener_arn` and its cert-gated
   `count`.
3. No resource state address existing before this seam changes; no `moved`
   blocks appear in the module.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Decouple redirect behind `http_redirect_enabled`; pin rules to port 80; add count-gated HTTPS rule duplicates | `infra/modules/alb/main.tf`, `infra/modules/alb/variables.tf` | `cd infra && terraform init -backend=false && terraform validate` |

The c1 command must run under a Terraform 1.7.x binary matching
`ci.yml:380-387`; the PATH binary (1.5.7) fails the `>= 1.7.0` constraint at
init. If no 1.7 binary is obtainable locally, the CI infra job executing the
identical command is the authoritative pass, cited by run URL in the report.

## Production Deploy Safety

This PR targets `feat/rl412`, so merging it triggers no deploy —
`deploy-web.yml` fires only on merge to `main` (staging, automatic) or manual
dispatch (prod). The exposure point is later, when the #455 stack merges to
`main`: staging then runs `terraform plan` and `apply` consecutively with no
approval gap (`deploy-web.yml:400-451`). The zero-diff proof table is
therefore the safety mechanism for that future merge, and the report must
state it in terms an operator can re-check against the recorded plan output in
the deploy run.

## Proposed Plan Changes

- Master plan CH-001 lists root `infra/main.tf`/`infra/variables.tf`
  plumbing as a likely-touch. This seam demonstrates it is unnecessary now
  (D1: default `false`, root passes nothing). Impact: the root pass-through
  and tfvars flip must land with or before CH-005, which is where the flag is
  first flipped — CH-005's carve should absorb that plumbing explicitly so it
  is not orphaned.

## Test Plan

No application tests; the module has no test harness in the pack and the seam
is HCL-only.

- **Validate**: `cd infra && terraform init -backend=false && terraform
  validate` under Terraform 1.7.x (see Planned Commits note). Expected: pass.
- **Structural zero-diff proof table** (required in the report): one row per
  changed expression, each row showing the pre-change value and post-change
  value under `certificate_arn = ""` and `http_redirect_enabled = false`.
  Rows to cover, all expected identical/absent:
  1. `http` listener redirect block `for_each`: `[]` before (cert empty),
     `[]` after (flag false).
  2. `http` listener forward block `for_each`: `[1]` before, `[1]` after.
  3. Each of the four existing rules' `listener_arn`: resolves to
     `aws_lb_listener.http.arn` before (via the local) and after (literal) —
     same value, so no ForceNew.
  4. Each `_https` rule `count`: `0` — resource absent.
  5. `locals.listener_arn` deletion: locals carry no state — no diff.
  6. Both preconditions: evaluate `true` (flag false; `metabase` precondition
     unchanged) — no effect.
  7. `http_redirect_enabled` variable: unset by root, default applies — no
     state.
- **Slow path**: recommended but operator-owned — a real `terraform plan`
  against the staging workspace before the #455 stack merges to `main`,
  expected `0 to add, 0 to change, 0 to destroy`. Not runnable from this seat
  (missing `-var` values and provider credentials); left as an operator gate
  per the seam 0022 precedent.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| Zero-diff argument has a hole; stack merge to `main` auto-applies a real change to staging with no plan/apply gap | Unintended staging listener/rule change | Agent may decide | Addressed — per-expression proof table required in report; reviewer critiques Tier 2 per locked decision 7; operator plan gate recommended before stack merge |
| Implementer varies the existing rules' `listener_arn` expression beyond the pinned literal (e.g. reintroduces a conditional or converts to `for_each`) | ForceNew destroy/create of live rules on next apply | Agent may decide | Addressed — literal `aws_lb_listener.http.arn` pinned; module invariant 3 forbids address changes and `moved` blocks |
| Implementer reaches for cross-variable `validation` for the flag guard | `terraform validate` fails under CI's 1.7 (feature ships in 1.9) | Agent may decide | Addressed — `lifecycle.precondition` pinned per `metabase_host` precedent |
| Flag later flipped `true` without a certificate | Port 80 redirects to a nonexistent 443 listener; all traffic refused | Agent may decide | Addressed — D2 precondition makes the combination a plan-time error |
| Redirect enabled while Cloudflare still fetches origin over HTTP | Infinite redirect loop on every proxied request | Agent must confirm with user | Deferred to CH-005 — flag stays `false` everywhere in this seam; CH-005 is human-gated |
| Root plumbing turns out to be required during implementation | Boundary breach | Agent must ask user what to do | Addressed — decision rule pinned: stop and re-carve, never stretch |
| Duplicate priorities (50/60/90/100) on the HTTPS listener rejected | Apply failure when a cert first lands | Agent may decide | Addressed — priorities are namespaced per listener (pack Terraform-behavior fact); duplicates across listeners are legal |
| Local Terraform 1.5.7 silently used for verification | False verification signal or hard failure at init | Agent may decide | Addressed — 1.7.x requirement pinned in Planned Commits; CI infra job is the authoritative fallback |

## Deferred Cleanup

- The four `_https` duplicate rules in `infra/modules/alb/main.tf` are
  transitional by design; CH-005 removes the duplication (alongside removing
  the port-80 copies once the redirect is enabled). Each duplicate carries
  `# TODO @agent: CH-005 removes this transitional duplicate rule`.

## Dependencies

- PR #455 (`feat/rl412`) is the stack base; this branch forks from it. No
  seam-ordering dependencies — `depends_on` is empty and CH-002 depends on
  this seam, not the reverse.
