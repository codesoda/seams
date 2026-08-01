REQUEST_CHANGES — The plan violates locked CH-001 behavior, proposes an unsafe listener topology, and relies on unsupported or nonexistent verification.

1. **blocker — `variables.tf` / Tier Rationale (`http_redirect_enabled` default):** The proposed flag defaults to `true`, but CH-001 locks the redirect default to `false`; both live workspaces have `certificate_arn = ""`. This changes the live port-80 listener from forwarding to redirecting, invalidates the Tier 2 inertness claim, and violates the required zero rendered diff.

2. **blocker — Design Decision 1 / `local.listener_arn`:** Retaining the certificate-dependent local makes enabling a certificate replace and re-parent the four existing rules onto HTTPS, while the HTTPS twins are also created on that listener. Port 80 ultimately loses its rules and HTTPS gets duplicate rule sets, contrary to the locked requirement to preserve the four existing rules on HTTP with no delete/recreate or re-parenting.

3. **major — Design Decision 3 / validation guard:** Cross-variable variable validation requires Terraform 1.9, but the repository requires only `>= 1.7.0` and CI runs Terraform 1.7. The proposed guard therefore cannot pass the repository’s declared minimum or CI validation, and the claim that the version constraint makes the feature available is false.

4. **major — Discovery Summary / Production Deploy Safety / Zero-diff proof:** The CI infrastructure job has no cloud credentials or backend access and runs only `terraform init -backend=false` and `terraform validate`; it has no credentialed staging plan on a pull request. The credentialed staging plan runs after merge immediately before apply, so the claimed pre-merge protection does not exist.

5. **major — HTTPS twin declarations:** `analytics_host_https` is gated only by the certificate even though the target group and HTTP rule are gated by `analytics_enabled`, so production’s disabled analytics path can produce an invalid target-group index. `auth_complete_to_web_https` omits the existing `github_oauth_enabled` gate, and `metabase_host_https` omits the existing `metabase_host != ""` lifecycle precondition; the twins therefore are not the same gated rule set.

6. **major — `api_routes_https` declaration:** The proposed path list contains `/heath`, while the existing rule and locked context use `/health`. This makes the HTTPS twin fail to match the health endpoint while claiming to copy the HTTP rule.

7. **major — HTTPS twin priorities:** The existing priorities are host 50/60 followed by auth 90 and API 100, but the proposed HTTPS priorities put API 150 ahead of both host rules. Since lower numbers win within a listener, HTTPS routing changes; the plan also incorrectly claims priorities must be unique across listeners even though the namespace is per listener.

8. **major — Proposed Code Changes / `outputs.tf`:** Adding four listener-rule resources without changing `listener_rule_arns` makes its documented “every listener rule” output omit the twins. The unchanged `active_listener_arn` output also still documents a sole rule-bearing listener, contradicting the required dual-listener topology.

9. **major — HTTPS twin `tags`:** The proposed tag map contains only `Name`, while the context requires listener-rule tag maps to include `tempo:route-class` and operations inventory rules through that tag. The new rules would be absent from that inventory.

10. **major — Test Plan / consumer artifacts:** The existing defaults test asserts that setting only `certificate_arn` redirects HTTP, which conflicts with the locked contract and is not updated or run by this plan. The certificate description, module README, HTTPS example, rollback instructions, and test README all still describe the certificate as the sole redirect switch, while the plan changes none of them.

11. **major — front matter / Dependencies:** The plan names PR `#2231` as the stack base, but the recorded stack base is PR `#2131`. `depends_on: []` also contradicts the Dependencies section’s claim that CH-002 must land first.

12. **minor — plan format / TODO comment:** The plan includes a `Benefits` section even though seam-plan norms allow decisions and risks only. Its proposed TODO lacks the required `@agent:` marker and owning `CH-005` identifier.

13. **minor — `expected_files` / Planned Commits:** The front matter lists only `main.tf` although the proposed implementation and commit table also modify `variables.tf`; the skim index is inconsistent with the stated change set.
