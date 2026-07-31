REQUEST_CHANGES — The artifact is not a valid seam plan and its implementation and compatibility contracts contradict CH-002 and the current CLI.

1. **blocker** — **Front matter / `validate_record_artifact`**: The block has no `artifact: seam_plan` field and omits required seam-plan identity fields such as `title`, `branch`, `summary`, `seam_kind`, and `created_at`; `validate_record_artifact` rejects the empty artifact type. This file cannot be recorded or linted as a seam plan.

2. **blocker** — **Front matter `tier`, `requires_human_approval`, `depends_on` / CH-002 master-plan parameters**: CH-002 requires tier 3, human approval, and no dependency, but the plan declares tier 2, `requires_human_approval: false`, and `depends_on: ["0001"]`. The submitted metadata bypasses the required human gate and adds an undeclared ordering constraint.

3. **blocker** — **Design Decision 2 / legacy normalization / `cmd_matter`**: The master plan requires an unchanged legacy plan to remain byte-identical, with no row parsing or artifact rewrite, while this plan rewrites legacy files during `seams matter --check`. The current `cmd_matter` check is validate-only and `matter_check_file` reports findings rather than mutating artifacts; normalization would also change the digest-bound plan and its lifecycle route.

4. **major** — **Design Decision 1 and Files Touched / `bin/seams.sh` dispatch**: `cmd_plan_lint` and `cmd_plan` do not exist; the dispatch routes `plan` to `cmd_author seam_plan`, `matter` to `cmd_matter`, and validation through `matter_check_file` and the existing `slot_lint_findings`. The plan targets nonexistent symbols and fails to account for the already-shipped shared slot parser and authoring/lint wiring.

5. **major** — **Design Decision 3 / CH-002 slot-cap guidance**: The plan says more than 10 rows requires a split, but CH-002 and the master plan require the reviewer to direct a split above 5 rows; the CLI is explicitly not a five-row limit. Allowing six through ten rows contradicts the documented review contract.

6. **major** — **Verification / CH-002 acceptance and test inventory**: The verification omits explicit tests for legacy byte-identical behavior, field-without-table, table-without-field, and mismatched pairs. `bats tests/plan-lint.bats` names a file absent from `tests/` and does not invoke the repository's existing `tests/seams-slot-scenarios.sh` coverage.

7. **major** — **Files Touched and Verification / template build pipeline**: Editing `template/shared/` requires regenerated `build/`, `manifest.txt`, and `checksums.txt`, but none are listed and the verification checks only `build/`. It also omits `bash tests/seams-install-scenarios.sh`, so the shipped generated artifact can remain unverified or stale.

8. **major** — **Plan body / `template/shared/seam-plan-format.md` required sections**: The body starts with `Goal` instead of the required first `Human Summary` and omits `Discovery Summary`, `Seam Boundary`, `Tier Rationale and Gates`, `Proposed Code Changes`, and `Production Deploy Safety`. `Files Touched` is not the required symbol-level code-change contract, leaving scope and gate decisions unreviewable.
