REQUEST_CHANGES — The plan is not a valid Tier 3 artifact and contradicts the required compatibility, authoring, validation, documentation, and verification contracts.

1. **blocker — Document opening / YAML front matter; `template/shared/front-matter.md`, `bin/seams.sh:matter_check_file`.** The document starts with a heading and a fenced YAML sample instead of a `---` block on line 1, so `seams matter --check` rejects it before slot lint runs. The fenced map also substitutes unsupported `schema` for `artifact: seam_plan` and omits the required `title` field.

2. **blocker — Front matter `tier` and `requires_human_approval`; master-plan CH-002 parameters.** CH-002 is Tier 3 with `requires_human_approval: true`, but the plan declares Tier 2 and `false`. This removes the mandatory human plan gate from the proposed seam.

3. **blocker — Design Decision 2, “Legacy normalization”; master-plan compatibility rule / FR-11.** Rewriting a fieldless, tableless legacy plan to add `commit_slots: 1` and a synthesized table directly violates the requirement that the artifact, exit status, stdout, stderr, stages, and records remain byte-identical and that row parsing never run. The rewrite would also stale digest-bound approvals.

4. **major — Design Decisions 1 and 4; `bin/seams.sh:cmd_author`, `matter_check_file`, `slot_lint_findings`.** The repository does not use a `cmd_plan_lint` dispatch: `plan` routes to `cmd_author seam_plan`, while `matter --check` routes through `matter_check_file`. The current tree already has `--commit-slots`, canonical table parsing, and the complete shared `slot_lint_findings` path, so the claims that only pairing remains and that a new command-level lint function is the implementation delta do not match the codebase.

5. **major — Goal / Design Decisions; master-plan FR-2 and CH-002 authoring acceptance.** The plan never pins the `seams plan --commit-slots N` interface, integer validation, emission of `commit_slots: N`, or composition of an N-row table skeleton when the body lacks one. Its happy-path test only says a 3-slot plan passes, so it does not prove that `seams plan` authors the required artifact.

6. **major — Design Decision 1 and Error Mapping; `bin/seams.sh:cmd_record`, `validate_record_artifact`, `matter_check_file`.** The planned consumers are only `cmd_author` and `cmd_matter`; no record-time enforcement path is specified, despite FR-2 requiring it. Direct `die` mappings also do not fit `matter_check_file`, which aggregates per-file `FAIL` findings rather than terminating inside a shared validator.

7. **major — Design Decision 3, “Table shape”; master-plan Locked Decision 6 / CH-002.** The plan sets the split threshold above 10 rows, but the contract is more than 5 rows, and that threshold is reviewer guidance rather than a CLI upper limit. This would approve seams the master plan requires reviewers to split.

8. **major — Front matter `depends_on`; master-plan CH-002 parameters.** The plan declares `depends_on: ["0001"]` although CH-002 has `depends_on: none`. This introduces an unsupported sequencing constraint and conflicts with the submitted independent-to-main merge strategy.

9. **major — Files Touched; master-plan CH-002 and repository prompt-build contract.** `template/shared/front-matter.md`, which must define `commit_slots`, is absent. Changes to shared template partials also require regenerated `build/pi/agents/*`, `manifest.txt`, and `checksums.txt` to be accounted for with the source changes.

10. **major — Verification; `tests/` scenario harness and CH-002 acceptance matrix.** `tests/plan-lint.bats` does not exist and the repository uses `tests/seams-*-scenarios.sh`, with no Bats dependency identified. The listed tests omit the byte-identical legacy regression and explicit failures for field-only, table-only, and mismatched artifacts; non-contiguous and duplicate coverage is promised without an executable verification command.

11. **major — Verification; repository `AGENTS.md` install workflow.** `git diff --exit-code build/` cannot detect stale `manifest.txt` or `checksums.txt`, and the plan does not run `bash tests/seams-install-scenarios.sh` after changing templates. The proposed verification can therefore pass while the remote install artifact is inconsistent.

12. **major — Design Decision 3 / Error Mapping; master-plan FR-1.** The validation contract omits the unquoted integer `N >= 1` rule, exact single `## Planned Commits` section framing, four non-empty cells per row, and diagnostics for malformed or out-of-order rows. Those data-shape and error decisions are required plan content, not implementation mechanics.

13. **major — Plan body; `template/shared/seam-plan-format.md`.** The Tier 3 plan omits the required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes with exact symbols, Test Plan, and risk matrix. The submitted body therefore does not expose the human-gate blast radius or leave a complete implementation contract.
