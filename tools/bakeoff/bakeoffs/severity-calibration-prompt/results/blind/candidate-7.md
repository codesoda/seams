REQUEST_CHANGES — The plan violates the normative compatibility and gate contracts, is not a valid seam artifact, and does not specify or verify the full CH-002 surface.

1. **blocker — Design Decisions 2 and Risks; master-plan Compatibility rule / FR-11; `bin/seams.sh:cmd_matter`:** Rewriting a legacy plan to add `commit_slots: 1` and a synthesized table directly violates the requirement that a no-field/no-table plan pass `seams matter --check` without any byte, output, stage, or ledger change. `cmd_matter --check` is explicitly validate-only, so the proposed first-contact mutation also contradicts the command's current contract.

2. **blocker — Front matter `tier`, `requires_human_approval`, and `depends_on`; master-plan CH-002 parameters:** CH-002 is Tier 3, requires human approval, and has no dependency, but the plan declares Tier 2, disables human approval, and depends on `0001`. These fields would skip the required human gate and impose a nonexistent ordering constraint.

3. **blocker — Opening artifact block; `template/shared/front-matter.md` and `bin/seams.sh:front_matter_is_closed` / `validate_record_artifact`:** The YAML is a fenced code block rather than a `---`-delimited front-matter block on line 1, and it uses `schema` instead of the required `artifact: seam_plan` while omitting `title`. The submitted file cannot pass `seams matter --check` or enter the record lifecycle.

4. **major — Design Decisions 1 and 4; `bin/seams.sh:slot_lint_findings`, `matter_check_file`, `validate_record_artifact`, and `cmd_author`:** The current tree already centralizes the complete slot contract in `slot_lint_findings`, consumed by authoring, matter lint, and record-time validation; there is no `cmd_plan_lint`. The plan's claim that validation is only half-done and its proposed second lint path are stale and would duplicate the existing enforcement source.

5. **major — Goal, Design Decisions, and Files Touched; master-plan FR-2 and `bin/seams.sh:cmd_author`:** The plan never pins the required `seams plan --commit-slots N` interface, integer `N >= 1` validation, or composition of both `commit_slots: N` and an N-row skeleton. Wiring a pairing lint into `cmd_author` does not satisfy the 3-slot authoring acceptance case.

6. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance:** The plan sets the split threshold above 10 rows, while the contract is more than 5 rows. It also fails to preserve that threshold as reviewer guidance rather than a CLI rejection rule.

7. **major — Files Touched; master-plan CH-002 acceptance and repository `AGENTS.md`:** The file list omits `template/shared/front-matter.md`, so it does not document `commit_slots` as static plan identity. It also omits regenerated `build/` outputs, `manifest.txt`, and `checksums.txt`, which must accompany changes to shared templates produced by `./install.sh`.

8. **major — Verification; master-plan CH-002 acceptance:** The named happy-path tests omit the required byte-identical legacy case and do not name assertions for field-only, table-only, or mismatched pairs; the non-contiguous and duplicate cases are only an implementation promise. This leaves the exact compatibility rule and most required negative behavior unverified.

9. **major — Verification; repository `tests/` harness:** `tests/plan-lint.bats` does not exist, the repository has no Bats tests, and `bats` is not an available project verification command. The existing slot, authoring, record, and install scenario suites are not named, so the proposed verification cannot establish integration with the shipped dispatch paths.

10. **major — Plan body structure; `template/shared/seam-plan-format.md`:** The plan omits required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and risk-matrix sections. Consequently it supplies no explicit non-scope, tier evidence, exact parser/data-shape contract, production safety statement, or checkable per-file symbol changes.
