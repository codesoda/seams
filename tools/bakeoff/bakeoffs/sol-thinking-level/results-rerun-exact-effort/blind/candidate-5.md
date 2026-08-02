REQUEST_CHANGES — The plan violates the legacy compatibility contract, contradicts the master-plan gates, and targets a routing design that does not exist in the repository.

1. **blocker — front-matter block; `bin/seams.sh:front_matter_is_closed` / `matter_check_file`.** The artifact starts with a fenced `yaml` block rather than `---` front matter, uses `schema` instead of `artifact: seam_plan`, and omits required identity such as `title`; `seams matter --check` rejects the plan before lifecycle review.

2. **blocker — front-matter `tier`, `requires_human_approval`, and `depends_on`; master plan CH-002 parameters.** CH-002 is Tier 3 with `requires_human_approval: true` and `depends_on: none`, while this plan declares Tier 2, disables human approval, and depends on seam `0001`.

3. **blocker — Design Decision 2 (Legacy normalization); master plan FR-2/FR-11 and Desired End State compatibility rule.** Rewriting a legacy plan to add a field and synthesized table directly violates the required byte-identical, write-free legacy path and changes approval digests for in-flight artifacts.

4. **major — Design Decisions 1 and 4; `bin/seams.sh:cmd_author`, `slot_lint_findings`, `matter_check_file`, `validate_record_artifact`, and command dispatch.** Neither `cmd_plan_lint` nor `cmd_plan` exists: `plan` dispatches to `cmd_author seam_plan`, while `matter --check` dispatches through `cmd_matter` to `matter_check_file`; the shared slot contract already lives in `slot_lint_findings` and is also enforced at authoring and record time. The proposed function and wire-up would duplicate shipped validation rather than extend the real single path.

5. **major — Design Decision 3; master plan Locked Decision 6 and CH-002 acceptance.** The plan sets the split threshold above 10 rows, but the governing contract is more than 5 rows, and that threshold is reviewer guidance rather than a CLI rejection limit.

6. **major — Files Touched; `template/shared/front-matter.md`, root `AGENTS.md`, and master-plan CH-002.** The file list omits the required `front-matter.md` contract and all regenerated `build/` outputs, `manifest.txt`, and `checksums.txt` that must accompany shared-template changes.

7. **major — Verification and Error Mapping; master-plan CH-002 acceptance and `tests/seams-slot-scenarios.sh`.** The plan names only two positive tests and defers two row negatives, but does not pin tests for unchanged legacy bytes, field-without-table, table-without-field, or row-count mismatch; those are explicit acceptance cases, not implementation discretion. Its three `die` mappings also do not describe the `matter --check` surface, which prints per-file `FAIL` findings through `matter_check_file` before exiting nonzero.

8. **major — Verification; repository test layout and master-plan Definition of Done.** `tests/plan-lint.bats` does not exist and the repository uses shell scenario suites such as `tests/seams-slot-scenarios.sh`; the plan neither identifies the real harness nor includes `bash tests/seams-install-scenarios.sh`. `./install.sh && git diff --exit-code build/` also ignores required manifest/checksum diffs and is not evidence that the install scenarios pass.

9. **minor — Risks.** Calling the change “additive” and “Low” is internally inconsistent with the proposed in-place legacy migration, which mutates approved artifacts and invalidates the compatibility guarantee on every legacy check.
