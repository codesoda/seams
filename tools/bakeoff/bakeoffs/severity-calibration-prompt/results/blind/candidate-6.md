REQUEST_CHANGES — The plan is not a valid seam artifact and contradicts CH-002’s compatibility, tier, slot-cap, documentation, and verification contracts.

1. **blocker — YAML block; `template/shared/seam-plan-format.md` / `bin/seams.sh:matter_check_file`.** The document starts with a heading and puts YAML in a fenced code block instead of `---` front matter, so `seams matter --check` rejects it before reviewing any proposed contract.

2. **blocker — Design Decisions 2 and Risks; master-plan Compatibility rule / FR-11.** Rewriting legacy plans to add `commit_slots: 1` and a synthesized table directly violates the required unchanged-file and byte-identical legacy behavior; the claim that the lint is additive is therefore false.

3. **blocker — `tier` and `requires_human_approval` front-matter fields; master-plan CH-002 parameters.** CH-002 is Tier 3 with human approval required, but the plan declares Tier 2 and disables human approval, removing a mandated gate.

4. **blocker — Design Decisions 1 and 4; `bin/seams.sh:cmd_author`, `matter_check_file`, and `slot_lint_findings`.** The current tree has no `cmd_plan_lint`; `plan` dispatches to `cmd_author seam_plan`, `matter --check` validates through `matter_check_file`, and `slot_lint_findings` already enforces field/table pairing, row count, four cells, and ordered unique `c1..cN` rows. The claimed “half-done” baseline and proposed duplicate lint path do not match the code being changed.

5. **blocker — Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance.** The plan sets the split threshold above 10 rows, while the contract requires reviewer-directed splitting above 5 rows and explicitly says this is not a CLI limit.

6. **blocker — Verification; master-plan CH-002 acceptance / FR-1, FR-2, and FR-11.** The verification plan does not test byte-identical legacy output, authored `--commit-slots 3` field/table composition, field-without-table, table-without-field, mismatched pairs, or invalid slot counts/types. Those are explicit acceptance cases, not optional implementation detail.

7. **blocker — Files Touched; `template/shared/front-matter.md`.** CH-002 explicitly requires the front-matter contract to document optional static `commit_slots`, but this required template is absent from the change list.

8. **major — Error Mapping; `bin/seams.sh:matter_check_file` and `cmd_matter`.** The proposed unconditional `die` mappings conflict with `matter --check`’s per-file, aggregated `FAIL` reporting and would abort rather than preserve that command’s validation behavior.

9. **major — `depends_on` front-matter field; master-plan CH-002 parameters.** The plan declares dependency on seam `0001`, while CH-002 is specified with no dependency, imposing an unsupported sequencing gate.

10. **major — Files Touched and Verification; repository `AGENTS.md` and master-plan Definition of Done.** Changes under `template/shared/` require regenerated `build/`, `manifest.txt`, and `checksums.txt`, plus the install scenario, but none of those outputs appears in Files Touched and `bash tests/seams-install-scenarios.sh` is absent from verification. `git diff --exit-code build/` also does not verify manifest or checksum synchronization.

11. **major — Verification; `tests/`.** `tests/plan-lint.bats` does not exist, Bats is not used by the repository test suite, and the existing slot contract harness is `tests/seams-slot-scenarios.sh`; the only named test command is therefore not grounded in the project’s executable test structure.

12. **major — Document structure; `template/shared/seam-plan-format.md`.** The required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and Identified Risks matrix are absent, leaving no valid tier evidence, exact symbol-level change contract, boundary, or risk decisions for implementation review.
