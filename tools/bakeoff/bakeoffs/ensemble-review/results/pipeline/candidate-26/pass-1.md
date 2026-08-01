REQUEST_CHANGES — The plan violates the locked default-off, zero-diff, and dual-listener contracts and relies on nonexistent pre-merge plan evidence.

1. **blocker — `Proposed Code Changes` / `http_redirect_enabled`, versus CH-001 acceptance and locked decision 7:** The proposed default is `true`, while the locked default is `false`; with `certificate_arn = ""` in both live workspaces, this changes port 80 from forwarding to redirecting even though no HTTPS listener exists. This is a live rendered diff and black-holes traffic, voiding the Tier 2 premise.

2. **blocker — Design Decision 3 and the proposed validation, versus the stated certificate guard:** `var.http_redirect_enabled || var.certificate_arn != ""` accepts redirect-enabled/no-certificate input and rejects the safe redirect-disabled/no-certificate input. The guard enforces the opposite of its documented invariant.

3. **blocker — Design Decision 1 / retained `local.listener_arn`, versus locked CH-001 dual-listener acceptance:** When a certificate is set, the retained local still re-parents all four existing rules to HTTPS; `create_before_destroy` changes replacement order but does not keep them on port 80. The added twins then coexist with the originals on HTTPS while port 80 has no rules, violating the requirement that existing rule addresses and values remain on HTTP and that both listeners carry the rule set.

4. **blocker — `Production Deploy Safety` and `Test Plan` zero-diff proof, versus CI/deploy facts:** PR CI has no credentials or backend and runs only `init -backend=false` plus `validate`; it does not run a staging plan. The first credentialed staging plan runs after merge to `main` and is immediately followed by apply, so the claimed pre-merge safety gate does not exist.

5. **major — Discovery Summary / Design Decision 3, versus the metabase comment and Terraform versions:** Cross-variable validation requires Terraform >= 1.9, not the repository's `>= 1.7.0`; CI pins 1.7, so the proposed validation is unsupported there. The Test Plan also claims host Terraform 1.5.7 satisfies the repository floor, although 1.5.7 is below 1.7.0.

6. **major — Proposed HTTPS twin priorities and API paths, versus the current four-rule contract:** Priorities are per-listener, so the claim that twins need a globally unique 150–180 band is false; that band makes API 150 outrank analytics 160, metabase 170, and auth 180, reversing the existing 50/60/90/100 precedence. `api_routes_https` also spells `/health` as `/heath`, so the HTTPS rules do not preserve routing behavior.

7. **major — Proposed HTTPS twin counts and guards, versus current resource gates:** `analytics_host_https` omits `analytics_enabled`, so certificate-enabled prod would create it while `aws_lb_target_group.analytics` has count zero; `auth_complete_to_web_https` omits `github_oauth_enabled`, so it creates a disabled feature's route. `metabase_host_https` also omits the existing non-empty-host precondition, making the claimed exact copies incomplete.

8. **major — Proposed twin tags, versus the repository's listener-rule tag contract:** The proposed twins specify only `Name` and omit `tempo:route-class`, which every existing rule carries and the operations inventory command uses. The new rules would be absent from that inventory.

9. **major — `No outputs.tf changes`, versus `outputs.tf`'s complete-rule contract:** `listener_rule_arns` promises every listener rule but the proposed plan leaves all four HTTPS twins out of its concat. The stated dual-listener contract also invalidates `active_listener_arn`'s “sole listener” semantics, which the plan does not address.

10. **major — Planned Commits and Test Plan, versus `infra/modules/alb/tests/defaults.tftest.hcl`:** The existing test explicitly asserts that setting `certificate_arn` alone redirects HTTP, the behavior CH-001 must remove; the plan neither changes that test nor runs `terraform test`. Validation alone cannot establish the new input and listener-rule behavior.

11. **major — Seam Boundary documentation deferral, versus the complete consumer artifacts:** `variables.tf` still describes the certificate as enabling redirect, while the module README, HTTPS example, operations rollback guide, and tests README all document the obsolete single-switch contract. Deferring all of these leaves the new public input and rollback semantics contradicted by shipped documentation.

12. **major — `Dependencies`, versus front matter and stack state:** The plan says CH-002 must land first, but this is the first GH-3220 seam, `depends_on` is empty, and no prior seam exists. That requirement also contradicts the submitted stack ordering and the seam's claim to validate while the certificate path remains inert.

13. **major — `merge_strategy`, versus stack/ledger state:** The plan names base PR `#2231`; the authoritative stack base is PR `#2131`. Following the submitted strategy would target the wrong stack base.

14. **minor — `expected_files` and Planned Commits:** Front matter lists only `infra/modules/alb/main.tf`, while the sole planned commit also changes `infra/modules/alb/variables.tf`. The skim index therefore understates even the plan's explicit scope.

15. **minor — Proposed comment and `Benefits`, versus seam-plan format norms:** `# TODO: remove HTTP-side duplication...` lacks the required `# TODO @agent:` form and does not name owner `CH-005`. The standalone Benefits section is also prohibited by the stated plan format.

16. **minor — Proposed Code Changes source anchor, versus the repository excerpt:** The plan locates `aws_lb_listener.http` at `main.tf:83`, but the recorded module revision starts it at line 38. This makes the implementation anchor factually wrong.
