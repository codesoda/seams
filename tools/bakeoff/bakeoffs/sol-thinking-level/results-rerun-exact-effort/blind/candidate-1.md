REQUEST_CHANGES — The submitted artifact is not lintable and contradicts the master plan’s tier, compatibility, slot-cap, implementation-path, documentation, and verification contracts.

1. **blocker — Front matter; `bin/seams.sh:matter_check_file` / `template/shared/front-matter.md`.** The file starts with a Markdown heading and puts YAML inside a code fence instead of an opening `---` block, so `seams matter --check tools/bakeoff/bakeoffs/plan-review-luna-vs-sol/tasks/fixture-plan.md` fails before any plan review and the CLI cannot identify it as a `seam_plan`.

2. **blocker — Front matter fields `tier` and `requires_human_approval`; master plan CH-002 parameters.** CH-002 is fixed at Tier 3 with `requires_human_approval: true`, but the plan declares Tier 2 and `false`, removing the required human plan gate.

3. **blocker — Design Decisions 2 and Risks; master plan Compatibility rule / FR-11.** Rewriting a fieldless legacy plan to add `commit_slots: 1` and a synthesized table directly violates the requirement that an unchanged legacy plan pass `matter --check` byte-identically with no artifact, output, stage, or ledger mutation; `matter --check` is explicitly validate-only in `bin/seams.sh:cmd_matter`.

4. **major — Design Decisions 1 and 4 / Files Touched; `bin/seams.sh:slot_lint_findings`, `cmd_author`, `cmd_matter`, and `validate_record_artifact`.** `cmd_plan_lint()` and `cmd_plan` do not exist, while the actual shared path is `slot_lint_findings`, consumed by authoring, `matter_check_file`, and record-time validation; the repository already enforces the pairing and row rules the plan claims remain to be added. The proposed second path neither matches current dispatch nor preserves the master plan’s requirement that author-time, matter-time, and record-time checks cannot drift.

5. **major — Front matter field `depends_on`; master plan CH-002 parameters.** The plan declares `depends_on: ["0001"]` even though CH-002 explicitly has no dependency, creating an unsupported sequencing gate.

6. **major — Design Decisions / Files Touched; master plan FR-2 and `bin/seams.sh:cmd_author`.** The plan never pins the `seams plan --commit-slots N` authoring contract, including integer validation, writing `commit_slots` as an unquoted integer, and composing exactly N `c1..cN` skeleton rows when the body omits the section. Merely wiring lint into the author path does not satisfy the required three-slot authoring behavior.

7. **major — Design Decision 3; master plan Locked Decision 6 and CH-002 acceptance.** The plan sets the split threshold above 10 rows, while the required review rule is more than 5 rows, and the master plan explicitly says this is reviewer guidance rather than a CLI limit.

8. **major — Verification; `tests/run-all-scenarios.sh` and `tests/seams-slot-scenarios.sh`.** The proposed `bats tests/plan-lint.bats` does not match the repository’s discovered `tests/seams-*-scenarios.sh` harness, and the listed cases omit byte-identical legacy coverage plus explicit field-only, table-only, mismatch, and three-slot skeleton assertions. The install and existing scenario suites are also absent, so the stated commands cannot demonstrate CH-002 acceptance or non-regression.

9. **major — Files Touched / Verification; `template/shared/front-matter.md` and root `AGENTS.md`.** The plan omits the required `front-matter.md` contract for `commit_slots` and does not require regenerated `build/`, `manifest.txt`, and `checksums.txt` to be reviewed together; `git diff --exit-code build/` ignores two shipped install artifacts and no `tests/seams-install-scenarios.sh` command verifies the install surface.
