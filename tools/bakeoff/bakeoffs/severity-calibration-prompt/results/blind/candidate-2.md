REQUEST_CHANGES — The plan violates the compatibility and governance contracts, is stale against the current CLI dispatch, and omits required authoring, documentation, and test coverage.

1. **blocker — Design Decisions 2 (`bin/seams.sh:plan_slot_heading_count`, `slot_lint_findings`):** Rewriting a legacy plan to add `commit_slots: 1` and a synthesized table directly violates CH-002/FR-11, which requires `seams matter --check` to leave a no-field/no-table plan byte-identical and bypass row parsing.

2. **blocker — front-matter `tier` / `requires_human_approval`:** The master-plan parameters fix CH-002 at Tier 3 with `requires_human_approval: true`, but the plan declares Tier 2 and `false`, removing the required human gate.

3. **blocker — Design Decisions 1 and 4 (`bin/seams.sh:cmd_author`, `matter_check_file`, `slot_lint_findings`, command dispatch):** The current `plan` dispatch already routes through `cmd_author`, and authoring plus `matter --check` already share `slot_lint_findings`, which enforces field/table pairing, row count, and contiguous unique `c1..cN` rows. The claim that pairing remains to be added via a new `cmd_plan_lint()` is false against the submitted baseline and would create a second validation path.

4. **blocker — Goal / Design Decisions / Verification (`bin/seams.sh:cmd_author`):** The plan never pins the required public `seams plan --commit-slots N` contract, integer-`N >= 1` validation, or automatic N-row skeleton composition; its 3-slot check only says an already matching plan passes. CH-002 explicitly requires authoring a 3-slot plan through `seams plan` and inspecting the emitted field and table.

5. **blocker — Design Decisions 3 / `template/shared/seam-plan-format.md`:** The plan sets the split threshold at more than 10 rows, while the master plan and format contract require the reviewer to direct a split at more than 5 rows.

6. **blocker — Verification / CH-002 acceptance:** The named happy-path scenario does not cover field-without-table, table-without-field, mismatched row count, unchanged legacy bytes/output, or authored skeleton output; the non-contiguous and duplicate cases are deferred without named assertions. Those are mandatory acceptance cases, not optional implementation detail.

7. **major — artifact preamble / `bin/seams.sh:front_matter_is_closed`, `matter_check_file`:** The file begins with a heading and puts YAML in a code fence instead of a line-1 `---` front-matter block, uses `schema` instead of `artifact: seam_plan`, and omits required identity such as `title`. The submitted plan therefore fails `seams matter --check` before its lifecycle can be routed.

8. **major — Files Touched / `template/shared/front-matter.md` and root `AGENTS.md`:** The canonical front-matter documentation is omitted even though CH-002 adds the static `commit_slots` field, and the required regenerated `build/`, `manifest.txt`, and `checksums.txt` outputs are absent. Template changes must ship with all of those generated artifacts.

9. **major — Files Touched / Verification / `tests/`:** `tests/plan-lint.bats` does not exist and this repository uses `tests/seams-*-scenarios.sh`; the plan neither names the actual scenario file nor accounts for introducing a new Bats harness. The proposed verification command cannot exercise the repository's declared scenario path as submitted.

10. **major — front-matter `depends_on`:** The master plan states `depends_on: none` for CH-002, but the plan declares `depends_on: ["0001"]`, adding an unsupported sequencing gate.

11. **major — Verification / `install.sh`:** `./install.sh && git diff --exit-code build/` neither verifies that `manifest.txt` and `checksums.txt` were regenerated and included nor runs the required `bash tests/seams-install-scenarios.sh`. It is not sufficient evidence for the repository's template-regeneration invariant.
