REQUEST_CHANGES — The submission is not a valid seam artifact and contradicts CH-002’s gate, compatibility, authoring, validation, and verification contracts.

1. **blocker — Front-matter block; `template/shared/front-matter.md` and `bin/seams.sh:matter_check_file`.** The file starts with a title and fenced YAML instead of `---` on line 1, and it declares `schema` rather than `artifact: seam_plan`; `seams matter --check` rejects it before lifecycle routing.

2. **blocker — `tier` and `requires_human_approval`; master-plan CH-002 parameters.** CH-002 is Tier 3 with `requires_human_approval: true`, but the submission declares Tier 2 and disables the human gate.

3. **blocker — Design Decision 2; master-plan Compatibility Rule and FR-11.** Rewriting a legacy plan during `seams matter --check` directly violates the required byte-identical, no-migration legacy path; `cmd_matter --check` is a validate-only surface and must not mutate its input.

4. **blocker — Design Decisions 1 and 4; `bin/seams.sh:slot_lint_findings`, `cmd_author`, `matter_check_file`, and `cmd_record`.** The repository already has the complete shared field/table validator wired into authoring, lint, and record-time paths, so the claim that validation is “half-done” and the proposal for a parallel `cmd_plan_lint()` are stale and would duplicate a shipped contract.

5. **major — Required body structure; `template/shared/seam-plan-template.md` and `template/shared/seam-plan-format.md`.** The submission omits the required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and risk-matrix surfaces, leaving scope, gate evidence, symbol-level changes, and observable behavior unspecified.

6. **major — Design Decisions / Files Touched; master-plan FR-2 and `bin/seams.sh:cmd_author`.** No contract is given for `seams plan --commit-slots N`, integer-`N >= 1` validation, front-matter composition, help text, or conditional N-row skeleton generation, so the required authored 3-slot artifact is not implementable from this plan.

7. **major — Design Decision 1 and Error Mapping; master-plan FR-2 and `bin/seams.sh:cmd_record`.** The proposed wiring names only authoring and `matter --check`, omitting record-time enforcement; its `die` mappings also conflict with `matter_check_file`’s multi-file finding accumulation.

8. **major — Verification; `tests/run-all-scenarios.sh`.** `bats tests/plan-lint.bats` names a nonexistent harness and file, while repository CI discovers `tests/seams-*-scenarios.sh`; the proposed test would not run in the shipped suite.

9. **major — Verification; CH-002 acceptance.** The test list does not assert that `seams plan` emits `commit_slots: 3` plus three skeleton rows, does not prove legacy stdout/stderr/exit and file bytes remain unchanged, and omits explicit tests for field-only, table-only, and mismatched-pair rejection.

10. **major — Files Touched / Verification; `AGENTS.md` template pipeline.** The plan omits `template/shared/front-matter.md`, generated `build/pi/agents/*`, `manifest.txt`, and `checksums.txt`, and it does not run `bash tests/seams-install-scenarios.sh`; `git diff --exit-code build/` alone cannot verify the required shipped artifacts.

11. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002.** The split threshold is more than 5 rows, not more than 10, and it is reviewer guidance rather than a CLI limit.

12. **major — `depends_on`, `seam_pr_shape`, and `merge_strategy`; master-plan CH-002 parameters and `template/config/_branching.md`.** CH-002 has no dependency, yet the submission depends on `0001`; it also labels the seam stacked while specifying an independent PR to `main`.
