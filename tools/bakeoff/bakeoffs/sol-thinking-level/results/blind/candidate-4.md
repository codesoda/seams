REQUEST_CHANGES — The plan is not a valid seam artifact and contradicts the governing tier, compatibility, repository, and verification contracts.

1. **blocker — YAML front matter; `template/shared/front-matter.md` and `bin/seams.sh:matter_check_file`.** The document opens with a fenced YAML block, not `---` front matter, and declares `schema` instead of required `artifact: seam_plan`; `seams matter --check` cannot recognize or route it as a seam plan.

2. **blocker — front-matter `tier` / `requires_human_approval`; master-plan CH-002 parameters.** CH-002 is fixed at Tier 3 with `requires_human_approval: true`, while the plan declares Tier 2 and disables human approval, bypassing a required gate.

3. **blocker — Design Decision 2 “Legacy normalization”; master-plan CH-002 compatibility rule / FR-11.** Rewriting a legacy plan to add a field and table directly violates the required byte-identical, no-migration legacy path and makes the read-only `seams matter --check` mutate its input.

4. **blocker — Discovery/Design Decision 4; `bin/seams.sh:slot_lint_findings`, `cmd_author`, and `matter_check_file`.** The repository already routes slot authoring and `matter --check` through `slot_lint_findings`, including field/table pairing and contiguous-row validation, with coverage in `tests/seams-slot-scenarios.sh`; the plan incorrectly describes pairing as missing and supplies no valid delta from the shipped code.

5. **major — front-matter `depends_on`, `seam_pr_shape`, and `merge_strategy`; master-plan CH-002 parameters.** CH-002 has no dependency, yet the plan depends on `0001`; `stacked_pr` also contradicts `Independent to main`, so the branch/PR route is internally inconsistent.

6. **major — Design Decision 1 / Files Touched; `bin/seams.sh:cmd_author`, `cmd_record`, `matter_check_file`, and `slot_lint_findings`.** The plan never pins the required `seams plan --commit-slots N` interface or record-time validation, and proposes a nonexistent `cmd_plan_lint` wired from `cmd_matter` rather than the shared helper consumed by authoring, lint, and record paths.

7. **major — Design Decision 3 “Table shape”; master-plan Locked Decision 6 and CH-002 acceptance.** The plan permits ten rows before splitting, but the contract requires reviewer-directed splitting above five rows.

8. **major — Files Touched; master-plan CH-002 acceptance and repository `AGENTS.md`.** The scope omits `template/shared/front-matter.md` and the required regenerated `build/`, `manifest.txt`, and `checksums.txt` artifacts, so both the public field contract and shipped installation would remain incomplete.

9. **major — Verification; `tests/` and master-plan CH-002 acceptance.** `tests/plan-lint.bats` does not exist and this repository uses `tests/seams-*-scenarios.sh`; the proposed checks do not prove authored three-slot output, byte-identical legacy stdout/stderr/exit behavior, all three pairing failures, or precise non-contiguous and duplicate-row failures.

10. **major — Verification; repository `AGENTS.md` and master-plan Definition of Done.** `./install.sh && git diff --exit-code build/` ignores `manifest.txt` and `checksums.txt`, fails on an intended unstaged generated delta, and omits the required install and touched scenario suites.

11. **major — Body structure; `template/shared/seam-plan-format.md` and `seam-plan-template.md`.** The plan omits required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and Identified Risks matrix sections, leaving scope, gate evidence, symbol-level changes, and risk disposition unspecified.
