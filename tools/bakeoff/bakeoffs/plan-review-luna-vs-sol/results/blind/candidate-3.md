REQUEST_CHANGES — The plan is not a valid seam artifact, contradicts the master contract, and is stale against the repository’s existing slot implementation.

1. **blocker — Artifact preamble; `template/shared/front-matter.md` and `bin/seams.sh:matter_check_file`.** The file starts with an H1 and a fenced YAML block instead of a line-1 `---` front-matter block; `seams matter --check` fails it before any plan review can be recorded.

2. **blocker — Discovery/Design Decisions 1 and 4; `bin/seams.sh:cmd_author`, `slot_lint_findings`, `matter_check_file`, and `cmd_record`.** The claimed “half-done” baseline is false: the repository already authors `commit_slots`, composes tables, enforces both pairing directions and row shape through the shared `slot_lint_findings` path, and has scenario coverage in `tests/seams-slot-scenarios.sh`. The proposed `cmd_plan_lint()` would duplicate an already-shipped contract rather than implement the stated seam.

3. **blocker — Front-matter fields `tier`, `requires_human_approval`, and `depends_on`; master-plan CH-002 parameters.** CH-002 is Tier 3, requires human approval, and has no dependency, while the plan declares Tier 2, disables human approval, and invents dependency `0001`; this bypasses the required gate and changes ordering.

4. **blocker — Design Decision 2; master-plan Compatibility Rule, FR-11, and `tests/seams-slot-scenarios.sh:scenario_legacy_and_non_plan`.** Rewriting a legacy plan to add a field and synthesized table directly violates the normative requirement that the artifact bytes, outputs, stages, and records remain unchanged and that row parsing be bypassed. It also contradicts `matter --check` being validate-only.

5. **major — Goal/Design Decisions; master-plan FR-2 and `bin/seams.sh:cmd_author`.** The plan never specifies the `seams plan --commit-slots N` authoring interface or skeleton-composition behavior; its happy path only proves that a preconstructed three-slot artifact passes lint, not that `seams plan` authors the required field and table.

6. **major — Design Decision 1 and Files Touched; `bin/seams.sh:cmd_record`/`validate_record_artifact`.** The proposed wire-up names only authoring and `matter --check`, omitting FR-2’s record-time rejection path, so a hand-authored invalid plan could reach lifecycle mutation without the planned enforcement. The listed `die` mappings also do not match `matter_check_file`’s finding-collection path.

7. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance.** The plan permits up to 10 rows, but the contract says more than 5 rows requires a reviewer-directed split and explicitly says this is not a CLI limit.

8. **major — Verification; `tests/`.** `bats tests/plan-lint.bats` names a nonexistent file and a test framework not used by this repository; slot behavior is exercised by `tests/seams-slot-scenarios.sh`. The plan also gives no executable acceptance check for byte-identical legacy behavior or for field-only, table-only, mismatch, duplicate, and non-contiguous failures.

9. **major — Files Touched/Verification; `template/shared/front-matter.md` and root `AGENTS.md`.** The file list omits the required static-field documentation and the generated `build/`, `manifest.txt`, and `checksums.txt` outputs that must accompany template changes. `./install.sh && git diff --exit-code build/` would reject the intended generated diff rather than verify that all shipped artifacts are committed and synchronized.

10. **major — Body structure; `template/shared/seam-plan-format.md`.** The plan omits required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Production Deploy Safety, Test Plan, and risk-matrix sections. Consequently it contains neither the Tier 3 gate analysis nor symbol-level change contracts required for implementation review.
