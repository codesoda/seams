REQUEST_CHANGES — The plan is not a valid seam artifact and contradicts CH-002’s compatibility, gate, dependency, slot-cap, repository-wiring, and verification contracts.

1. **blocker — Front matter / `template/shared/front-matter.md`, `bin/seams.sh:front_matter_is_closed`:** The file starts with a Markdown heading and puts YAML in a code fence instead of a line-1 `---` block, so `seams matter --check` cannot recognize it as an artifact. The purported block also omits required seam-plan identity fields including `artifact: seam_plan`, `title`, `tier_rationale`, `branch`, `plan_doc`, and `seam_kind`.

2. **blocker — Front matter `tier` and `requires_human_approval` / master-plan CH-002 parameters:** CH-002 is Tier 3 with `requires_human_approval: true`; the plan declares Tier 2 and `false`. This removes the mandatory human plan gate.

3. **blocker — Design Decision 2 “Legacy normalization” / master-plan FR-11 and `bin/seams.sh:cmd_matter`:** Rewriting a fieldless legacy plan during `matter --check` directly violates the required byte-identical, validation-only legacy path. It changes the artifact bytes and approval digest where acceptance requires no mutation and no slot-row parsing.

4. **major — Goal and Design Decisions 1/4 / `bin/seams.sh:slot_lint_findings`, `matter_check_file`, `cmd_author`:** The asserted implementation baseline is stale: the repository already composes `commit_slots` and the skeleton in `cmd_author`, and already enforces field/table pairing, row count, ordering, uniqueness, and shape through `slot_lint_findings`. The proposed `cmd_plan_lint` symbol does not exist, and calling a function from the `matter --check` path would not by itself cover the separate `plan -> cmd_author` dispatch.

5. **major — Front matter `depends_on` / master-plan CH-002 parameters:** CH-002 declares no dependency, but the plan adds `depends_on: ["0001"]`. The master plan explicitly says scope-area ordering is a hint rather than a seam sequence, so this would block an independently startable seam.

6. **major — Design Decision 3 / master-plan Locked Decision 6 and `template/shared/seam-plan-format.md`:** The plan allows ten slots before requiring a split; the contract requires reviewer-directed splitting above five. This would document and review the wrong seam-size limit.

7. **major — Files Touched / `AGENTS.md` and CH-002 acceptance:** The file list omits `template/shared/front-matter.md`, even though CH-002 requires documenting `commit_slots` as static front matter. It also omits the generated `build/` outputs, `manifest.txt`, and `checksums.txt` that `AGENTS.md` requires whenever shared templates change and `./install.sh` regenerates them.

8. **major — Verification / `tests/seams-slot-scenarios.sh` and CH-002 acceptance:** `bats tests/plan-lint.bats` names a nonexistent harness; this repository uses shell scenario suites, including `tests/seams-slot-scenarios.sh`. The listed cases do not verify byte-identical legacy output and file bytes, authored three-slot skeleton output, field-only, table-only, mismatch, or the required non-contiguous and duplicate failures, and no existing record/install regression suite is run.

9. **major — Error Mapping and Design Decision 1 / `bin/seams.sh:matter_check_file`:** The plan pins only three fatal `die` messages and leaves invalid/non-integer counts, malformed four-column rows, empty cells, non-contiguous IDs, and duplicate IDs without an error contract. `matter --check` accumulates per-file findings through `matter_check_file`; replacing that behavior with direct `die` calls would also break its multi-file lint surface.

10. **major — Body structure / `template/shared/seam-plan-format.md`:** The body omits required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and risk-matrix sections. “Files Touched,” a command list, and “Low” risk do not pin the exact authoring flag, symbols, contracts, expected test outcomes, gate impact, or risk disposition required for implementation review.
