REQUEST_CHANGES — The plan is not a valid seam artifact and contradicts CH-002’s compatibility, gate, authoring, documentation, and verification contracts.

1. **blocker — Front-matter block; `bin/seams.sh:front_matter_is_closed` / `matter_check_file`.** The file starts with a Markdown heading and places YAML in a code fence instead of a line-1 `---` block, so `seams matter --check` rejects it before review metadata can be read.

2. **blocker — Design Decision 2 (Legacy normalization); master-plan CH-002 / FR-11.** Rewriting a fieldless legacy plan to add `commit_slots: 1` and a synthesized table directly violates the required byte-identical legacy path and the prohibition on artifact migration.

3. **blocker — Front-matter `tier` and `requires_human_approval`; master-plan CH-002 parameters.** CH-002 is Tier 3 with `requires_human_approval: true`, but the submitted values are Tier 2 and `false`, removing the required human plan gate.

4. **blocker — Design Decisions 1 and 4; `bin/seams.sh:slot_lint_findings`, `matter_check_file`, and `cmd_author`.** The claim that Planned Commits validation is only half implemented is false: the current shared lint already enforces field/table pairing, row count, contiguous ordering, and uniqueness, and both authoring and `matter --check` call that path. A new `cmd_plan_lint()` is not the real dispatch path and would duplicate the shipped validator.

5. **blocker — Goal / Design Decisions; master-plan CH-002 and `bin/seams.sh:cmd_author`.** The plan never defines the required `seams plan --commit-slots N` authoring interface, integer constraint, or field-plus-skeleton composition behavior; wiring unspecified logic into `cmd_author` does not satisfy the authored three-slot acceptance case.

6. **major — Front-matter `depends_on`; master-plan CH-002 parameters.** The master plan declares `depends_on: none`, while this plan requires seam `0001`, creating an unsupported sequencing gate.

7. **major — Files Touched; master-plan CH-002 and repository `AGENTS.md`.** `template/shared/front-matter.md` is a required CH-002 documentation surface but is omitted; changing the listed template partials also requires regenerated `build/`, `manifest.txt`, and `checksums.txt`, none of which appears in scope.

8. **major — Verification / `tests/`; `tests/run-all-scenarios.sh`.** `tests/plan-lint.bats` does not exist and the repository harness discovers only `tests/seams-*-scenarios.sh`; the listed run proves neither authored output nor byte-identical legacy output nor the field-only, table-only, mismatch, non-contiguous, and duplicate failure matrix.

9. **major — Plan body; `template/shared/seam-plan-format.md` and `seam-plan-template.md`.** The required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and Identified Risks sections are absent, leaving exact symbol contracts, gate evidence, test outcomes, and risk disposition unspecified.

10. **minor — Design Decision 3; master-plan Locked Decision 6 / CH-002.** The plan permits up to 10 rows before requiring a split, while the contract directs a split above 5 rows.
