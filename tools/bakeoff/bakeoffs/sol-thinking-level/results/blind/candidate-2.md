REQUEST_CHANGES — The plan is malformed, violates the normative compatibility and approval contracts, and is not grounded in the repository’s existing authoring/lint paths.

1. **blocker — Front-matter block; `bin/seams.sh:front_matter_is_closed` / `matter_check_file`**: The file starts with an H1 and puts YAML in a fenced code block instead of a line-1 `---` block; it also declares `schema` rather than the required `artifact: seam_plan`. `seams matter --check` therefore rejects the plan before any slot-contract review or record can occur.

2. **blocker — Design Decisions 2 and Risks; master-plan Compatibility rule / FR-11**: Rewriting a legacy plan to add `commit_slots: 1` and a synthesized table directly violates the required byte-identical legacy path, which forbids artifact or ledger migration and bypasses row parsing. The claimed additive, low-risk behavior is therefore false.

3. **blocker — Front matter `tier`, `requires_human_approval`; master-plan CH-002 parameters**: CH-002 is fixed at Tier 3 with `requires_human_approval: true`, but the plan declares Tier 2 and disables the human gate. This removes a mandatory pre-implementation approval.

4. **blocker — Design Decisions 1 and 4; `bin/seams.sh:cmd_author`, `slot_lint_findings`, `matter_check_file`; `tests/seams-slot-scenarios.sh`**: The repository already has `seams plan --commit-slots`, table skeleton composition, field/table and row lint, author-time checks, matter checks, record-time checks, and matching slot scenarios. The assertion that table validation is only “half-done” and pairing remains to be added is stale, so the proposed change has no valid current-state baseline.

5. **major — Goal, Design Decisions, and Error Mapping; master-plan FR-1/FR-2**: The plan never specifies the required `seams plan --commit-slots N` interface, unquoted integer `N >= 1` validation, or automatic N-row skeleton composition. Its diagnostics cover only pairing and row count, leaving the authoring half of CH-002 and invalid-count behavior undecided.

6. **major — Design Decision 1 and Files Touched; `bin/seams.sh:cmd_matter`, `matter_check_file`, `cmd_author`, `cmd_record`**: `matter --check` dispatches through `matter_check_file`, while `plan` dispatches directly to `cmd_author seam_plan`; authoring does not pass through the matter command. The proposed `cmd_plan_lint()` wiring neither names the actual matter callsite nor covers FR-2’s record-time validation path, so the promised single enforcement path is not defined.

7. **major — Front matter `depends_on`, `seam_pr_shape`, and `merge_strategy`; master-plan CH-002 parameters**: CH-002 has `depends_on: none`, but the plan requires seam `0001`. It simultaneously declares `stacked_pr` and an independent-to-main merge, leaving the branch/PR contract internally inconsistent.

8. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance**: The plan sets the split threshold above 10 rows. The contract requires the reviewer to direct a split above 5 rows and explicitly says this is guidance rather than a CLI limit.

9. **major — Files Touched; `template/shared/front-matter.md`**: CH-002 requires the static `commit_slots` identity field to be documented in the front-matter contract, but this required source file is absent from the change list. Updating only the format and template leaves the field’s authoritative semantics incomplete.

10. **major — Verification; master-plan CH-002 acceptance and test convention**: `bats tests/plan-lint.bats` names a harness absent from this repository, whose slot coverage lives in `tests/seams-*-scenarios.sh`. The plan specifies no byte-for-byte legacy assertion and no field-only, table-only, or mismatched-pair negative scenarios, so its tests do not prove the acceptance matrix.

11. **major — Files Touched and Verification; repository `AGENTS.md` prompt pipeline contract**: Changes under `template/shared/` require regenerated `build/`, `manifest.txt`, and `checksums.txt` to ship together and require the install scenario to pass. Those outputs are omitted, and `./install.sh && git diff --exit-code build/` checks neither manifest/checksum inclusion nor `bash tests/seams-install-scenarios.sh`.

12. **major — Body structure; `template/shared/seam-plan-format.md` / `seam-plan-template.md`**: The body omits the required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and risk matrix. The generic `tests/` entry also fails the requirement to pin exact changed files and affected symbols.
