REQUEST_CHANGES — The submitted artifact is invalid, contradicts CH-002’s compatibility and gate contracts, and does not define a grounded implementation or verification path.

1. **blocker — Whole plan; `bin/seams.sh:cmd_author`, `slot_lint_findings`, and `matter_check_file`**: The discovery baseline is stale: the current tree already authors `--commit-slots`, composes the table, and shares slot lint across authoring, `matter --check`, and record-time checks; `template/shared/seam-plan-format.md`, `template/shared/front-matter.md`, and `tests/seams-slot-scenarios.sh` already carry the same contract. The plan identifies no remaining delta for CH-002, so its proposed work cannot be implemented as submitted.

2. **blocker — Front matter; `template/shared/front-matter.md` and `bin/seams.sh:matter_check_file`**: The file starts with a heading and a fenced YAML example instead of a line-1 `---` front-matter block, and it declares `schema` rather than the required `artifact: seam_plan` identity. `seams matter --check` rejects the submitted artifact before any plan review can be recorded.

3. **blocker — Design Decisions 2 and Risks; master plan FR-11 / CH-002 compatibility rule**: Rewriting a legacy plan to add `commit_slots: 1` and a synthesized table directly violates the requirement that an unchanged legacy plan remain byte-identical with identical outputs and no migration. The claimed “additive” risk characterization is false because the proposed check mutates every legacy plan on first contact.

4. **blocker — Front matter `tier`, `requires_human_approval`, and `depends_on`; master-plan CH-002 parameters**: CH-002 is fixed at Tier 3 with human approval and no dependency, but the plan declares Tier 2, disables human approval, and adds dependency `0001`. This removes a required gate and invents sequencing the master plan explicitly does not require.

5. **major — Goal, Design Decision 1, and Verification; master plan FR-2 / CH-002 acceptance**: The plan never pins the `seams plan --commit-slots N` authoring contract or verifies that invoking it for `N=3` writes an integer field and a three-row skeleton. Testing only that an already-formed three-slot artifact passes lint does not satisfy the authoring acceptance criterion.

6. **major — Design Decision 1 and Files Touched; `bin/seams.sh:cmd_record` / `validate_record_artifact`**: The proposed shared path covers only `cmd_author` and `matter --check`, while FR-2 also requires record-time validation. No record entry point or invariant is specified, allowing malformed declared plans to bypass lint when lifecycle records are written.

7. **major — Table Shape and Error Mapping; master plan FR-1**: The validation contract omits that `commit_slots` must be an unquoted integer greater than or equal to one and that every row has four non-empty cells. Its three mapped errors cover only field/table pairing and row count, leaving required type, range, ordering, duplicate, and row-shape diagnostics undefined.

8. **major — Design Decision 1 and Error Mapping; `bin/seams.sh:cmd_matter` / `matter_check_file`**: `cmd_plan_lint` does not exist, and the real `matter --check` route is `cmd_matter` → `matter_check_file`, which accumulates per-file findings rather than calling `die`. The plan does not define how its fatal error mapping preserves that dispatch’s multi-file output and exit behavior or how it shares one findings-producing validator with authoring.

9. **major — Verification; `tests/run-all-scenarios.sh` and `tests/seams-*-scenarios.sh`**: The repository uses shell scenario suites, not Bats, and no `tests/plan-lint.bats` harness exists. The proposed checks also omit byte-for-byte legacy stdout/stderr/exit assertions and executable failures for field-only, table-only, mismatched, non-contiguous, and duplicate cases, so the stated acceptance surface is not covered.

10. **major — Files Touched and Verification; `template/shared/front-matter.md` and root `AGENTS.md`**: The plan omits the required front-matter documentation for `commit_slots` and does not account for regenerated `build/`, `manifest.txt`, or `checksums.txt`. `./install.sh && git diff --exit-code build/` neither names the required generated artifacts nor runs the mandatory install scenario suite.

11. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002**: The plan permits up to ten slots, while the normative review rule is that more than five rows requires splitting the seam. This would document and review the wrong size boundary.

12. **major — Whole body; `template/shared/seam-plan-format.md`**: Required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and risk-matrix sections are absent. The substitute sections do not provide the exact changed symbols, gate rationale, scoped non-goals, or checkable risk decisions required for an implementation plan.

13. **minor — Front matter `seam_pr_shape` and `merge_strategy`; `template/shared/seam-plan-format.md`**: `stacked_pr` conflicts with `Independent to main`, because a stacked PR targets its parent branch while an independent PR targets `main`. The submitted branch topology is internally inconsistent.
