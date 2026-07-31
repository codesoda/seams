REQUEST_CHANGES — The plan contradicts the CH-002 contract, misstates the current implementation, and omits required reviewable plan sections.

1. **blocker** — **anchor:** Design Decisions 2 / compatibility rule; `bin/seams.sh:cmd_matter` and the master plan's Desired End State. Rewriting a legacy artifact during `seams matter --check` violates the required byte-identical, no-row-parsing behavior and the CLI's validate-only contract; the plan must preserve the file and all legacy outputs.

2. **blocker** — **anchor:** front matter (`tier`, `requires_human_approval`, `depends_on`) vs master-plan CH-002. CH-002 is tier 3, requires human approval, and has no dependencies, but this plan declares tier 2, disables human approval, and depends on `0001`, so its proposed lifecycle and gate coverage are wrong.

3. **major** — **anchor:** Design Decisions 1 and 4; `bin/seams.sh:slot_lint_findings`, `cmd_author`, and `matter_check_file`. The cited `cmd_plan_lint()` does not exist, while the repository already has the complete field/table, row-order, duplicate, and count validation shared by authoring and `matter --check`; adding a second lint path is an ungrounded duplicate and the plan does not explain how the existing behavior is preserved.

4. **major** — **anchor:** Design Decision 3 / CH-002 row-size rule. The plan sets a split threshold at more than 10 rows, but the acceptance contract says more than 5 rows is a reviewer-directed split; this would permit plans the master plan explicitly requires reviewers to split.

5. **major** — **anchor:** body structure and Files Touched. The artifact omits the required first `Human Summary`, `Discovery Summary`, `Seam Boundary`, `Tier Rationale and Gates`, `Proposed Code Changes`, and `Test Plan`, and its `Risks` section is not the required scenario/consequence/decision/status matrix; it therefore does not pin scope, gates, symbols, or implementable contracts.

6. **major** — **anchor:** Verification. The only named command is `bats tests/plan-lint.bats`, but that test file does not exist; the verification also omits the required byte-identical legacy check, field/table mismatch cases, table-without-field case, and explicit expected outcomes for all mandated negative tests.

7. **major** — **anchor:** Files Touched and Error Mapping; `template/shared/front-matter.md`. The plan does not include the front-matter contract it must update or verify, and it specifies `die` calls without defining how they integrate with `matter --check`'s per-file findings and exit behavior, leaving error output and compatibility behavior unspecified.
