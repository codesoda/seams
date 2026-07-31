# Task 2: Write the seam plan for CH-001 (ALB redirect decouple)

You are a seam planner for the product "relay" (run by relayhq; AWS/Terraform
infrastructure fronted by Cloudflare). The relay codebase is NOT available to
you; the Context Pack below is your complete and only knowledge of it. Treat
every pack fact as verified ground truth; do not invent symbols, files, or
line numbers not in the pack.

Write a complete seam plan — YAML front matter plus body — for checklist item
CH-001 of issue RL-412 (master plan
`docs/plans/2026-07-24-origin-https-hardening.md`), planning from the
approved scope artifact below.

## Scope artifact (approved; plan from this)

```yaml
artifact: seam_scope
issue: RL-412
seam_id: "0001"
checklist_ids: [CH-001]
accomplishes: "ALB module's HTTP→HTTPS redirect and listener-rule placement
  are controlled by an explicit opt-in flag, independent of certificate_arn
  presence, removing the redirect-loop hazard before any cert lands"
boundary: "infra/modules/alb only (main.tf, variables.tf, outputs.tf if
  needed); pure conditional restructure — no new AWS resource types, no
  ACM/Cloudflare/DNS resources, no root infra/*.tf or tfvars edits; rendered
  plan must be zero-diff in both live workspaces (certificate_arn unset
  everywhere today)"
non_scope:
  - "ACM certificates / Cloudflare validation records (CH-002)"
  - "root infra/main.tf / infra/variables.tf plumbing and tfvars flag flips
    (deferred; see known_unknowns)"
  - "enabling the redirect anywhere (CH-005)"
  - "removing transitional rule duplication (CH-005 cleanup)"
  - "SG changes (CH-006), docs (CH-007)"
provisional_tier: 2
risk_flags: [alb-listener-topology, redirect-loop-hazard-precursor,
  listener-rule-reparenting-recreate, staging-auto-apply-on-merge]
known_unknowns:
  - "Whether root infra/main.tf/variables.tf pass-through for the new flag
    must land here or defer — master plan CH-001 lists root plumbing as a
    likely-touch; if the plan concludes root wiring is required now,
    re-carve rather than stretch this boundary"
  - "Exact dual-listener rule mechanism satisfying CH-001 acceptance 'port
    80 keeps its full rule set while a future HTTPS listener carries the
    same rules' — planner decision"
  - "Whether zero-diff proof needs terraform plan against both workspaces
    with real backends/credentials, or terraform validate + plan-shape
    argument suffices"
```

## Master plan excerpts (locked)

> **Locked decision 4**: the port-80 HTTP→HTTPS redirect must be a
> separately-flagged opt-in. Enabling a certificate must never implicitly
> change port-80 behavior.

> **Locked decision 7**: RL-412 work defaults to Tier 3; a seam may argue
> Tier 2 if it verifiably changes no live behavior. The reviewer critiques
> any Tier 2 call against this decision.

> **CH-005 (later item)**: enables the redirect in production as a
> human-gated step and removes the transitional rule duplication introduced
> by CH-001.

> **Background / risk register**: the Cloudflare zone fronting these hosts
> currently fetches the origin over plain HTTP. "Enabling an origin-side 301
> HTTP→HTTPS redirect while the CDN fetches the origin over HTTP produces an
> infinite redirect loop for every proxied request."

## Context Pack (complete and exact)

### `infra/modules/alb/main.tf`

- `aws_lb.main` — the ALB; `idle_timeout = 120`, access logs to
  `aws_s3_bucket.alb_logs` (:12-44).
- `aws_lb_listener.http` (port 80) carries two `dynamic "default_action"`
  blocks: one keyed `for_each = var.certificate_arn != "" ? [1] : []`
  containing a 301 redirect to port 443, one keyed
  `for_each = var.certificate_arn == "" ? [1] : []` containing a forward to
  `aws_lb_target_group.web` (:118-149).
- `aws_lb_listener.https` — `count = var.certificate_arn != "" ? 1 : 0`,
  port 443, `certificate_arn = var.certificate_arn`, default forward to
  `aws_lb_target_group.web` (:152-171).
- `locals { listener_arn = var.certificate_arn != "" ? aws_lb_listener.https[0].arn : aws_lb_listener.http.arn }`
  (:174).
- Four `aws_lb_listener_rule` resources, all with
  `listener_arn = local.listener_arn`:
  - `auth_complete_to_web` — priority 90, forward to
    `aws_lb_target_group.web`, path pattern `/auth/complete` (:178-195).
  - `api_routes` — priority 100, forward to `aws_lb_target_group.api`,
    paths `["/api/*", "/health", "/auth/*"]` (:198-214).
  - `analytics_host` — priority 50,
    `count = var.analytics_enabled ? 1 : 0`, forward to
    `aws_lb_target_group.analytics[0]`, host-header condition
    `var.analytics_host` (:217-236).
  - `metabase_host` — priority 60, `count = var.metabase_enabled ? 1 : 0`,
    forward to `aws_lb_target_group.metabase[0]`, host-header condition
    `var.metabase_host`, plus
    `lifecycle { precondition { condition = var.metabase_host != "" ... } }`
    (:239-266). The comment above it (:313-314 in-file numbering of the
    shared comment block) reads: *"Cross-variable `validation` blocks need
    Terraform >= 1.9; this repo pins >= 1.5."*
- `aws_lb_target_group.web` — health check path `/health`, interval 15s,
  deregistration delay 30 (:70-96). `aws_lb_target_group.api`,
  `.analytics[0]`, `.metabase[0]` similar (:99-115).

### Other infra facts

- `infra/versions.tf:2` reads `required_version = ">= 1.7.0"` (no upper
  bound).
- `certificate_arn` is unset in both live workspace tfvars
  (`infra/environments/staging/terraform.tfvars`,
  `infra/environments/prod/terraform.tfvars`); the only occurrence elsewhere
  is a commented sample in `infra/terraform.tfvars.example`.
- Root `infra/main.tf` `module "alb"` block passes
  `certificate_arn = var.certificate_arn` (root default `""`),
  `analytics_enabled`, `analytics_host`, `metabase_enabled`,
  `metabase_host`, subnets/SG ids. It passes nothing else related to
  listeners or redirects.
- No file outside `infra/modules/alb/` references `aws_lb_listener` or
  `aws_lb_listener_rule` addresses. `infra/modules/alb/outputs.tf` outputs
  `alb_dns_name` and `alb_zone_id` only (consumed by the root Cloudflare
  DNS records).
- `infra/modules/vpc/` — subnets/NAT, untouched by RL-412.
- The ALB module has no Cloudflare provider and receives no input
  describing Cloudflare zone state.

### Terraform behavior facts

- Converting a single-instance resource to `for_each` changes its state
  address (e.g. `aws_lb_listener_rule.api_routes` →
  `aws_lb_listener_rule.api_routes["http"]`); Terraform plans a
  destroy/create for the old address unless `moved` blocks map every
  address.
- `listener_arn` on `aws_lb_listener_rule` is a ForceNew attribute: a
  changed value destroys and recreates the rule.
  `lifecycle { create_before_destroy }` changes only the order of the
  destroy and the create, not which listener the surviving rule is attached
  to.
- ALB listener-rule priorities are namespaced per listener; the same
  priority number may exist on two different listeners.
- Cross-variable `validation` blocks (a variable validation expression
  referencing another variable) shipped in Terraform 1.9.
  `lifecycle.precondition` shipped in Terraform 1.2.

### CI / deploy facts

- `.github/workflows/ci.yml:380-387` — infra job: `hashicorp/setup-terraform@v4`
  with `terraform_version: "1.7"`, then
  `terraform init -backend=false && terraform validate` in `infra/`.
- `.github/workflows/deploy-web.yml:303-310` installs the same
  `terraform_version: "1.7"`. `deploy-web.yml:400-451` supplies ~30 `-var`
  values plus Stripe, Temporal, and Cloudflare provider credentials from
  environment secrets, then runs `terraform plan` and `terraform apply`
  consecutively — there is no gap or approval step between them.
- Merging to `main` triggers `deploy-web.yml` against the staging workspace
  automatically; prod runs only on manual dispatch.
- The bare `terraform` on this checkout's PATH is 1.5.7.
- This checkout has a working AWS identity that can reach the S3 state
  backend and the DynamoDB lock table. It does not have the `-var` value
  set or the Stripe/Temporal/Cloudflare provider credentials that
  `deploy-web.yml:400-451` supplies.
- `ci.yml:212-241` — unrelated Rust build/test job (cargo, sccache).
- Precedent: `docs/plans/2026-07-06-analytics-collector.md` seam 0022
  shipped an inert infra-only seam on `terraform validate` plus a
  structural proof table, with remote-state plan checks left as operator
  gates.

## Parameters

- issue: `RL-412`, seam_id: `"0001"`, checklist id: `CH-001`
- tier: provisional 2 per the scope — the planner may keep Tier 2 or raise
  to Tier 3, and must justify the call against locked decision 7 either way
- depends_on: none
- `seam_pr_shape: stacked_pr`; stack on base PR #455: branch from
  `feat/rl412`, PR targets `feat/rl412` (rebase onto `origin/main` if #455
  merges first)
- plan_doc: `docs/plans/2026-07-24-origin-https-hardening.md`

## Rules

1. The variant briefing file provided alongside this task is the ONLY
   authority for writing style and emphasis. Follow
   `template/shared/seam-plan-format.md` for STRUCTURE (sections, front
   matter fields) only.
2. Do NOT read anything under `.worktrees/`, any `.seams/` directory, or
   anything under `tools/bakeoff/` other than this task file and your
   briefing. Those paths contain ground truth, the judging key, and other
   candidates.
3. Do not name or hint at the briefing anywhere in your output.
4. Plan decisions, not mechanics: pin files, symbols, resource addresses,
   flag semantics, guard conditions, invariants, and verification commands.
   Leave exact HCL bodies to the implementer where the decision is already
   pinned.
5. The Context Pack is the sole codebase authority. A plan that cites
   symbols, files, or line numbers not in the pack will be scored down.
6. Output the seam plan file content and nothing else.
