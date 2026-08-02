REQUEST_CHANGES — The plan bypasses the required Tier 3 gate, breaks legacy byte compatibility, and is not grounded in the repository's actual lint paths or CH-002 acceptance surface.

1. **blocker — Front-matter block; `template/shared/front-matter.md` and `bin/seams.sh:matter_check_file`:** The file starts with an H1 and a fenced YAML snippet rather than a line-1 `---` front-matter block, and it declares `schema` instead of `artifact: seam_plan`. `seams matter --check` rejects the submitted artifact before evaluating the plan.

2. **blocker — `tier` and `requires_human_approval` front-matter fields; master-plan CH-002 parameters:** CH-002 is fixed at Tier 3 with `requires_human_approval: true`, but the plan declares Tier 2 and `false`. This removes both mandatory human approval gates from the seam lifecycle.

3. **blocker — Design Decision 2 and Risks; master-plan compatibility rule and `bin/seams.sh:matter_check_file`:** Rewriting a legacy plan to add `commit_slots: 1` and a synthesized table directly violates the required byte-identical, no-migration legacy path; `matter --check` is explicitly validate-only and never writes. The proposed normalization would also stale digest-bound approvals merely by linting an unchanged artifact.

4. **blocker — Design Decisions 1 and 4; `bin/seams.sh:slot_lint_findings`, `cmd_author`, `matter_check_file`, and `cmd_record`:** The current tree already implements field/table pairing, contiguous row validation, `--commit-slots` authoring, matter linting, and record-time enforcement through `slot_lint_findings`. The plan's claim that validation is only “half-done” and its proposal for a parallel `cmd_plan_lint` leave no valid change boundary against the repository being reviewed.

5. **major — Design Decision 1 and Files Touched; `bin/seams.sh:cmd_author`:** The plan never pins the required `seams plan --commit-slots N` interface, integer front-matter emission, N-row skeleton composition, or preservation of a caller-supplied matching table. A generic “wire-up” does not satisfy the acceptance criterion that a three-slot plan authored through the CLI carries both artifacts.

6. **major — Files Touched; `bin/seams.sh:cmd_record` and `validate_record_artifact`:** The proposed enforcement paths name only authoring and `matter --check`, omitting the master plan's record-time validation requirement. Without a pinned record path, a malformed plan can reach lifecycle operations without the same contract being enforced.

7. **major — Error Mapping and Design Decision 3; master-plan FR-1/FR-2 and `bin/seams.sh:matter_check_file`:** The contract does not define rejection of non-integer, quoted, zero, or negative `commit_slots`, and gives no error mapping for non-contiguous or duplicate rows. Its `die` mappings also do not match `matter --check`'s per-file `FAIL` aggregation, so exit and output behavior are left contradictory.

8. **major — Verification and `tests/`; repository scenario-test convention:** The plan invents `tests/plan-lint.bats` even though the repository has no Bats suite, and `tests/` is not an exact touched path. The listed coverage omits byte-for-byte legacy assertions and explicit field-only, table-only, and mismatch failures, and it does not run the record, slot, or install scenario suites required by the master-plan Definition of Done.

9. **major — Files Touched and Verification; `template/shared/front-matter.md`, root `AGENTS.md`:** `front-matter.md` is omitted even though it must define `commit_slots` as optional static identity and distinguish legacy plans, and the generated `build/`, `manifest.txt`, and `checksums.txt` outputs are absent. `git diff --exit-code build/` neither verifies nor accounts for the required manifest and checksum regeneration after `./install.sh`.

10. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002:** The plan sets the split threshold at more than 10 rows, while the contract requires more than 5 rows to trigger reviewer-directed splitting and explicitly says this is not a CLI limit. Shipping the stated rule would make the authored documentation wrong.

11. **major — `depends_on`, `seam_pr_shape`, and `merge_strategy` front-matter fields; master-plan CH-002 parameters and `template/config/_branching.md`:** CH-002 declares no dependency, but the plan invents dependency `0001`; it also combines `stacked_pr` with an independent-to-main merge strategy even though stacked PRs target a parent/base branch. The submitted branch and ordering contract is internally inconsistent.

12. **major — Body structure; `template/shared/seam-plan-format.md` and `seam-plan-template.md`:** The plan omits the required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Production Deploy Safety, Test Plan, and risk matrix. In particular, the one-word “Low” risk section does not assess the destructive legacy rewrite or the Tier 3 gate impact.
