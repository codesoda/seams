REQUEST_CHANGES — The plan would break the normative legacy contract, bypass required gates, and duplicates an already-shipped lint path without covering CH-002’s acceptance surface.

1. **blocker — Design Decisions 2 and Risks; master-plan Compatibility rule; `bin/seams.sh:cmd_matter`.** Rewriting a legacy plan during `matter --check` directly violates the required byte-identical, no-migration legacy path; `matter --check` is validate-only and never writes. The proposed normalization also makes the claim that the lint is additive false.

2. **blocker — artifact opening/front-matter block; `template/shared/front-matter.md` and `bin/seams.sh:front_matter_is_closed`.** The file starts with a Markdown heading and puts YAML in a fenced block instead of opening with `---` on line 1, so the CLI sees no front matter and rejects the artifact before review.

3. **blocker — Design Decisions 1 and 4; `bin/seams.sh:cmd_author`, `slot_lint_findings`, and `matter_check_file`.** The repository already implements `--commit-slots`, table skeleton composition, field/table pairing, contiguous-row validation, author-time lint, record-time lint, and `matter --check` lint; `cmd_plan_lint` does not exist. The plan identifies no remaining CH-002 delta and would create a duplicate enforcement path beside the shared `slot_lint_findings` path.

4. **major — front-matter `tier` and `requires_human_approval`; master-plan CH-002 parameters.** CH-002 is fixed at Tier 3 with `requires_human_approval: true`, but the plan declares Tier 2 and disables the human gate.

5. **major — front-matter `depends_on`, `seam_pr_shape`, and `merge_strategy`; master-plan CH-002 parameters.** CH-002 declares no dependency, while this plan depends on `0001`; `stacked_pr` also conflicts with an “Independent to main” merge strategy.

6. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance.** The split threshold is more than 5 rows, not more than 10, and it is reviewer guidance rather than a CLI limit.

7. **major — Goal, Design Decisions 1, Files Touched, and Error Mapping; master-plan FR-1/FR-2.** The plan does not pin the `seams plan --commit-slots N` interface, the unquoted integer-`>=1` contract, or record-time enforcement through `validate_record_artifact`; field/table lint under `matter --check` alone is not the required authoring and record-time contract.

8. **major — Verification; CH-002 acceptance and repository test convention.** The named `tests/plan-lint.bats` suite does not match the required `tests/seams-*-scenarios.sh` harness, and the listed cases omit field-without-table, table-without-field, mismatched count, invalid field values, and byte-for-byte legacy stdout/stderr/exit/file preservation. Saying duplicate and non-contiguous tests “will be added” also leaves their expected diagnostics unspecified.

9. **major — Files Touched and Verification; `AGENTS.md` template workflow.** Changes to shared templates require regenerated `build/` output plus `manifest.txt` and `checksums.txt` from `./install.sh`, committed with the sources, and install-scenario verification; none of those outputs or the install suite is in scope.

10. **major — Files Touched; `template/shared/front-matter.md`.** The plan omits the front-matter contract that must document `commit_slots` as optional static identity, including the explicit-one-slot versus legacy distinction.

11. **major — Error Mapping; `bin/seams.sh:matter_check_file` and `slot_lint_findings`.** Mapping lint failures directly to `die` would terminate `matter --check` instead of returning findings for its per-file `FAIL` aggregation, and it supplies no mappings for malformed, duplicate, or non-contiguous rows.

12. **major — plan body; `template/shared/seam-plan-format.md` and `template/shared/seam-plan-template.md`.** The body omits required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Production Deploy Safety, Test Plan, and Identified Risks sections, so scope, gate evidence, symbols, and risk decisions are not reviewable in the required artifact format.
