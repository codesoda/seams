REQUEST_CHANGES — The submitted artifact is invalid, contradicts the master-plan contract, and is based on a stale model of the implemented CLI.

1. **blocker — Front-matter block; `template/shared/front-matter.md` and `bin/seams.sh:validate_record_artifact`.** The file starts with a heading and a fenced YAML snippet instead of closed `---` front matter, and it omits `artifact: seam_plan`; `seams matter --check` rejects it before any plan review can be recorded.

2. **blocker — Front matter `tier` / `requires_human_approval`; master-plan CH-002 parameters.** CH-002 is fixed at Tier 3 with `requires_human_approval: true`, but the plan declares Tier 2 and disables human approval, removing a required gate.

3. **blocker — Design Decision 2 “Legacy normalization”; master-plan FR-2/FR-11 compatibility rule.** Rewriting a legacy plan to add a field and synthesized table directly violates the required byte-identical, no-migration legacy path and invokes behavior that legacy plans must bypass.

4. **major — Goal and Design Decisions 1/4; `bin/seams.sh:slot_lint_findings`, `cmd_author`, `matter_check_file`, and `cmd_record`.** The repository already implements slot authoring and shared author/lint/record-time validation through these symbols; the proposed duplicate `cmd_plan_lint()` has no defined delta, and the claim that only one validation direction remains is false.

5. **major — Front matter `depends_on`; master-plan CH-002 parameters.** The plan declares dependency `0001` even though CH-002 explicitly has `depends_on: none`, imposing an unauthorized ordering constraint.

6. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance.** The plan allows up to 10 rows, while the contract requires the reviewer to direct a split above 5 rows; this would approve seams twice the locked cap.

7. **major — Goal, Design Decisions, and Error Mapping; master-plan FR-1/FR-2.** The plan does not pin `seams plan --commit-slots N`, the unquoted integer-`N >= 1` contract, skeleton composition, four non-empty cells, or record-time validation; three pairwise `die` messages do not cover the authoring and structural contract.

8. **major — Files Touched; `template/shared/front-matter.md`, root `AGENTS.md`, and CH-002 acceptance.** The scope omits the required front-matter documentation and the regenerated `build/`, `manifest.txt`, and `checksums.txt` outputs that must accompany edits to shared templates.

9. **major — Verification; repository test layout and CH-002 acceptance.** `tests/plan-lint.bats` does not exist and this repository uses `tests/seams-*-scenarios.sh`; the named command covers only two happy paths and provides no executable checks for byte-identical legacy behavior, either unpaired direction, mismatches, non-contiguous rows, duplicates, or record-time rejection.

10. **major — Verification; root `AGENTS.md` and Definition of Done.** `./install.sh && git diff --exit-code build/` neither runs `tests/seams-install-scenarios.sh` nor checks regenerated `manifest.txt` and `checksums.txt`, so it cannot establish the required shipped-artifact consistency.

11. **major — Body structure; `template/shared/seam-plan-format.md`.** The Tier 3 plan omits the required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes by file/symbol, Test Plan, and risk matrix, leaving scope, gate evidence, and implementation contracts unreviewable.
