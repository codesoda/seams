REQUEST_CHANGES — The plan is not a valid seam artifact, reverses the normative legacy contract, and targets code and test paths that do not match the repository.

1. **blocker — Front matter; `bin/seams.sh:matter_check_file` and `template/shared/front-matter.md`.** The file starts with a heading and puts YAML in a code fence instead of a line-1 `---` block, so `seams matter --check` rejects it and none of its metadata is readable as front matter. The block also lacks the required `artifact: seam_plan` and `title` fields.

2. **blocker — Design Decisions 2 / Risks; master-plan compatibility rule and `bin/seams.sh:cmd_matter`.** Rewriting legacy plans to add `commit_slots: 1` and a table directly violates the required byte-identical, no-write legacy path; `matter --check` is explicitly validate-only and never writes. Calling this behavior additive is false because it mutates every legacy artifact on first contact.

3. **blocker — Front-matter `tier` and `requires_human_approval`; master-plan CH-002 parameters.** CH-002 is Tier 3 with `requires_human_approval: true`, but the plan declares Tier 2 and false, removing the mandatory human plan gate.

4. **major — Front-matter `depends_on`; master-plan CH-002 parameters.** The master plan declares `depends_on: none`, while this plan invents a dependency on seam `0001`; that blocks an independently startable checklist item on an unstated predecessor.

5. **major — Design Decisions 1 and 4 / Files Touched; `bin/seams.sh:slot_lint_findings`, `cmd_author`, `matter_check_file`, `cmd_record`, and command dispatch.** Neither `cmd_plan_lint` nor `cmd_plan` exists: `plan` dispatches to `cmd_author seam_plan`, and the existing `slot_lint_findings` already enforces field/table pairing from authoring, matter lint, and record-time paths. The proposed function and wire-up therefore duplicate shipped behavior and do not define an implementable delta against the current tree.

6. **major — Error Mapping / Design Decision 1; `bin/seams.sh:matter_check_file` and `cmd_record`.** The proposed `die` mappings abort on the first error through stderr, whereas `matter --check` accumulates indented `FAIL` findings and returns a status. The plan also names only authoring and matter consumers, omitting the FR-2 record-time enforcement surface.

7. **major — Goal / Design Decisions; master-plan FR-2 and `bin/seams.sh:cmd_author`.** The plan never defines the required `seams plan --commit-slots N` interface or the rule that authoring composes both the integer field and an N-row skeleton when the body omits the table. “Wire-up in `cmd_author`” leaves the public authoring contract undecided.

8. **major — Verification; `tests/seams-slot-scenarios.sh` and repository test layout.** `bats tests/plan-lint.bats` introduces an unmentioned test framework and file convention into a repository with shell scenario suites and no Bats tests. The listed cases omit explicit coverage for field-only, table-only, mismatch, and unchanged legacy byte identity, all of which are CH-002 acceptance requirements.

9. **major — Files Touched; `template/shared/front-matter.md` and root `AGENTS.md`.** The scope omits `front-matter.md`, which must define `commit_slots` as optional static plan identity, and omits the regenerated `build/`, `manifest.txt`, and `checksums.txt` artifacts required for every shared-template change. `./install.sh && git diff --exit-code build/` does not verify that the manifest and checksums are included and synchronized.

10. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance.** The plan sets the split threshold above 10 rows, but the contract is more than 5 rows and explicitly makes that a reviewer rule rather than a CLI limit.

11. **major — Design Decision 3 / Error Mapping; master-plan FR-1.** The validation contract omits `commit_slots` being an unquoted integer at least 1 and gives no diagnostics for the required non-contiguous and duplicate-row failures. It also leaves malformed four-column framing and empty required cells unspecified, so parser behavior remains an implementer decision.

12. **major — Front-matter PR fields.** `seam_pr_shape: stacked_pr` and `depends_on: ["0001"]` conflict with `merge_strategy: 'Independent to main'`; a stacked plan must identify a stack base rather than independently target main. The submitted artifact therefore gives contradictory branch topology.

13. **major — Body structure; `template/shared/seam-plan-format.md` and `seam-plan-template.md`.** The body omits required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, Production Deploy Safety, and risk-matrix sections. Renaming these to Goal, Files Touched, Verification, and prose Risks removes required review surfaces rather than satisfying the format.
