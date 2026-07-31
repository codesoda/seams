REQUEST_CHANGES — The plan is unlintable and contradicts CH-002’s gate, compatibility, slot-cap, code-routing, and verification contracts.

1. **blocker — Document start / Required YAML front matter; `bin/seams.sh:front_matter_is_closed()` and `matter_check_file()`**: The file starts with an H1 and puts its YAML in a fenced code block instead of a line-1 `---` block, so `seams matter --check` rejects it and none of the displayed identity fields are parsed.

2. **blocker — Purported front matter `tier`, `requires_human_approval`, and `depends_on`; master-plan CH-002 parameters**: The plan declares Tier 2, no human approval, and dependency `0001`, while CH-002 is Tier 3, requires human approval, and has no dependency; this removes a mandatory gate and invents a predecessor.

3. **blocker — Design Decision 2 “Legacy normalization”; master-plan Compatibility rule / FR-11**: Rewriting a legacy plan to add a field and table directly violates the required byte-identical, no-migration legacy path, which must leave artifact bytes, outputs, stages, and records unchanged.

4. **blocker — Design Decisions 1 and 4; `bin/seams.sh:slot_lint_findings()`, `matter_check_file()`, `cmd_author()`, and command dispatch**: The claim that table validation is only “half-done” is false: the current helper already enforces field/table pairing, row count, and contiguous unique rows; `matter --check` reaches it through `matter_check_file`, while `plan` dispatches to `cmd_author seam_plan`. `cmd_plan_lint()` does not exist, and adding it as a second path would duplicate the existing shared validator rather than match the real routing.

5. **blocker — Design Decision 3 “More than 10 rows”; master-plan Locked Decision 6 and CH-002 acceptance**: The review split threshold is more than 5 rows, not more than 10, so this plan would approve seams the required reviewer contract says to split.

6. **blocker — Verification; CH-002 acceptance / FR-1, FR-2, FR-11**: The named verification covers only matching 3-slot and explicit 1-slot positives; it does not verify 3-slot CLI authoring, byte-identical legacy behavior, all three pairing failures, or the required non-contiguous and duplicate-row negatives. Saying the last two tests “will be added” supplies neither named assertions nor a verification command for the complete acceptance surface.

7. **major — `tests/` and `bats tests/plan-lint.bats`; repository test harness**: The repository has no Bats suite, and `tests/run-all-scenarios.sh` discovers only `tests/seams-*-scenarios.sh`, so the proposed test would not run in the aggregate scenario harness required by the master plan.

8. **major — Files Touched and build verification; root `AGENTS.md` and master-plan Definition of Done**: Changes under `template/shared/` require regenerated `build/`, `manifest.txt`, and `checksums.txt` to be listed and committed together, but all three outputs are omitted. `git diff --exit-code build/` also ignores the required manifest/checksum outputs and rejects expected unstaged generated changes rather than proving the shipped artifact set is synchronized.

9. **major — Body structure; `template/shared/seam-plan-format.md` Required Sections**: The plan omits the required Human Summary, Discovery Summary, Proposed Code Changes, Test Plan, and Identified Risks matrix, and its Design Decisions give no options considered or rationale. The substitute `Files Touched` entry names only `tests/` and does not pin the existing lint symbols, leaving the implementation and test surface under-specified.

10. **major — Error Mapping; `bin/seams.sh:matter_check_file()` / `cmd_matter()`**: The proposed `die` mappings abort on the first error, while the existing `matter --check` contract accumulates per-file `FAIL` findings and returns failure after checking the requested files; the plan would regress that command surface for opted-in plans.
