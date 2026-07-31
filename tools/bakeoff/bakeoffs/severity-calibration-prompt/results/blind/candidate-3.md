REQUEST_CHANGES — The plan is not a valid seam artifact and contradicts CH-002’s compatibility, gate, dependency, slot-cap, implementation, and verification contracts.

1. **blocker — Front matter; `template/shared/front-matter.md` Rules and `bin/seams.sh:matter_check_file`:** The file starts with a Markdown heading and puts metadata in a fenced code block instead of a line-1 `---` YAML block, and it declares `schema` rather than `artifact: seam_plan`. `seams matter --check` therefore rejects it before this plan can enter the ledger lifecycle.

2. **blocker — Front-matter `tier` / `requires_human_approval`; master-plan CH-002 parameters:** CH-002 is Tier 3 with `requires_human_approval: true`, but the plan declares Tier 2 and `false`. This removes the mandatory human plan gate.

3. **blocker — Design Decisions 2 and Risks; master-plan Compatibility rule / FR-11:** Rewriting a legacy plan to add `commit_slots: 1` and a synthesized table directly violates the requirement that a legacy plan remain byte-identical and bypass slot validation. It also contradicts `bin/seams.sh:matter_check_file`, whose `matter --check` path is validate-only and never writes.

4. **blocker — Discovery/Design Decisions 1 and 4; `bin/seams.sh:cmd_author`, `slot_lint_findings`, `matter_check_file`, and `cmd_record`:** The claimed implementation baseline is stale: `cmd_author --commit-slots` already composes the field and table, while `slot_lint_findings` already enforces type, pairing, row count, order, uniqueness, and table shape from authoring, matter lint, and record-time paths. The proposed `cmd_plan_lint` duplicates shipped behavior and leaves no defined implementation delta.

5. **major — Front-matter `depends_on`; master-plan CH-002 parameters:** The plan declares dependency on seam `0001`, while CH-002 explicitly has `depends_on: none`. This adds an unsupported sequencing gate.

6. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance:** The plan permits up to 10 rows, but the contract requires the reviewer to direct a split above 5 rows; the CLI itself has no upper slot limit. Shipping the stated rule would document and review the wrong seam-size boundary.

7. **major — Goal, Error Mapping, and Files Touched; master-plan FR-1/FR-2 and `bin/seams.sh:validate_record_artifact` / `cmd_record`:** The plan does not specify that `commit_slots` must be an unquoted integer at least 1 or that malformed slot contracts must be rejected at record time. Wiring only `cmd_author` and `cmd_matter` leaves directly authored malformed artifacts able to reach recording under the submitted design.

8. **major — Files Touched; master-plan CH-002 and `template/shared/front-matter.md`:** The file list omits `template/shared/front-matter.md`, so the new static identity field and its legacy semantics are not documented. It also omits the regenerated `build/` outputs, `manifest.txt`, and `checksums.txt` required whenever shared templates change.

9. **major — Verification; master-plan CH-002 acceptance and `tests/seams-slot-scenarios.sh`:** The proposed happy paths do not test that `seams plan --commit-slots 3` authors both the field and skeleton, and no test proves byte-identical legacy output or the field-only, table-only, and count-mismatch failures. Saying two other negatives “will be added” does not cover the enumerated acceptance matrix.

10. **major — Verification; repository test layout and master-plan Definition of Done:** `bats tests/plan-lint.bats` introduces an unlisted test framework and a file not integrated with the repository’s `tests/seams-*-scenarios.sh` harness. The plan also omits the required `bash tests/seams-install-scenarios.sh` verification for template changes.

11. **major — Body structure; `template/shared/seam-plan-format.md` Required Sections:** The submission omits the required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and risk matrix. In particular, `tests/` is not an exact file/symbol plan, so the implementation and review surface is not pinned.
