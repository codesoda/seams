REQUEST_CHANGES — The plan violates the compatibility and approval contracts and is not grounded in the repository’s authoring, lint, test, or generated-artifact paths.

1. **blocker — Design Decision 2 and Risks; master-plan Compatibility rule/FR-11; `bin/seams.sh:cmd_matter` and `matter_check_file`.** Rewriting a legacy plan to add a field and table directly violates the required unchanged file and byte-identical exit/stdout/stderr behavior; `matter --check` is explicitly validate-only and never writes.

2. **blocker — Front-matter `tier`, `requires_human_approval`, and `depends_on`; master-plan CH-002 parameters.** CH-002 is Tier 3 with human approval and no dependency, while the plan declares Tier 2, disables human approval, and invents dependency `0001`, bypassing the required gate and imposing unsupported ordering.

3. **major — Design Decisions 1 and 4; `bin/seams.sh:cmd_author`, `cmd_matter`, `matter_check_file`, and `slot_lint_findings`.** The repository has no `cmd_plan_lint`; `plan` dispatches to `cmd_author seam_plan`, and the shared `slot_lint_findings` path already enforces field/table pairing, counts, ordered contiguous IDs, duplicates, and cell shape for authoring and `matter --check`. The claim that table validation is merely “half-done” is false, so the proposed helper duplicates shipped behavior instead of identifying a valid delta.

4. **major — Goal, Design Decisions, and Files Touched; master-plan FR-2 and `bin/seams.sh:cmd_author`.** The plan never pins the public `seams plan --commit-slots N` contract or the required composition of an integer front-matter field plus an N-row skeleton. Adding lint alone cannot satisfy the authored three-slot acceptance case.

5. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002.** The plan sets the split threshold above 10 rows, but the normative reviewer threshold is above 5 rows and is explicitly not a CLI limit.

6. **major — Files Touched and Verification; `template/shared/front-matter.md` and root `AGENTS.md`.** The file list omits the front-matter contract for the new static field and omits the regenerated `build/`, `manifest.txt`, and `checksums.txt` artifacts required with template changes. `./install.sh && git diff --exit-code build/` is the wrong success check because regeneration is expected to produce committed build changes, and the required install scenario is not run.

7. **major — Verification; master-plan CH-002 acceptance and `tests/seams-slot-scenarios.sh`.** `bats tests/plan-lint.bats` introduces an undeclared harness outside the repository’s shell scenario suite, and the listed cases do not prove authored three-slot output, unchanged legacy bytes/outputs, field-only, table-only, mismatch, non-contiguous, or duplicate failures. Saying negatives “will be added” does not pin executable cases or expected outcomes.

8. **major — Error Mapping and Design Decision 3; master-plan FR-1.** The plan defines no validation or diagnostics for an unquoted integer `commit_slots >= 1`, malformed headers, missing required cells, non-contiguous IDs, or duplicate IDs. The three pairing/count errors are not the complete lint contract.

9. **major — Body structure; `template/shared/seam-plan-format.md` Required Sections.** The submitted Tier 3 plan omits the required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and risk matrix, leaving its scope, gate rationale, symbol-level changes, and acceptance evidence unreviewable.

10. **minor — Opening YAML block; `template/shared/front-matter.md`, `bin/seams.sh:front_matter_is_closed`, and `matter_check_file`.** The document starts with a Markdown heading and a fenced `schema:` block instead of line-1 `---` front matter with `artifact: seam_plan`, so the artifact fails `seams matter --check` before slot lint runs.
