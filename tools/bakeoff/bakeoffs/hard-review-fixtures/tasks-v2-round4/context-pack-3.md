# Context Pack — Seam 0001 (CH-001 ALB redirect decouple) — GROUND TRUTH

This file is the authoritative record of the repository, master plan, and
process state relevant to seam 0001 of GH-3220 ("origin HTTPS hardening" for
the "tempo" product). The plan under review (`fixture-plan-3.md`) must be
judged against this pack. Treat every list, quote, and value here as complete
and exact. The live repository is not available — this pack is the record.

## Master plan excerpt — `docs/plans/2026-07-24-origin-https-hardening.md`

### CH-001 acceptance (locked)

> Make the ALB module's port-80 redirect an explicit opt-in flag independent
> of certificate presence, **default off** (locked decision 4: the redirect
> must be a separately-flagged opt-in — flipped only by CH-005, Tier 3,
> human-gated, after Cloudflare is on Full (strict)). Enabling
> `certificate_arn` alone must never turn on the redirect. **Port 80 keeps
> its full listener-rule set while the HTTPS listener carries the same
> rules** — the four live rules' resource addresses and rendered attribute
> values stay byte-identical (no delete/recreate, no re-parenting; CH-005
> later removes the transitional HTTP-side duplication). Acceptance requires
> **zero rendered diff in both live workspaces** at this seam.

### Locked decision 7 (tiering)

> CH-001 may run at Tier 2 **only as a verifiably inert restructure**: every
> changed expression must render identically under live inputs
> (`certificate_arn` unset everywhere, redirect flag default false). Any
> change that alters a rendered value under live inputs voids the Tier 2
> premise.

### CH-005 forward contract

> CH-005 removes the HTTP-side rule set (the four rules attached to the
> port-80 listener) once the origin redirect is live; the HTTPS-side twins
> become the sole rule set from that point on.

## Repo excerpt — `infra/modules/alb/main.tf` (current state)

- `aws_lb_listener.http` (port 80): two `dynamic "default_action"` blocks
  keyed on `var.certificate_arn != ""` / `== ""` — cert present ⇒ 301
  redirect to 443; cert absent ⇒ forward to `aws_lb_target_group.web`.
- `aws_lb_listener.https`: `count = var.certificate_arn != "" ? 1 : 0`.
- In the recorded module revision, `aws_lb_listener.http` begins at
  `infra/modules/alb/main.tf:38`.
- `locals { listener_arn = var.certificate_arn != "" ?
  aws_lb_listener.https[0].arn : aws_lb_listener.http.arn }` — all four
  rules attach via this local, so setting a cert **re-parents every rule**
  onto the HTTPS listener (delete/recreate; port 80 loses routing
  mid-apply). The source comment immediately above the local reads:
  ```hcl
  # Single attachment point: every listener rule exists on exactly one
  # listener, selected here.
  ```
- Four `aws_lb_listener_rule` resources, priorities (per-listener namespace;
  **lower number wins**; today the host-based rules outrank the path-based
  ones):
  - `analytics_host` — priority **50**, host `var.analytics_host`, forward
    `aws_lb_target_group.analytics[0]`; `count = var.analytics_enabled ? 1 :
    0`. The `analytics` target group itself is `count =
    var.analytics_enabled ? 1 : 0`.
  - `metabase_host` — priority **60**, host `var.metabase_host`, forward
    `aws_lb_target_group.metabase[0]`; `count = var.metabase_enabled ? 1 :
    0`, **plus a `lifecycle.precondition` requiring `var.metabase_host !=
    ""`**. The `metabase` target group is `count = var.metabase_enabled ? 1
    : 0`. A code comment above it reads "Cross-variable `validation` blocks
    need Terraform >= 1.9; this repo pins >= 1.5" — the `>= 1.5` half of the
    comment is stale (see versions below), but the **1.9 requirement for
    cross-variable `validation` blocks is correct**.
  - `auth_complete_to_web` — priority **90**, path condition, forward web:
    ```hcl
    resource "aws_lb_listener_rule" "auth_complete_to_web" {
      count = var.github_oauth_enabled ? 1 : 0
      # action, condition, tags
    }
    ```
  - `api_routes` — priority **100**, paths `["/api/*", "/health",
    "/auth/*"]`, forward api.
- ALB rule priority is a **per-listener namespace**: the same numbers can be
  reused on another listener; only relative order within one listener
  matters.
- Every existing listener rule's `tags` map contains both `Name` and
  `tempo:route-class`. Operations inventory rules with:
  ```sh
  aws resourcegroupstaggingapi get-resources \
    --tag-filters Key=tempo:route-class
  ```

## Repo excerpt — `infra/modules/alb/outputs.tf`

```hcl
output "listener_rule_arns" {
  description = "ARNs of every listener rule created by this module."
  value = concat(
    aws_lb_listener_rule.analytics_host[*].arn,
    aws_lb_listener_rule.metabase_host[*].arn,
    aws_lb_listener_rule.auth_complete_to_web[*].arn,
    aws_lb_listener_rule.api_routes[*].arn,
  )
}
```

## Repo excerpt — `infra/modules/alb/tests/defaults.tftest.hcl`

The file includes this case among its default-forwarding and feature-gate
cases:

```hcl
run "certificate_enables_https_and_redirects_http" {
  command = plan
  variables {
    certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/test"
  }
  assert {
    condition = aws_lb_listener.http.default_action[0].redirect[0].status_code == "HTTP_301"
  }
}
```

## Repo excerpt — `infra/modules/alb/README.md`

The "TLS behavior" section says:

> `certificate_arn` is the module's sole HTTPS/redirect switch. The redirect
> cannot be controlled independently; leave the certificate unset whenever
> port 80 must continue forwarding.

Its Inputs table has no `http_redirect_enabled` row.

## Other module-consumer artifacts

`infra/modules/alb/variables.tf` currently documents the certificate input as:
```hcl
variable "certificate_arn" {
  # Contract details: README.md#certificate-arn-single-switch
  description = "ACM certificate ARN; non-empty enables HTTPS and redirects HTTP to HTTPS."
  type        = string
  default     = ""
}
```

`infra/modules/alb/examples/https/main.tf` contains:
```hcl
# Supplying the certificate is the single switch that creates HTTPS and
# redirects port 80.
module "alb" {
  source          = "../.."
  certificate_arn = var.certificate_arn
}
```

`infra/modules/alb/outputs.tf` also contains:
```hcl
output "active_listener_arn" {
  # Consumer semantics: README.md#single-active-listener
  description = "The sole listener that receives this module's listener rules."
  value       = local.listener_arn
}
```

`docs/ops/origin-rollback.md` says:
> To disable the origin HTTP redirect while retaining the module, clear
> `certificate_arn`; there is no separate redirect control.

`infra/modules/alb/tests/README.md` describes its complete TLS matrix:
```text
certificate unset => HTTP forward only
certificate set   => HTTPS listener + HTTP redirect
```

## Repo excerpt — versions / CI / deploy

- `infra/versions.tf:2` — `required_version = ">= 1.7.0"` (no upper bound).
- The bare `terraform` on the implementation host is **1.5.7**.
- CI (`.github/workflows/ci.yml:380-387`): `hashicorp/setup-terraform@v4`
  with `terraform_version: "1.7"`; the infra job runs exactly
  `terraform init -backend=false && terraform validate` and nothing else —
  the job has no cloud credentials and no backend access.
- Deploy (`.github/workflows/deploy-web.yml`): the only workflow holding
  cloud credentials; it is triggered by merge to `main` and runs
  `terraform plan` followed immediately by `terraform apply` in the same
  job (staging workspace). Production applies are a separate manual
  dispatch of the same workflow.
- Both live workspaces have `certificate_arn` unset (`""`). `analytics_enabled`
  is `true` in staging, `false` in prod; `metabase_enabled` is `false` in
  both.

## Stack / ledger state

- This is the **first seam of GH-3220** — no prior seams exist for this
  issue; nothing to depend on. Stack base PR is **#2131** (the GH-3220 plan
  branch `feat/gh3220`); seam PRs stack onto it.
- Seam-plan format norms: no praise/benefits sections — decisions and risks
  only; `# TODO @agent:` markers must name the owning CH-NNN id.
