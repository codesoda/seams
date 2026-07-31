REQUEST_CHANGES — The plan violates CH-002’s compatibility and gate contracts, is not a valid seam-plan artifact, and does not specify the real authoring/lint integration or acceptance coverage.

1. **blocker — Header/YAML block; `template/shared/front-matter.md`, `bin/seams.sh:matter_check_file`.** The metadata is a fenced body block rather than YAML front matter opened by `---` on line 1, and it declares `schema` instead of the required `artifact: seam_plan` while omitting `title`; the submitted artifact therefore fails `seams matter --check` before any plan review can be recorded.

2. **blocker — Front-matter fields `tier`, `requires_human_approval`, and `depends_on`; master-plan CH-002 parameters.** The plan declares Tier 2, no human approval, and dependency `0001`, while CH-002 is fixed at Tier 3, `requires_human_approval: true`, and `depends_on: none`; this removes a required gate and invents ordering the master plan explicitly excludes.

3. **blocker — Design Decision 2 (Legacy normalization); master plan Compatibility rule / FR-11.** Rewriting a legacy plan to add a field and synthesized table directly violates the required unchanged, byte-identical legacy path, including the prohibition on artifact mutation and row parsing; the Risks claim that lint is additive is consequently false.

4. **major — Design Decisions 1 and 4; `bin/seams.sh:cmd_author`, `cmd_matter`, `matter_check_file`, `validate_record_artifact`, and `slot_lint_findings`.** The proposed `cmd_plan_lint()` wire-up does not match the real dispatch: `plan` invokes `cmd_author seam_plan`, while `matter --check` invokes `matter_check_file`, and record-time validation enters through `validate_record_artifact`; placing a function after `cmd_matter` and calling it from the matter dispatch cannot create the claimed shared enforcement path.

5. **major — Design Decision 4; `bin/seams.sh:slot_lint_findings` and `plan_slot_table`.** The claimed baseline is false: the repository already parses Planned Commits and enforces field/table pairing, integer typing, row count, contiguous slot IDs, non-empty cells, and table framing through `slot_lint_findings`; proposing a second lint implementation without reconciling these existing symbols creates divergent validation paths.

6. **major — Goal / Files Touched; master plan FR-2 and `bin/seams.sh:cmd_author`.** The plan never pins the required `seams plan --commit-slots N` authoring contract or the rule that authoring composes both the integer field and an N-row table skeleton, so the 3-slot authoring acceptance case is not implementable from the submitted decisions.

7. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance.** The plan permits up to 10 rows, but the contract requires plans with more than 5 rows to be split; this would approve seams twice the allowed review size.

8. **major — Files Touched / Verification; `template/shared/front-matter.md`, root `AGENTS.md`.** The file list omits the front-matter documentation for the new static field and omits the generated `build/` outputs, `manifest.txt`, and `checksums.txt` that must accompany any shared-template change; `./install.sh && git diff --exit-code build/` neither verifies nor scopes those required shipped artifacts.

9. **major — Verification; `tests/seams-slot-scenarios.sh` and master-plan CH-002 acceptance.** The proposed Bats file does not follow this repository’s scenario-test convention, and the listed checks omit byte-exact legacy stdout/stderr/exit behavior plus explicit failures for field-only, table-only, and mismatched plans; saying duplicate and non-contiguous tests “will be added” supplies neither named outcomes nor a complete verification command.

10. **major — Plan body; `template/shared/seam-plan-format.md`.** Required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and risk-matrix sections are absent; in particular, no exact parser contract, public flag, call sites, or malformed-row diagnostics are pinned for an implementer to execute without making unreviewed design decisions.
