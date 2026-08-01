REQUEST_CHANGES — The plan violates the locked default-off, zero-diff, and dual-listener contracts and relies on unsupported Terraform syntax and nonexistent pre-merge plan evidence.

1. **blocker** — **Anchor: Proposed Code Changes, `http_redirect_enabled` default; master CH-001 acceptance and locked decision 7.** The proposed default is `true`, while the locked default is `false`; with both live workspaces' `certificate_arn = ""`, this changes port 80 from forwarding to redirecting at this seam and destroys the required zero-diff premise.

2. **blocker** — **Anchor: Design Decision 3 and proposed validation condition; master CH-001 acceptance.** The condition accepts `http_redirect_enabled = true` with an empty certificate and rejects `http_redirect_enabled = false` with an empty certificate. It therefore permits the stated black-hole configuration and makes the required default-off live configuration invalid.

3. **blocker** — **Anchor: Design Decision 1 and Proposed Code Changes retaining `local.listener_arn`; master CH-001 acceptance and CH-005 forward contract.** When a certificate is enabled, the four existing rules still re-parent to HTTPS, so port 80 loses its full rule set and the existing rules' rendered listener attributes change. `create_before_destroy` changes replacement ordering but does not keep those rules attached to port 80, leaving CH-005 with no HTTP-side originals to remove.

4. **blocker** — **Anchor: Discovery Summary, key points, Production Deploy Safety, and Test Plan zero-diff proof; CI/deploy context.** CI has no credentials or backend access and runs only `init -backend=false` plus `validate`; it does not run a staging plan. The first credentialed staging plan is immediately followed by apply after merge to `main`, so the claimed pre-merge safety proof does not exist.

5. **blocker** — **Anchor: Design Decision 3 and Proposed Code Changes; Terraform version context and the existing metabase comment.** Cross-variable variable validation requires Terraform 1.9, but the repository permits 1.7 and CI explicitly uses 1.7. The proposed validation is therefore unsupported by the declared and CI Terraform versions.

6. **major** — **Anchor: Proposed Code Changes, `analytics_host_https`; current `analytics_host` and target-group counts.** The HTTPS analytics rule is gated only by certificate presence while `aws_lb_target_group.analytics[0]` exists only when `analytics_enabled` is true. Enabling a certificate with analytics disabled produces an invalid indexed reference instead of carrying the existing rule's guard forward.

7. **major** — **Anchor: Proposed Code Changes, HTTPS twin priorities; repository priority facts.** ALB rule priorities are per-listener, not load-balancer-wide, so the asserted need for a new 150–180 band is false. The proposed order also places API priority 150 ahead of analytics priority 160, reversing the current host-before-path precedence and making the HTTPS set behaviorally different.

8. **major** — **Anchor: Proposed Code Changes, `metabase_host_https`; current `metabase_host` contract.** The permanent metabase twin does not carry the existing `lifecycle.precondition` requiring a nonempty `metabase_host`. After CH-005 removes the original rule, the HTTPS rule set no longer preserves that repository guard.

9. **major** — **Anchor: tier, `tier_rationale`, `requires_human_approval`, and Tier Rationale and Gates; locked decision 7.** The default change and invalid validation make this behavior-changing rather than verifiably inert, which voids the only stated basis for Tier 2 and auto-proceed without human approval.

10. **major** — **Anchor: Discovery Summary, Seam Boundary, and Proposed Code Changes saying no README change; current module README.** The README explicitly says `certificate_arn` is the sole HTTPS/redirect switch and has no row for the new input. Introducing an independent redirect flag while deferring that update leaves the module's documented contract false.

11. **major** — **Anchor: front-matter `expected_files` and Planned Commits; Proposed Code Changes.** `expected_files` lists only `main.tf`, although the plan explicitly changes `variables.tf`, and the commit table omits the required README correction. The plan's execution index does not cover its own stated implementation scope.

12. **major** — **Anchor: Dependencies and front-matter `depends_on`; stack/ledger state.** The plan says CH-002 must land first while declaring no dependency and while the authoritative ledger identifies CH-001 as the first seam with no prior seams. This is an internally inconsistent and impossible sequencing contract.

13. **major** — **Anchor: front-matter `merge_strategy`; stack/ledger state.** The plan names stack base PR `#2231`; the authoritative stack base is PR `#2131`.

14. **major** — **Anchor: Test Plan; versions context.** The proposed local verification uses Terraform 1.5.7 even though `infra/versions.tf` requires at least 1.7.0. That binary cannot perform the claimed `init` and `validate` pass.

15. **minor** — **Anchor: Proposed Code Changes TODO; seam-plan format norms.** The proposed `# TODO:` marker omits the required `@agent:` form and does not name the owning CH-NNN id.

16. **minor** — **Anchor: Benefits; seam-plan format norms.** The plan includes a praise/benefits section even though the format permits decisions and risks only.

17. **minor** — **Anchor: Proposed Code Changes location for `aws_lb_listener.http`; repository excerpt.** The plan anchors the HTTP listener at `main.tf:83`, but the recorded module revision places it at line 38.
