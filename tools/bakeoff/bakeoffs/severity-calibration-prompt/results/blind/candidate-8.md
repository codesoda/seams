REQUEST_CHANGES — The submitted plan is not a valid Tier 3 seam plan and contradicts CH-002’s compatibility, slot-cap, wiring, documentation, and verification contracts.

1. **blocker — Front matter; `template/shared/front-matter.md` and `bin/seams.sh:matter_check_file`.** The file starts with a heading, wraps YAML in a code fence, declares `schema` instead of `artifact: seam_plan`, and omits `title`; `seams matter --check tools/bakeoff/bakeoffs/plan-review-luna-vs-sol/tasks/fixture-plan.md` exits 1 at the front-matter fence check. The artifact cannot enter the normal plan-review or ledger lifecycle.

2. **blocker — Front-matter `tier`, `requires_human_approval`, and `depends_on`; master-plan CH-002 parameters.** CH-002 is Tier 3 with `requires_human_approval: true` and `depends_on: none`, while the plan declares Tier 2, disables human approval, and invents dependency `0001`. This bypasses the required human gate and contradicts the approved ordering contract.

3. **blocker — Design Decision 2 “Legacy normalization”; master-plan Compatibility rule / FR-11.** Rewriting a legacy plan to add a field and synthesized table directly violates the requirement that an unchanged no-field/no-table plan pass `seams matter --check` byte-identically, with no artifact or ledger mutation. The stated normalization destroys the principal compatibility guarantee.

4. **blocker — Design Decisions 1 and 4; `bin/seams.sh:cmd_matter`, `matter_check_file`, `cmd_author`, and `slot_lint_findings`.** The current dispatch routes `matter` to `cmd_matter`, whose `--check` branch calls `matter_check_file`, while `plan` routes to `cmd_author`; both authoring and lint already share `slot_lint_findings`, which already enforces field/table pairing, row count, and contiguous unique `c1..cN` rows. There is no separate `matter --check` dispatch or `cmd_plan_lint`, so the proposed wire-up is stale and duplicates the shipped enforcement path.

5. **blocker — Design Decision 3 “Table shape”; master-plan CH-002 and Locked Decision 6.** The plan permits up to 10 rows, but the contract requires the reviewer to direct a split above 5 rows and explicitly says this is guidance rather than a CLI limit. Plans with 6–10 rows would be judged under the wrong acceptance rule.

6. **blocker — Goal/Design Decisions and `bin/seams.sh:cmd_author`; master-plan FR-2.** The plan never specifies the `seams plan --commit-slots N` authoring interface, integer validation, or composition of both `commit_slots: N` and an N-row skeleton. A lint-only design does not satisfy the required authored 3-slot-plan behavior.

7. **blocker — Files Touched; master-plan CH-002 documentation acceptance.** `template/shared/front-matter.md` is absent even though CH-002 explicitly requires it to define `commit_slots` as optional static plan identity and bind it to the Planned Commits section. Updating only the format and template leaves the front-matter contract incomplete.

8. **blocker — Verification; master-plan CH-002 acceptance and FR-11.** The listed scenarios omit the authored 3-slot output assertion, unchanged legacy byte-for-byte behavior, field-without-table, table-without-field, and mismatched-pair failures. The vague promise to add only non-contiguous and duplicate negatives cannot prove the full acceptance matrix.

9. **major — Files Touched and Verification; repository `AGENTS.md` prompt-build contract.** Changes under `template/shared/` require regenerated `build/` output plus `manifest.txt` and `checksums.txt`, committed with the sources, and the install scenario must run; none appears in scope. `./install.sh && git diff --exit-code build/` neither enumerates those shipped files nor verifies `bash tests/seams-install-scenarios.sh`.

10. **major — Plan body; `template/shared/seam-plan-format.md`.** Required Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Production Deploy Safety, Test Plan, and risk matrix sections are absent. The remaining prose also leaves non-contiguous/duplicate diagnostics and the authoring contract unpinned, so an implementer must make reviewable decisions during implementation.
