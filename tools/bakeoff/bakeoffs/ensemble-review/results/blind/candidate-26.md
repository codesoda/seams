REQUEST_CHANGES — The plan violates the locked default-off, zero-diff, and dual-listener contracts and relies on nonexistent pre-merge plan evidence and unsupported validation.

1. **blocker — `http_redirect_enabled` proposed variable and CH-001 locked default:** The proposed default is `true`, while locked CH-001 requires default off and the live default must remain HTTP forwarding. With live `certificate_arn = ""`, the new default also fails the proposed validation, making the claimed inert Tier 2 behavior impossible.

2. **blocker — Design Decision 1 / `local.listener_arn` and dual-listener acceptance:** Retaining the conditional local still moves all four existing rules from HTTP to HTTPS when `certificate_arn` is set. The acceptance requires byte-identical existing rule attributes, no re-parenting, and the full rule set on port 80; `create_before_destroy` changes ordering only and does not prevent that re-parenting.

3. **blocker — Design Decision 3 / validation block and Terraform version support:** The plan claims cross-variable `validation` is available under `required_version = ">= 1.7.0"`, but this feature requires Terraform >= 1.9; CI runs Terraform 1.7, so the proposed validation is unsupported. The proposed guard `var.http_redirect_enabled || var.certificate_arn != ""` also enforces the opposite of its documented invariant, accepting redirect-enabled/no-certificate and rejecting the safe redirect-disabled/no-certificate.

4. **blocker — Production Deploy Safety and zero-diff proof versus CI/deploy facts:** The plan claims CI runs a credentialed staging plan on the PR, but CI has no cloud credentials or backend access and only runs `init -backend=false` plus `validate`. The credentialed plan/apply runs after merge in the deploy workflow, so it cannot provide the claimed pre-merge protection.

5. **major — HTTPS twin rules gates and references:** `analytics_host_https` is gated only by `certificate_arn` but indexes `aws_lb_target_group.analytics[0]`; production has `analytics_enabled = false`, creating an invalid reference. `auth_complete_to_web_https` omits the existing `github_oauth_enabled` gate and therefore does not copy the existing rule set. `metabase_host_https` also omits the existing non-empty-host precondition, making the claimed exact copies incomplete.

6. **major — Proposed HTTPS twin priorities and precedence versus current contract:** Priorities are per-listener. The proposed HTTPS priorities 150, 160, 170, and 180 reverse the required ordering: the current host rules have priorities 50 and 60 and outrank path rules at 90 and 100. This reverses the existing precedence and can change requests matching both host and path conditions. Additionally, `api_routes_https` spells `/health` as `/heath`, so HTTPS rules do not preserve routing behavior.

7. **major — `outputs.tf` contract violations:** The plan explicitly makes no output changes, but `listener_rule_arns` is documented as returning every listener rule and omits the four new twins, while `active_listener_arn` is documented as the sole listener receiving rules even though the plan creates rules on both listeners. The stated dual-listener contract invalidates that output's "sole listener" semantics.

8. **major — Test coverage and `tests/defaults.tftest.hcl` versus locked requirement:** The existing certificate case asserts that setting `certificate_arn` redirects HTTP, directly contradicting the locked requirement that certificate presence alone never enables redirect. The plan neither updates this test nor adds coverage for the default-off flag, its guard, twin gates, or dual-listener placement. Validation alone cannot establish the new input and listener-rule behavior.

9. **major — Test Plan Terraform version and deployment safety:** The plan says the host's Terraform 1.5.7 satisfies the repository requirement, but `infra/versions.tf` requires `>= 1.7.0`. The stated local validation procedure is therefore not executable against the repository's declared version contract.

10. **major — Documentation deferral and consumer artifacts:** `variables.tf` still describes the certificate as enabling redirect. The module README, HTTPS example, operations rollback guide, and tests README all document the obsolete single-switch contract. Deferring all of these leaves the new public input and rollback semantics contradicted by shipped documentation.

11. **major — Twin tags and operations inventory contract:** The plan assigns twins only a `Name` tag, while every existing listener rule carries both `Name` and `tempo:route-class` and the operations inventory command depends on the latter. The new rules would be absent from that inventory.

12. **major — Dependencies front matter versus Dependencies section and merge strategy:** The front matter says `depends_on: []` but the Dependencies section requires CH-002 first; the context records this as the first GH-3220 seam with no prior dependencies. The plan also targets merge base PR #2231, while the authoritative stack base is PR #2131, contradicting both the submitted stack ordering and the seam's claim to validate independently.

13. **minor — `expected_files` front matter and Planned Commits:** It lists only `infra/modules/alb/main.tf`, although the proposed code changes also modify `infra/modules/alb/variables.tf`. The plan's skim metadata is inconsistent with its own committed file set.

14. **minor — Format and comment conventions:** The artifact contains a `## Benefits` section, which is prohibited by stated seam-plan format norms. The TODO is `# TODO: remove HTTP-side duplication...` and lacks the required `# TODO @agent:` marker form and does not name owner `CH-005`.

15. **minor — Proposed Code Changes source anchor versus repository excerpt:** The plan locates `aws_lb_listener.http` at `main.tf:83`, but the recorded module revision starts it at line 38. This makes the implementation anchor factually wrong.
