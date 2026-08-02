REQUEST_CHANGES — The seam contradicts locked default and listener-topology contracts, omits required contract updates, and relies on verification evidence that does not exist.

1. **blocker** — **Anchor:** `variables.tf` proposed default and front-matter `tier_rationale`; the locked CH-001 acceptance requires `http_redirect_enabled` to default off, while both live workspaces have an unset certificate and the plan sets the default to `true`. **Why it matters:** The submitted change enables the redirect in both live workspaces, so it is not inert and cannot produce the claimed zero rendered diff.

2. **blocker** — **Anchor:** `variables.tf` validation block; `condition = var.http_redirect_enabled || var.certificate_arn != ""` is true when the redirect flag is true and `certificate_arn` is empty. **Why it matters:** The claimed guard accepts the exact configuration it says would black-hole traffic.

3. **blocker** — **Anchor:** Design Decision 1 and the retained `local.listener_arn`; the locked acceptance requires the four existing rules to remain on port 80 with byte-identical addresses and rendered attributes while HTTPS carries twins. **Why it matters:** The local still switches those four rules to HTTPS when a certificate is set, and `create_before_destroy` does not prevent re-parenting; the proposed twins then duplicate those rules on HTTPS instead of preserving the required dual-listener topology.

4. **major** — **Anchor:** HTTPS twin `count` expressions; the existing analytics rule and target group are gated by `analytics_enabled`, and the existing auth rule is gated by `github_oauth_enabled`, but the proposed twins gate those resources only on `certificate_arn`. **Why it matters:** A certificate in production would reference the absent analytics target group and would create an auth route that is disabled on the HTTP side, so the twins do not preserve the existing rule set.

5. **major** — **Anchor:** `api_routes_https` proposed paths; the current rule uses `/health`, while the twin uses `/heath`. **Why it matters:** The HTTPS twin drops the health route and therefore cannot be an equivalent routing copy.

6. **major** — **Anchor:** HTTPS twin `tags`; existing listener rules contain both `Name` and `tempo:route-class`, but the twins specify only a `Name` tag. **Why it matters:** The new rules will be absent from the operations inventory query filtered by `tempo:route-class`.

7. **major** — **Anchor:** `No outputs.tf changes`; `active_listener_arn` is documented as the sole listener receiving rules, and `listener_rule_arns` is documented as every rule while the proposed design creates rules on both listeners. **Why it matters:** Leaving outputs unchanged exposes stale or incomplete consumer contracts and omits the new twin ARNs.

8. **major** — **Anchor:** Test Plan and `infra/modules/alb/tests/defaults.tftest.hcl`; the existing test asserts that setting only `certificate_arn` redirects HTTP, which contradicts the new independent-flag contract. **Why it matters:** The test suite is left asserting the old behavior, while the planned `terraform validate` does not execute that test case or add coverage for the new flag matrix.

9. **major** — **Anchor:** Explicit non-scope for docs and the unchanged consumer artifacts; README still calls `certificate_arn` the sole switch, the certificate variable description and HTTPS example still promise the old coupling, rollback docs still say clearing the certificate is the only control, and the test README still has the old TLS matrix. **Why it matters:** The shipped module contract and operational instructions would contradict the implementation.

10. **major** — **Anchor:** Discovery Summary and Design Decision 3; the plan infers cross-variable variable validation from `required_version >= 1.7.0`, but the context pack records that this feature requires Terraform 1.9 and CI runs Terraform 1.7. **Why it matters:** The proposed validation cannot pass the declared CI toolchain, invalidating the planned validation gate.

11. **major** — **Anchor:** Test Plan claim that host Terraform 1.5.7 satisfies the repository floor; the authoritative version constraint is `>= 1.7.0`. **Why it matters:** The prescribed local `init`/`validate` check is not runnable with the stated host binary.

12. **major** — **Anchor:** Discovery Summary and Zero-diff proof; CI has no cloud credentials and runs only backendless init and validate, while the credentialed staging plan runs after merge and is immediately followed by apply. **Why it matters:** No pre-merge CI staging plan can provide the claimed zero-diff proof or catch a wrong inertness claim before auto-apply.

13. **major** — **Anchor:** Front-matter `merge_strategy`; the context pack identifies stack base PR `#2131`, not `#2231`. **Why it matters:** The seam is directed to the wrong stack base and cannot follow the recorded GH-3220 ledger state.

14. **major** — **Anchor:** Front-matter `depends_on: []` versus `Dependencies`; the plan says CH-002 must land first, while the context identifies this as the first GH-3220 seam with no prior seams or dependency. **Why it matters:** The plan has contradictory sequencing requirements and an inaccurate process dependency.

15. **major** — **Anchor:** Front-matter `expected_files` and Planned Commits; the plan proposes edits to `infra/modules/alb/variables.tf` but lists only `infra/modules/alb/main.tf` in `expected_files`. **Why it matters:** The seam index does not enumerate one of its implementation files, making scope and review completeness inconsistent.

16. **minor** — **Anchor:** `main.tf` twin-priority rationale; the context says ALB rule priorities use a per-listener namespace, not one namespace across the whole load balancer. **Why it matters:** The stated uniqueness constraint is false, so the priority-safety rationale is based on an incorrect repository fact.

17. **minor** — **Anchor:** Deferred Cleanup TODO comment; the process norm requires `# TODO @agent:` markers to name the owning CH-NNN, but the proposed comment is only `# TODO: remove HTTP-side duplication...`. **Why it matters:** The marker cannot be attributed to the required owning checklist seam.
