REQUEST_CHANGES — The plan is not a valid Tier 3 seam plan and contradicts the slot contract’s compatibility, size, integration, and verification requirements.

1. **blocker** — **Anchor:** Front-matter block; `template/shared/front-matter.md`. The file starts with a heading and a fenced YAML snippet instead of a line-1 `---` block, and it declares `schema` rather than the required `artifact: seam_plan`; `seams matter --check` rejects it before lifecycle routing.

2. **blocker** — **Anchor:** Front matter `tier` / `requires_human_approval`; master-plan CH-002 parameters. CH-002 is Tier 3 with `requires_human_approval: true`, but the plan declares Tier 2 and disables human approval, removing a required pre-implementation gate.

3. **blocker** — **Anchor:** Design Decisions 2 and Risks; master-plan Compatibility Rule, FR-11, and `bin/seams.sh:matter_check_file`. Rewriting a legacy plan to add `commit_slots: 1` and a table directly violates the required byte-identical legacy path and the existing validate-only, never-writing `matter --check` contract.

4. **major** — **Anchor:** Design Decisions 1 and 4; `bin/seams.sh:cmd_author`, `matter_check_file`, `slot_lint_findings`, and `cmd_record`. The repository has no separate `matter --check` dispatch or partial table validator matching the plan’s description: authoring, lint, and record-time enforcement already route through the complete `slot_lint_findings` contract, so the proposed `cmd_plan_lint()` work is based on stale code discovery and duplicates the shipped path.

5. **major** — **Anchor:** Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance. The plan permits up to 10 rows, while the contract requires reviewer-directed splitting above 5 rows and explicitly says this is not a CLI limit.

6. **major** — **Anchor:** Verification; CH-002 acceptance; `tests/seams-slot-scenarios.sh` and `tests/seams-author-scenarios.sh`. The proposed happy paths and unspecified ID negatives omit the required byte-identical legacy assertion plus field-only, table-only, and count-mismatch failures; `tests/plan-lint.bats` also invents a Bats harness in a repository whose relevant tests are shell scenario suites.

7. **major** — **Anchor:** Files Touched and Verification; `AGENTS.md`, `template/shared/front-matter.md`, and `tests/seams-install-scenarios.sh`. The scope omits the front-matter contract and the required regenerated `build/`, `manifest.txt`, and `checksums.txt` outputs, while `git diff --exit-code build/` neither verifies the manifest/checksum outputs nor runs the mandatory install scenario suite.

8. **major** — **Anchor:** Front matter `depends_on`; master-plan CH-002 parameters. The plan introduces a dependency on seam `0001` even though CH-002 is explicitly dependency-free, unnecessarily changing the approved execution order.

9. **major** — **Anchor:** Plan body; `template/shared/seam-plan-format.md`. The submission omits required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and risk-matrix sections, leaving the Tier 3 boundary, exact symbol contracts, and gate evidence unreviewable.
