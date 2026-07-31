REQUEST_CHANGES — The submitted plan is not a valid seam artifact and contradicts the required compatibility, gating, slot-cap, routing, and verification contracts.

1. **blocker — Front matter; `template/shared/front-matter.md` and `bin/seams.sh:matter_check_file`:** The plan opens with a fenced YAML block instead of `---` delimiters and omits required identity fields including `artifact: seam_plan` and `title`; `seams matter --check` rejects it before review.

2. **blocker — Design Decisions 2 / Risks; master-plan Compatibility rule and FR-11:** Rewriting a legacy plan to add `commit_slots: 1` and a synthesized table directly violates the requirement that a no-field/no-table plan pass `seams matter --check` without mutation and with byte-identical behavior.

3. **blocker — Design Decisions 1 and 4; `bin/seams.sh:cmd_author`, `matter_check_file`, and `slot_lint_findings`:** The repository already authors `commit_slots` plus a table skeleton and already enforces field/table pairing, row count, and contiguous unique IDs through the shared `slot_lint_findings` path. The proposed new `cmd_plan_lint()` has no identified remaining contract to implement and would create a second lint authority instead of using the real `cmd_author` → `slot_lint_findings` and `cmd_matter` → `matter_check_file` → `slot_lint_findings` wiring.

4. **blocker — Front-matter fields `tier`, `requires_human_approval`, and `depends_on`; master-plan CH-002 parameters:** CH-002 is fixed at Tier 3 with human approval and no dependency, but the plan declares Tier 2, disables human approval, and adds dependency `0001`.

5. **major — Design Decisions 3; master-plan Locked Decision 6 and CH-002 acceptance:** The plan allows up to 10 rows before requiring a split; the normative review cap is 5 rows.

6. **major — Files Touched; `template/shared/front-matter.md` and the CH-002 documentation contract:** The plan omits the front-matter documentation that must define `commit_slots` as optional static identity and distinguish explicit one-slot plans from legacy plans.

7. **major — Verification; `tests/seams-slot-scenarios.sh`:** `tests/plan-lint.bats` does not match the repository's shell scenario harness and no Bats suite exists. The stated tests also omit explicit checks for field-only, table-only, mismatched-pair, authored three-slot output, and byte-identical legacy behavior required by CH-002.

8. **major — Files Touched / Verification; root `AGENTS.md` and master-plan Definition of Done:** Template changes require regenerated `build/`, `manifest.txt`, and `checksums.txt` plus `bash tests/seams-install-scenarios.sh`, but none are scoped or tested. `./install.sh && git diff --exit-code build/` fails when the expected generated build diff exists and does not validate the manifest or checksum changes.

9. **major — Plan body; `template/shared/seam-plan-format.md` and `template/shared/seam-plan-template.md`:** Required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and risk-matrix contracts are absent or replaced by nonconforming headings, leaving scope, exact symbol changes, gate impact, and expected test outcomes unspecified.
