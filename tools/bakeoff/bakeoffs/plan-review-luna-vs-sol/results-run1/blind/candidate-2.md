REQUEST_CHANGES — The plan contradicts CH-002’s compatibility, tier, and slot-cap contracts and targets code paths and tests that do not match this repository.

1. **blocker** — **Design Decisions 2 / Risks; master-plan Desired End State compatibility rule and `tests/seams-slot-scenarios.sh:scenario_legacy_and_non_plan`** — The plan rewrites legacy artifacts during `seams matter --check`, but the normative rule forbids migration and requires unchanged file bytes, outputs, stages, and ledger behavior; the existing scenario asserts the legacy file hash and exact output remain unchanged.

2. **major** — **Front matter; master plan CH-002 and `template/shared/front-matter.md`** — The fixture declares `tier: 2`, `requires_human_approval: false`, and `depends_on: ["0001"]`, while CH-002 is tier 3, requires human approval, and has no dependencies. This changes the required approval gate and dependency graph.

3. **major** — **Design Decision 1; `bin/seams.sh:cmd_author`, `matter_check_file`, and `slot_lint_findings`** — No `cmd_plan_lint()` exists, and `plan` dispatches to `cmd_author`; authoring and `matter --check` already call the shared `slot_lint_findings` path. The proposed wire-up names a nonexistent function and does not describe the actual dispatch or record-time validation path.

4. **major** — **Design Decision 3 / Files Touched; master plan Locked Decision 6, CH-002 acceptance, and `template/shared/seam-plan-format.md`** — The plan sets the split threshold at more than 10 rows, but the required reviewer guidance is more than 5 rows. It would accept a plan that the master contract requires reviewers to split.

5. **major** — **Design Decision 4; `bin/seams.sh:slot_lint_findings` and `tests/seams-slot-scenarios.sh`** — The plan says only field-to-table pairing remains to be added, but the current code already validates table framing, four columns, contiguous `c1..cN` identifiers, nonempty cells, and row count, with tests for non-contiguous and duplicate rows. The plan is based on a false current-state claim and proposes duplicate or undefined work.

6. **major** — **Verification; master plan FR-2 and `bin/seams.sh:cmd_record`** — The plan does not specify or verify record-time linting, although the contract requires mismatches to fail both `seams matter --check` and recording. Its listed tests also omit required failures for field-without-table, table-without-field, and mismatched field/table counts.

7. **major** — **Verification; test command** — `tests/plan-lint.bats` does not exist, while this repository uses shell scenario suites such as `tests/seams-slot-scenarios.sh` and `tests/seams-record-scenarios.sh`. The proposed verification command cannot run and does not cover the existing slot-contract suite.

8. **major** — **Files Touched / Verification; repository source/build invariant** — Changing `template/shared/` requires regenerating and committing `build/`, `manifest.txt`, and `checksums.txt` via `./install.sh`; the plan omits those outputs and checks only `git diff --exit-code build/`. It also omits the required install scenario verification.

9. **major** — **Body structure; `template/shared/seam-plan-format.md` Required Sections** — The submitted plan omits the required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and required risk-matrix structure. Its `Risks` paragraph cannot substitute for the format’s required tier and risk decisions.
