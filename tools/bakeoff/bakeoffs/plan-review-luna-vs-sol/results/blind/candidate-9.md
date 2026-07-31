REQUEST_CHANGES — The plan is not a valid seam artifact and contradicts CH-002’s compatibility, gate, authoring, and verification contracts.

1. **blocker — YAML header; `bin/seams.sh:front_matter_is_closed` / `matter_check_file`.** The file starts with a Markdown heading and places YAML in a code fence, so `seams matter --check` rejects it before review; the block also declares unsupported `schema` instead of required `artifact: seam_plan` and omits required `title`.

2. **blocker — Design Decision 2 and Risks; master-plan FR-1/FR-2/FR-11 compatibility rule.** Rewriting a legacy plan on `matter --check` directly violates the required byte-identical, no-mutation legacy path and the current `matter_check_file` validate-only contract. The claimed additive risk profile is false because first contact changes artifact bytes and lifecycle digests.

3. **blocker — Front-matter `tier`, `requires_human_approval`, and `depends_on`; master-plan CH-002 parameters.** CH-002 is Tier 3, requires human approval, and depends on none, while the plan declares Tier 2, disables human approval, and adds dependency `0001`; this removes a required gate and invents ordering.

4. **major — Design Decisions 1 and 4 / Files Touched; `bin/seams.sh:slot_lint_findings`, `matter_check_file`, and `cmd_author`.** The repository already enforces field/table pairing, row count, contiguous unique IDs, four columns, and nonempty cells through `slot_lint_findings`, called by both `matter_check_file` and `cmd_author`; `cmd_matter` only dispatches checks. The plan’s “half-done” discovery and `cmd_plan_lint`/`cmd_matter` wire-up describe neither the current code nor a remaining implementation delta.

5. **major — Error Mapping; `bin/seams.sh:matter_check_file`.** The pinned `die` behavior would abort `matter --check` instead of returning its per-file `FAIL` findings and aggregate status, so the proposed shared path is incompatible with the real lint dispatch.

6. **major — Goal, Design Decisions, and Verification; master-plan FR-1/FR-2.** The plan never pins the public `seams plan --commit-slots N` interface, the unquoted integer-`>=1` contract, or composition of `commit_slots` plus an N-row skeleton. A prebuilt three-row plan merely passing lint does not satisfy the required authoring behavior.

7. **major — Design Decision 3; master-plan Locked Decision 6 and CH-002 acceptance.** The plan uses a 10-row split threshold, but the contract is more than 5 rows, and that threshold is reviewer guidance rather than a CLI limit.

8. **major — Verification; master-plan CH-002 acceptance and FR-11.** Coverage omits field-without-table, table-without-field, mismatched-count, malformed value, CLI-authored three-slot output, and byte-for-byte legacy stdout/stderr/exit behavior. Saying contiguous and duplicate tests “will be added” also leaves their expected rejection assertions unspecified.

9. **major — Files Touched and Verification; repository test layout.** `bats tests/plan-lint.bats` names a nonexistent runner and file; this repository’s slot/authoring coverage is in shell scenario suites such as `tests/seams-slot-scenarios.sh`, and no Bats suite exists.

10. **major — Files Touched and Verification; `AGENTS.md` prompt pipeline and CH-002 likely touches.** The plan omits `template/shared/front-matter.md`, regenerated `build/` outputs, `manifest.txt`, and `checksums.txt`. Its diff command checks only `build/` and provides no `tests/seams-install-scenarios.sh` evidence, so it cannot verify the required shipped-artifact synchronization.

11. **major — Body structure; `template/shared/seam-plan-format.md` and `seam-plan-template.md`.** The plan omits the mandatory Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Production Deploy Safety, Test Plan, and risk matrix, and its design decisions do not state options and rationale. This is below the required Tier 3 review surface.

12. **minor — Front-matter `seam_pr_shape` and `merge_strategy`; `template/config/_branching.md`.** `stacked_pr` conflicts with `Independent to main`: a stacked seam targets its parent/base branch, while an independent seam branches from and targets `main`.
