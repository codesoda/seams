REQUEST_CHANGES — The plan is not a valid seam artifact and contradicts the required compatibility, gate, code-path, authoring, documentation, and verification contracts.

1. **blocker — Anchor: purported front-matter block; `bin/seams.sh:matter_check_file` and `template/shared/front-matter.md`:** The file starts with an H1 and a fenced YAML example instead of `---` front matter on line 1, and the YAML lacks `artifact: seam_plan` and `title`; `seams matter --check` fails immediately, so this artifact cannot enter the seam lifecycle.

2. **blocker — Anchor: Design Decisions 2 and Risks; master-plan Compatibility rule / FR-11; `bin/seams.sh:cmd_matter`:** Rewriting a fieldless/tableless legacy plan in place directly violates the required byte-identical legacy behavior and `matter --check`'s documented never-write contract. It would change the artifact, stale digest-bound records, and opt the seam into behavior the compatibility rule requires it to bypass.

3. **blocker — Anchor: `tier`, `requires_human_approval`; master-plan CH-002 parameters:** CH-002 is fixed at Tier 3 with `requires_human_approval: true`, but the plan declares Tier 2 and disables the human gate. This would allow implementation without the mandatory plan approval.

4. **major — Anchor: Design Decisions 1 and 4; `bin/seams.sh:slot_lint_findings`, `matter_check_file`, `validate_record_artifact`, `cmd_author`, and top-level dispatch:** The current repository already has complete field/table/type/count/order lint shared across authoring, `matter --check`, and record-time validation, and `plan` dispatches to `cmd_author`, not a `cmd_plan` path. The claim that table validation is only “half-done” and the proposed new `cmd_plan_lint` wire-up are stale against the code being changed.

5. **major — Anchor: Goal, Design Decisions, and Files Touched; master-plan CH-002 / FR-2; `bin/seams.sh:cmd_author`:** The plan never pins the required `seams plan --commit-slots N` interface or its behavior of writing an integer front-matter field and composing an N-row table skeleton. Merely naming `cmd_author` in the file list leaves the central authoring contract unspecified.

6. **major — Anchor: Goal, Error Mapping, and Verification; master-plan FR-1:** No decision, diagnostic, or test covers the requirement that `commit_slots` be an unquoted integer greater than or equal to 1. Pairing and row-count checks alone permit invalid values such as strings, null, and zero.

7. **major — Anchor: Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance:** The plan sets the split threshold at more than 10 rows, while the contract requires more than 5 rows to trigger reviewer-directed splitting. It also fails to preserve the distinction that 5 is review guidance, not a CLI rejection limit.

8. **major — Anchor: `depends_on`; master-plan CH-002 parameters:** The plan declares a dependency on seam `0001` even though CH-002 explicitly has `depends_on: none`. This adds an unsupported ordering constraint and contradicts the submitted scope contract.

9. **major — Anchor: Files Touched; `template/shared/front-matter.md`:** The file list omits the front-matter contract that must define `commit_slots` as optional static identity, including the legacy interpretation and the field/table pairing rule. Updating only the plan format and skeleton leaves the new YAML field undocumented at its authoritative schema surface.

10. **major — Anchor: Files Touched and Verification; root `AGENTS.md` and master-plan Definition of Done:** A change under `template/shared/` requires regenerated `build/`, `manifest.txt`, and `checksums.txt` plus `bash tests/seams-install-scenarios.sh`, but none are included as touched or verified. `./install.sh && git diff --exit-code build/` would fail when the expected generated output differs from HEAD and does not check the required manifest/checksum artifacts.

11. **major — Anchor: Verification; CH-002 acceptance; `tests/run-all-scenarios.sh` and `tests/seams-slot-scenarios.sh`:** `tests/plan-lint.bats` does not exist, Bats is unavailable, and the aggregate runner discovers only `tests/seams-*-scenarios.sh`. The listed cases also omit the required unchanged-legacy byte comparison and explicit field-only, table-only, and count-mismatch failures; saying the row-ID negatives “will be added” does not supply executable acceptance coverage.

12. **major — Anchor: Error Mapping and Design Decision 1; `bin/seams.sh:matter_check_file`:** Pinning each lint failure to `die` is incompatible with the existing `matter --check` path, which accumulates per-file `FAIL` findings and returns a status without aborting from the checker. The plan therefore does not define one shared validation surface with stable output semantics for authoring, lint, and record-time callers.
