REQUEST_CHANGES — The plan is not a valid seam artifact and contradicts the governing tier, compatibility, slot-cap, code-routing, documentation, and test contracts.

1. **blocker — Opening title/YAML block; `template/shared/front-matter.md`, `bin/seams.sh:front_matter_is_closed` / `matter_check_file`:** The file starts with an H1 and puts YAML in a fenced code block instead of a line-1 `---` front-matter block; even if delimiters were added, it has no required `artifact: seam_plan` or front-matter `title`. `seams matter --check` rejects it before its plan content can enter review.

2. **blocker — Front matter `tier`, `requires_human_approval`, and `depends_on`; master-plan CH-002 parameters:** CH-002 is Tier 3, requires human approval, and depends on none, while the submission declares Tier 2, disables human approval, and depends on `0001`. This removes a mandatory gate and invents an ordering constraint.

3. **blocker — Design Decision 2 and Risks; master-plan FR-1/FR-2/FR-11 compatibility rule, `bin/seams.sh:matter_check_file`:** Rewriting a legacy plan to add `commit_slots: 1` and a synthesized table directly violates the required byte-identical, no-migration legacy path and the command's validate-only, never-writes contract. The proposed normalization would change the artifact bytes and make the claimed additive compatibility false.

4. **major — Design Decisions 1 and 4; `bin/seams.sh:cmd_author`, `cmd_matter`, `matter_check_file`, `slot_lint_findings`, and final dispatch:** `cmd_plan_lint()` and `cmd_plan()` do not exist; `plan` dispatches to `cmd_author seam_plan`, while `matter --check` reaches `matter_check_file`, and the repository's shared validator is `slot_lint_findings`. The proposed call from the matter dispatch does not establish the claimed shared authoring/record/check path and is stale against the actual implementation surface.

5. **major — Goal, Design Decisions, and Verification; master-plan CH-002/FR-2, `bin/seams.sh:cmd_author`:** The plan never defines the `seams plan --commit-slots N` authoring flag or requires a test that invokes it and asserts both `commit_slots: 3` and the generated three-row skeleton. Pairing lint alone does not satisfy the authorable-contract acceptance criterion.

6. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002:** The submission permits up to 10 rows, but the governing review cap is 5 and CH-002 requires the docs to say `>5 rows = split`. This would publish the wrong sizing contract.

7. **major — Files Touched; master-plan CH-002 and repository `AGENTS.md`:** `template/shared/front-matter.md` is omitted even though it owns the static `commit_slots` field contract, and the generated `build/`, `manifest.txt`, and `checksums.txt` outputs required after template changes are also absent. The submitted file set cannot ship the required documentation and install artifact coherently.

8. **major — Verification; master-plan CH-002 acceptance:** The listed scenarios do not cover unchanged legacy output, field-without-table, table-without-field, or field/table row-count mismatch failures; the Error Mapping section is not executable coverage. These are explicit acceptance cases, not optional follow-ups.

9. **major — Files Touched and Verification; repository `tests/`:** `tests/plan-lint.bats` does not exist and this repository uses shell scenario suites, including `tests/seams-slot-scenarios.sh`, rather than Bats. The only named behavior-test command is therefore non-runnable, and the plan also omits the required `bash tests/seams-install-scenarios.sh` check for template changes.

10. **major — Entire body; `template/shared/seam-plan-format.md` and `seam-plan-template.md`:** Required review surfaces are absent: Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes with exact symbols, Production Deploy Safety, Test Plan, and the risk matrix. The remaining Goal/Files/Verification prose does not pin the Tier 3 blast radius, non-scope, parser contract, or implementation boundaries required for approval.

11. **major — Error Mapping; `bin/seams.sh:matter_check_file` / `slot_lint_findings`:** The plan specifies direct `die` calls for only three pair errors, while `matter --check` aggregates `FAIL` findings and the contract also requires invalid counts, malformed rows, non-contiguous IDs, and duplicates to be diagnosed. A terminating three-case mapper cannot preserve the existing multi-file lint surface or cover the declared validation rules.

12. **minor — Risks; Design Decision 2 and master-plan Tier 3 classification:** Calling the change “Low” and “additive” is internally inconsistent with a first-contact artifact rewrite and with the mandatory Tier 3 classification. The risk statement conceals the compatibility blast radius created by the plan's own normalization decision.
