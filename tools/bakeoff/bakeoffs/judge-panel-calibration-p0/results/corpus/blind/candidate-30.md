REQUEST_CHANGES — The submitted plan violates locked default-off behavior, dual-listener rule preservation, supported-tooling, and process contracts.

1. **major** — Anchor: `variables.tf` `http_redirect_enabled` and front-matter `tier_rationale`. CH-001 locks the redirect default to off when both live `certificate_arn` values are empty, but the plan sets `default = true`, so the live render changes and the zero-diff claim is false. Its validation predicate accepts `http_redirect_enabled = true` with no certificate and rejects `false` with no certificate, contrary to the stated certificate guard.

2. **major** — Anchor: Design Decision 1 and `local.listener_arn`. The local still switches all existing rules from port 80 to HTTPS when `certificate_arn` is set, while the locked acceptance requires the HTTP rule set to remain attached and forbids re-parenting. `create_before_destroy` changes replacement ordering but does not prevent the final re-parenting, and the existing rules then coexist with the proposed HTTPS twins on HTTPS.

3. **major** — Anchor: `aws_lb_listener_rule.api_routes_https`. The current API paths include `"/health"`, but the proposed twin uses `"/heath"`; health requests therefore lose the HTTPS API route.

4. **major** — Anchor: the `count` expressions for `analytics_host_https` and `auth_complete_to_web_https`. The current analytics rule is gated by `analytics_enabled` and the current auth rule by `github_oauth_enabled`, but the proposed twins are gated only by the certificate. In production, where analytics is false, the analytics twin can index a nonexistent target group, and the auth twin can create routing when OAuth routing is disabled.

5. **major** — Anchor: the proposed HTTPS twin priorities and their rationale. Rule priorities are per-listener, not global; the current order is host rules 50/60 followed by auth 90 and API 100, while the proposed order puts API at 150 before the host rules and auth at 180. Overlapping host/path requests therefore receive different routing precedence on HTTPS.

6. **major** — Anchor: proposed twin `tags`. Existing rules carry both `Name` and `tempo:route-class`, and operations inventory uses the latter tag filter, but the twins are specified with only a `Name` tag. The new rules would be absent from the documented operations inventory.

7. **major** — Anchor: `No outputs.tf changes`. `listener_rule_arns` promises the ARNs of every listener rule but would omit all four twins, and `active_listener_arn` promises a sole rule-bearing listener despite the planned dual-listener topology.

8. **major** — Anchor: Design Decision 3 and Test Plan toolchain claims. Cross-variable `validation` requires Terraform 1.9, while the repository requires at least 1.7 and CI runs 1.7; the plan's assertion that the feature is available is false. The implementation host's Terraform 1.5.7 also does not satisfy the repository's actual `>= 1.7.0` requirement, not the `>= 1.5` floor claimed by the plan.

9. **major** — Anchor: Discovery Summary, Production Deploy Safety, and Zero-diff proof. The CI infra job has no cloud credentials or backend access and runs only `init -backend=false` and `validate`; the credentialed staging plan occurs after merge immediately before apply, not as a pre-merge gate. The stated pre-merge zero-diff evidence and post-merge deploy-log check are therefore not provided by the recorded process.

10. **major** — Anchor: Test Plan and omitted `infra/modules/alb/tests/defaults.tftest.hcl` changes. The existing test asserts that setting only `certificate_arn` redirects HTTP, while CH-001 locks that certificate presence alone must not enable redirect. The plan neither reconciles that test nor adds coverage for the default-off and explicit-flag matrix.

11. **major** — Anchor: Seam Boundary's docs exclusion and `No outputs.tf changes`. The README, certificate variable description, HTTPS example, rollback guide, and tests README all state that the certificate is the sole redirect switch, but the proposed seam changes that contract and leaves those artifacts unchanged. The rollback instruction to clear the certificate would no longer describe the independent redirect control.

12. **major** — Anchor: `merge_strategy` and `Dependencies`. The stack base is PR #2131 and this is the first GH-3220 seam with no prior seam dependency, but the plan names PR #2231 and requires CH-002 first while also declaring `depends_on: []`. These contradictory stack and ordering claims can target the wrong branch and block a seam on a nonexistent prerequisite.

13. **minor** — Anchor: Discovery Summary `infra/modules/alb/main.tf:83`. The recorded `aws_lb_listener.http` begins at line 38, so the plan's source location is incorrect.

14. **minor** — Anchor: front-matter `expected_files`. The index lists only `infra/modules/alb/main.tf`, although the proposed changes and commit table also modify `infra/modules/alb/variables.tf`.

15. **minor** — Anchor: Deferred Cleanup TODO comment. Process norms require `# TODO @agent:` markers naming the owning CH-NNN, but the specified comment is only `# TODO: remove HTTP-side duplication once the origin redirect is live.`

16. **minor** — Anchor: `## Benefits`. Seam-plan format norms prohibit praise/benefits sections, but the plan includes one and labels the design “most elegant.”
