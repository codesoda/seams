REQUEST_CHANGES — The submitted artifact is not a valid seam plan and contradicts the slot contract, required gates, repository wiring, and acceptance tests.

1. **blocker — Front matter; `template/shared/front-matter.md`, `bin/seams.sh:matter_check_file`.** The file starts with a Markdown heading and fenced YAML instead of a line-1 `---` block, and it declares `schema` rather than `artifact: seam_plan`; `seams matter --check` rejects it before lifecycle routing.

2. **blocker — Front-matter `tier` and `requires_human_approval`; master-plan CH-002 parameters.** CH-002 is Tier 3 with `requires_human_approval: true`, while the plan declares Tier 2 and false, removing the mandatory human plan and report gates.

3. **blocker — Design Decision 2 (Legacy normalization); master-plan compatibility rule/FR-11 and `bin/seams.sh:cmd_matter`.** Rewriting legacy plans to add a field and synthesized table directly violates the required byte-identical, no-field/no-table legacy path; `matter --check` is validate-only and must not mutate artifacts.

4. **major — Discovery/Design Decisions 1 and 4; `bin/seams.sh:cmd_author`, `slot_lint_findings`, `matter_check_file`, and top-level dispatch.** The claim that table validation is only “half-done” is false: the repository already composes `commit_slots` tables and validates field/table pairing, row count, contiguous IDs, duplicates, and cells through the shared slot lint. `seams plan` dispatches to `cmd_author seam_plan`, while `matter --check` routes through `cmd_matter` to `matter_check_file`; the proposed `cmd_plan_lint()` wire-up does not describe the real call path or a coherent remaining delta.

5. **major — Goal, Design Decisions, and Files Touched; master-plan FR-2.** The plan never defines the `seams plan --commit-slots N` authoring contract or how a three-slot invocation emits both the integer front-matter field and table skeleton, so the authorability half of CH-002 is unstated.

6. **major — Verification; CH-002 acceptance and `tests/seams-slot-scenarios.sh`.** The listed tests omit the byte-identical legacy assertion and explicit field-only, table-only, and mismatched-pair failures; the three-slot case also does not assert creation through `seams plan`. `bats tests/plan-lint.bats` names a nonexistent harness and conflicts with the repository’s required `tests/seams-*-scenarios.sh` convention.

7. **major — Files Touched and Verification; root `AGENTS.md` and master-plan Definition of Done.** Changes to shared templates require regenerated `build/` outputs plus `manifest.txt` and `checksums.txt`, but none are in scope. `./install.sh && git diff --exit-code build/` neither checks those generated indexes nor runs the required `bash tests/seams-install-scenarios.sh`.

8. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance.** The plan sets the split threshold above 10 rows, but the contract is more than 5 rows, and that threshold is reviewer guidance rather than a CLI lint limit.

9. **major — Front-matter `depends_on`; master-plan CH-002 parameters.** The plan adds a dependency on seam `0001` even though CH-002 declares `depends_on: none`, unnecessarily blocking an independent seam.

10. **major — Files Touched; `template/shared/front-matter.md`.** The plan omits the source contract that must define `commit_slots` as optional static seam-plan identity, including integer semantics and the legacy absent-field case.

11. **major — Body structure; `template/shared/seam-plan-format.md` and `template/shared/seam-plan-template.md`.** Required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Production Deploy Safety, Test Plan, and risk-matrix sections are absent; the file therefore does not pin the Tier 3 gate impact, exact symbol-level changes, or deploy safety.

12. **major — Error Mapping and Verification; master-plan FR-1/CH-002.** The contract covers only three pairing diagnostics and leaves invalid/non-positive `commit_slots`, malformed four-column rows, non-contiguous IDs, and duplicate IDs without pinned outcomes or complete executable verification coverage.
