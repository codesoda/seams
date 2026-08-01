REQUEST_CHANGES — The plan violates the locked default-off and zero-diff contract, leaves the listener topology unsafe, and relies on verification that does not exist.

1. **blocker** — **anchor: `variables.tf`, `http_redirect_enabled.default = true`; CH-001 acceptance and locked decision 7** The required default is false, but this default selects the redirect while both live `certificate_arn` values are empty. The seam therefore changes the rendered live listener and is not a Tier 2 inert restructure.

2. **blocker** — **anchor: `variables.tf` validation condition** The condition `var.http_redirect_enabled || var.certificate_arn != ""` accepts the redirect flag when `certificate_arn` is empty, despite the stated guard and error message. It permits a redirect to a nonexistent HTTPS listener.

3. **major** — **anchor: Design Decision 3 and `infra/versions.tf`** The plan claims Terraform `>= 1.7.0` supports the cross-variable validation it proposes, but the repository fact says that feature requires Terraform `>= 1.9`; CI runs Terraform 1.7. The proposed validation cannot pass the configured CI toolchain.

4. **blocker** — **anchor: Design Decision 1 and `local.listener_arn`** Retaining the local leaves the four existing rules attached to HTTPS when a certificate is later set. `create_before_destroy` only orders that replacement; it does not preserve the HTTP attachments, so port 80 loses its rule set and the HTTPS twins duplicate the re-parented rules, violating the no-reparenting acceptance.

5. **major** — **anchor: HTTPS twin rule counts and guards** The `analytics_host_https` twin is gated only by the certificate although the existing rule and target group are gated by `analytics_enabled`; production has analytics disabled, so its `analytics[0]` reference is invalid. The auth twin likewise omits the existing `github_oauth_enabled` gate, and the metabase twin omits the existing nonempty-host precondition.

6. **major** — **anchor: `api_routes_https` condition** The proposed path list contains `/heath`, while the existing and required route is `/health`. The HTTPS twin would not match the health endpoint.

7. **major** — **anchor: HTTPS twin priorities** The plan assigns 150 to the API path rule and 160/170 to the host rules, but the current per-listener order is host priorities 50/60 before path priorities 90/100. Because lower priority wins within each listener, the twin set changes routing precedence; priorities do not need to be globally unique across listeners.

8. **major** — **anchor: HTTPS twin `tags`** Each twin is given only a `Name` tag, while every existing rule carries `Name` and `tempo:route-class`. The operations inventory filters on `tempo:route-class`, so the new rules would be omitted from that inventory.

9. **major** — **anchor: `No outputs.tf changes`** `listener_rule_arns` is defined as the ARNs of every rule created by the module but the plan adds four rules without adding their ARNs. `active_listener_arn` also retains a description claiming a sole rule-bearing listener although the design creates two listener rule sets.

10. **major** — **anchor: Test Plan and `infra/modules/alb/tests/defaults.tftest.hcl`** The existing `certificate_enables_https_and_redirects_http` assertion requires a certificate alone to redirect, which contradicts the locked contract. The plan neither updates this case nor tests the new flag matrix, so its stated verification cannot establish the required behavior.

11. **blocker** — **anchor: Key Points, Production Deploy Safety, and Zero-diff proof** The plan claims CI runs a credentialed staging plan on every PR. CI has no cloud credentials and runs only backendless init and validate; the credentialed staging plan and immediate apply happen after merge, so no pre-merge zero-diff gate exists before auto-apply.

12. **major** — **anchor: Test Plan Terraform version claim** The plan says the implementation host's Terraform 1.5.7 satisfies a `>= 1.5` floor, but the repository requires `>= 1.7.0`. The prescribed init and validate commands cannot be treated as a valid verification run on that host.

13. **major** — **anchor: `merge_strategy`** The plan stacks on PR #2231, but the recorded GH-3220 stack base is PR #2131. The stated branch/PR topology targets the wrong base.

14. **major** — **anchor: `depends_on` versus Dependencies** Front matter declares no dependencies, while the body requires the ACM seam CH-002 first. This is inconsistent with the recorded state that CH-001 is the first GH-3220 seam and has nothing to depend on.

15. **major** — **anchor: `variables.tf` and the listed contract surfaces** The existing certificate description, README TLS section, HTTPS example, rollback procedure, and tests README all still say that a certificate controls the redirect. The plan changes that public behavior while leaving those statements stale and provides no documented follow-up dependency for them.

16. **minor** — **anchor: front matter `expected_files`** The index lists only `infra/modules/alb/main.tf`, although the proposed change and commit table also modify `infra/modules/alb/variables.tf`. The seam metadata does not describe the complete file set.

17. **minor** — **anchor: Deferred Cleanup TODO** The proposed comment is `# TODO: ...`, but repository norms require `# TODO @agent:` markers naming the owning CH-NNN; it also omits CH-005.

18. **minor** — **anchor: Discovery Summary `main.tf:83`** The plan locates the HTTP listener at line 83, while the recorded module revision begins that resource at line 38. The source locator is incorrect.

19. **minor** — **anchor: `## Benefits`** Seam-plan norms prohibit praise/benefits sections, but the plan includes a section describing the design as elegant and pleasingly small.
