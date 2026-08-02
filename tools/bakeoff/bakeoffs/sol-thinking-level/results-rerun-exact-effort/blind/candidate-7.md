REQUEST_CHANGES — The submitted plan is not a valid seam artifact and contradicts the slot contract, repository wiring, and required acceptance evidence.

1. **blocker — YAML front matter; `template/shared/front-matter.md` and `bin/seams.sh:fm_block`/`matter_check_file`.** The file starts with a heading and puts metadata in a fenced code block instead of a line-1 `---` front-matter block, so the CLI cannot parse it as a seam plan; it also omits required static identity fields such as `artifact`, `title`, and `tier_rationale`.

2. **blocker — Design Decisions 2 / Risks; master plan Compatibility rule, FR-2, and FR-11.** Rewriting a legacy plan to add `commit_slots: 1` and a synthesized table directly violates the normative requirement that an unchanged fieldless/tableless plan pass `seams matter --check` byte-identically with no row parsing; `matter --check` is explicitly validate-only and non-writing in `bin/seams.sh:cmd_matter`.

3. **major — Front-matter fields `tier`, `requires_human_approval`, and `depends_on`; master-plan CH-002 parameters.** CH-002 is Tier 3, requires human approval, and has no dependency, but the plan declares Tier 2, disables human approval, and depends on `0001`; the independent merge claim does not cure those gate and ordering changes.

4. **major — Whole body; `template/shared/seam-plan-format.md` Required Sections.** The body substitutes `Goal`, `Files Touched`, `Error Mapping`, `Verification`, and free-form `Risks` for the required Human Summary, Discovery Summary, Design Decisions structure, Proposed Code Changes, Test Plan, Identified Risks matrix, and Tier Rationale and Gates, leaving no reviewable Tier 3 gate or symbol-by-symbol change contract.

5. **major — Design Decisions 1 and 4 / Files Touched; `bin/seams.sh:cmd_author`, `cmd_matter`, `matter_check_file`, and `slot_lint_findings`.** There is no `cmd_plan_lint` or `cmd_plan`; `plan` dispatches to `cmd_author seam_plan`, while `matter --check` dispatches to `cmd_matter`, and both authoring and lint already converge on `slot_lint_findings`. The claim that table validation is merely “half-done” and the proposed new command-function wire-up are stale against the actual shared validation path.

6. **major — Design Decisions 3; master-plan Locked Decision 6 and CH-002 acceptance.** The plan permits up to 10 rows, but the contract requires the reviewer to direct a split above 5 rows and explicitly says this is guidance rather than a CLI limit.

7. **major — Goal / Error Mapping; master-plan FR-1 and `bin/seams.sh:slot_lint_findings`.** The proposed contract never requires `commit_slots` to be an unquoted YAML integer greater than or equal to 1 and supplies no error mapping for quoted, null, zero, negative, or non-decimal values, so field/table agreement alone can accept an invalid declaration.

8. **major — Files Touched; CH-002 acceptance, `template/shared/front-matter.md`, and repository `AGENTS.md`.** The change set omits `template/shared/front-matter.md`, which must define `commit_slots`, and omits regenerated `build/`, `manifest.txt`, and `checksums.txt`, which must accompany any shared-template change produced by `./install.sh`.

9. **major — Verification; master-plan CH-002 acceptance and `tests/seams-slot-scenarios.sh`.** The named `tests/plan-lint.bats` harness does not match this repository’s shell scenario suite, and the listed assertions omit a byte-for-byte legacy check plus explicit field-only, table-only, mismatch, and generated three-slot authoring coverage. Saying the two row-order negatives “will be added” is not a verification command or expected outcome.

10. **minor — Error Mapping / Verification; `bin/seams.sh:matter_check_file` and `slot_lint_findings`.** Mapping structural findings directly to `die` would abort rather than let `matter --check` report per-file lint findings through `_mc`, and the three messages omit malformed framing, wrong column count, empty cells, multiple sections, and invalid slot-id diagnostics required by the declared table shape.
