REQUEST_CHANGES — The plan is not a valid seam artifact and contradicts CH-002’s compatibility, tier, authoring, and verification contracts.

1. **blocker — Front matter; `template/shared/front-matter.md`, `bin/seams.sh:front_matter_is_closed` / `matter_check_file`:** The file starts with a Markdown heading and fenced YAML rather than a line-1 `---` block, uses `schema` instead of `artifact: seam_plan`, and omits required identity fields, so `seams matter --check` rejects it before lifecycle routing.

2. **blocker — Front-matter `tier`, `requires_human_approval`, and `depends_on`; master-plan CH-002 parameters:** CH-002 is Tier 3 with human approval and no dependency, while the plan declares Tier 2, disables human approval, and invents dependency `0001`; this removes the required gate and falsely serializes an independent outcome.

3. **blocker — Design Decision 2 and Risks; master-plan Compatibility rule / FR-11:** Rewriting legacy plans to add a field and synthesized table is the exact behavior the normative contract forbids: a no-field/no-table plan must remain byte-identical and bypass slot parsing. `bin/seams.sh:matter_check_file` is explicitly validate-only and never writes, so the proposed `matter --check` mutation also violates the command’s existing contract.

4. **major — Discovery omission and Design Decisions 1/4; `bin/seams.sh:slot_lint_findings`, `cmd_author`, and `matter_check_file`:** The current tree already authors `--commit-slots`, composes the table, and enforces pairing, row count, ordering, and uniqueness through `slot_lint_findings`, with acceptance coverage in `tests/seams-slot-scenarios.sh`. The proposed parallel `cmd_plan_lint` and “half-done” premise are stale and provide no defensible remaining code delta.

5. **major — Design Decision 1 and Files Touched; `bin/seams.sh:cmd_record` / `validate_record_artifact`:** Wiring only `cmd_author` and `cmd_matter` does not define the required record-time enforcement path, and calling a function from `matter --check` cannot make authoring and recording share one validator. FR-2 and Locked Decision 2 require the same contract at authoring, lint, and record time.

6. **major — Table Shape and Error Mapping; master-plan FR-1/FR-2:** The plan never pins `seams plan --commit-slots N`, the unquoted integer-`>=1` field contract, skeleton composition, exact table framing, or diagnostics for invalid counts, non-contiguous rows, and duplicate rows. Those are public data-shape and error contracts, not implementation mechanics.

7. **major — Verification; `tests/run-all-scenarios.sh`:** The repository discovers only `tests/seams-*-scenarios.sh`, so `tests/plan-lint.bats` is outside the test harness, and the listed command covers only the two positive cases. The plan supplies no executable checks for unchanged legacy bytes, field-only, table-only, mismatched, non-contiguous, or duplicate cases required by CH-002.

8. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance:** The plan sets the split threshold above 10 rows, but the locked contract is more than 5 rows, and that threshold is reviewer guidance rather than a CLI rejection limit.

9. **major — Files Touched and Verification; `template/shared/front-matter.md` and repository `AGENTS.md`:** The scope omits front-matter documentation for the new static field and omits regenerated `build/`, `manifest.txt`, and `checksums.txt`; template changes must ship all of those via `./install.sh`. `git diff --exit-code build/` neither checks the manifest/checksum outputs nor runs the required install scenario suite.

10. **major — Required plan body; `template/shared/seam-plan-format.md` / `seam-plan-template.md`:** The submission omits Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, symbol-level Proposed Code Changes, Production Deploy Safety, and the required risk matrix. The remaining file list and “Low” risk assertion do not pin a Tier 3 implementation contract.
