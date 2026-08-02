REQUEST_CHANGES — The submitted artifact is unroutable and contradicts CH-002's compatibility, gate, authoring, enforcement, and distribution contracts.

1. **blocker — Front-matter block; `template/shared/front-matter.md` and `bin/seams.sh:matter_check_file`:** The file starts with a Markdown heading and a fenced `schema:` map instead of line-1 `---` front matter, and the map lacks `artifact: seam_plan` and `title`. `seams matter --check tools/bakeoff/bakeoffs/plan-review-luna-vs-sol/tasks/fixture-plan.md` fails before any plan review can be recorded.

2. **blocker — Design Decision 2 (Legacy normalization); master-plan Compatibility rule / FR-1, FR-2, FR-11 and `bin/seams.sh:cmd_matter`:** Rewriting a no-field/no-table plan during `matter --check` directly violates the required unchanged bytes and the command's validate-only, never-write contract. It also replaces the required legacy short-circuit with the migration that Locked Decision 10 explicitly rejects.

3. **blocker — Front-matter `tier` and `requires_human_approval`; CH-002 master-plan parameters:** CH-002 is Tier 3 with `requires_human_approval: true`, but the plan declares Tier 2 and disables human approval. That removes the mandatory pre-implementation human gate.

4. **major — Design Decisions 1 and 4 / Files Touched; `bin/seams.sh:cmd_matter`, `matter_check_file`, `cmd_author`, and `slot_lint_findings`:** `cmd_plan_lint` does not exist, `matter --check` routes through `matter_check_file`, and `plan` dispatches directly to `cmd_author seam_plan`; the shared slot contract is already implemented in `slot_lint_findings`. The claim that table validation exists while only pairing remains is also false: the current function already checks field typing, pairing, table framing, contiguous row ids, nonempty cells, and row count.

5. **major — Goal / Files Touched (`bin/seams.sh:cmd_author`); master-plan FR-2:** The plan never defines the `seams plan --commit-slots N` authoring interface, integer-`N >= 1` validation, typed front-matter emission, or automatic N-row skeleton composition. Merely wiring a lint helper into `cmd_author` does not specify the acceptance case in which `seams plan` authors the three-slot artifact.

6. **major — Design Decision 1 / Files Touched; master-plan FR-2 and `bin/seams.sh:cmd_record` / `validate_record_artifact`:** The proposed enforcement covers authoring and `matter --check` only and omits record-time validation. FR-2 requires the same disagreement to fail when the artifact is recorded, so a malformed plan must not advance when the author skipped the optional lint command.

7. **major — Front-matter `depends_on`; CH-002 master-plan parameters:** The plan declares `depends_on: ["0001"]` although CH-002 has no dependency. This introduces an unauthorized ordering gate and contradicts the approved decomposition.

8. **major — Design Decision 3; master-plan Locked Decision 6 / CH-002 acceptance:** The split threshold is greater than 5 rows, not greater than 10. The plan would document and review seams with 6–10 slots under the wrong contract.

9. **major — Files Touched / Verification; `template/shared/front-matter.md` and root `AGENTS.md`:** The file list omits the front-matter contract for the new static field and omits regenerated `build/`, `manifest.txt`, and `checksums.txt` distribution artifacts. After changing inlined template partials, `./install.sh && git diff --exit-code build/` treats the expected generated diff as failure rather than accounting for the source, generated output, manifest, and checksums together.

10. **major — Verification; `tests/seams-*-scenarios.sh` and master-plan CH-002 acceptance:** The repository has shell scenario suites, not `tests/plan-lint.bats`, so the only named test command targets a nonexistent harness. The plan also lacks explicit assertions for byte-identical legacy output/file content and for field-without-table, table-without-field, and row-count mismatch failures; listing error strings is not regression coverage.

11. **major — Error Mapping; `bin/seams.sh:matter_check_file` / `cmd_matter`:** Mapping structural findings to `die` exits the whole lint at the first defect and bypasses `matter_check_file`'s per-file `FAIL` aggregation and final status. That is incompatible with the existing `matter --check <file...>` output and control-flow contract.

12. **major — Body structure; `template/shared/seam-plan-format.md` and `seam-plan-template.md`:** The plan omits required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and risk-matrix sections. In particular, no Tier 3 rationale or gate impact exists to support the required classification.
