REQUEST_CHANGES — The plan violates the compatibility contract and required gates, targets a nonexistent/stale wire-up, and leaves key authoring and verification requirements unspecified.

1. **blocker — Design Decisions §2 / master-plan Compatibility rule and FR-11:** Rewriting a legacy plan during `seams matter --check` directly violates the requirement that an unchanged fieldless/tableless plan pass byte-identically without mutation or row parsing. `cmd_matter` documents `--check` as validate-only, so the proposed normalization also changes the command's shipped contract.

2. **blocker — opening YAML block / `template/shared/front-matter.md`; `bin/seams.sh:front_matter_is_closed` and `validate_record_artifact`:** The submitted artifact starts with a Markdown heading and a fenced YAML snippet rather than line-1 `---` front matter, and it declares `schema` instead of `artifact: seam_plan`. The CLI will reject it before any lifecycle stage can be derived.

3. **blocker — front-matter `tier`, `requires_human_approval`, and `depends_on` / master-plan CH-002 parameters:** CH-002 is Tier 3, requires human approval, and depends on none, while the plan declares Tier 2, disables human approval, and invents dependency `0001`. This removes the mandated human gate and contradicts the approved carve.

4. **major — Design Decisions §§1,4 and Files Touched / `bin/seams.sh:cmd_author`, `cmd_matter`, `matter_check_file`, `slot_lint_findings`, command dispatch:** Neither `cmd_plan_lint` nor `cmd_plan` exists; dispatch maps `plan` to `cmd_author seam_plan` and `matter` to `cmd_matter`. The repository already shares `slot_lint_findings` across authoring, matter checking, and record-time checks, including field/table pairing and row validation, so the plan's “half-done” premise and proposed wire-up do not match the codebase.

5. **major — Goal and Design Decisions / master-plan FR-2 and `bin/seams.sh:cmd_author`:** The plan never specifies the authoring interface `seams plan --commit-slots N`, its integer validation, or the required N-row skeleton composition. A lint-only contract cannot satisfy the acceptance case that a three-slot plan is authored with both field and table.

6. **major — Design Decisions §3 / master-plan Locked Decision 6 and CH-002:** The plan permits ten rows before requiring a split; the approved review cap is five. It would accept six-to-ten-slot plans that the reviewer contract must reject for reslicing.

7. **major — Verification / CH-002 acceptance and `tests/seams-slot-scenarios.sh`:** The verification names only two happy paths and provides no executable coverage for byte-identical legacy behavior, field-only, table-only, mismatched-count, non-contiguous, or duplicate rows. It also invents a Bats file although this repository's slot and matter scenarios live in the shell scenario harness, so the stated command does not exercise the existing test surface.

8. **major — Files Touched / CH-002 likely-touches list and repository template-generation contract:** The scope omits `template/shared/front-matter.md`, where `commit_slots` static identity must be documented, and omits regenerated `build/`, `manifest.txt`, and `checksums.txt`. Any change to the listed template sources must ship those generated artifacts together.

9. **major — Error Mapping / `bin/seams.sh:matter_check_file` and `slot_lint_findings`:** The proposed `die` calls abort at the first defect, while `matter --check` consumes returned findings, prefixes each with `FAIL`, checks every requested file, and exits once at the end. The error contract therefore cannot be shared safely across authoring, lint, and record-time validation as claimed.

10. **major — body structure / `template/shared/seam-plan-format.md` and `seam-plan-template.md`:** The plan omits mandatory Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and Identified Risks matrix sections. Its file list does not pin the exact public flag, symbols, invariants, or gate rationale required for a Tier 3 implementation plan.

11. **minor — Verification build command / repository install workflow:** `./install.sh && git diff --exit-code build/` reports the intentional generated `build/` changes as failure unless they were already staged, and it says nothing about the required manifest and checksum diffs. As written, it is not a reproducible verification of the generated install artifact set.
