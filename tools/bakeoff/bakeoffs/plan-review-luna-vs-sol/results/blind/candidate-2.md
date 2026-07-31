REQUEST_CHANGES — The plan contradicts CH-002’s tier, compatibility, and slot-cap contracts and targets symbols and behavior that already exist under different names.

1. **blocker** — **Anchor:** front matter (`tier`, `requires_human_approval`, `depends_on`) versus master-plan CH-002 parameters. The fixture declares Tier 2, no human approval, and dependency `0001`, but CH-002 is Tier 3 with human approval required and no dependency; this bypasses a required gate and invents ordering.

2. **blocker** — **Anchor:** Design Decision 2, master-plan Desired End State/FR-11, and `bin/seams.sh:cmd_matter`/`matter_check_file`. Legacy plans must pass `seams matter --check` byte-identically without writes or row parsing, but the plan rewrites them with `commit_slots: 1` and a table; the actual `matter --check` path is validate-only and never performs that migration.

3. **major** — **Anchor:** Design Decision 3 versus master-plan Locked Decision 6 and CH-002 acceptance. The plan uses a “more than 10 rows” split threshold, while the required review guidance is “>5 rows = split”; implementing the stated threshold accepts plans that the master contract requires reviewers to split.

4. **major** — **Anchor:** Design Decision 1 and Files Touched, `bin/seams.sh:cmd_plan_lint`. No `cmd_plan_lint()` exists; the repository already has `slot_lint_findings()`, which enforces field/table pairing, row counts, and `c1..cN` IDs, and it is used by `cmd_author` and `matter_check_file`. The proposed dispatch is therefore not an actionable description of the current wire-up or a defined code delta.

5. **major** — **Anchor:** Verification. The plan does not put field-without-table, table-without-field, mismatched-count, legacy byte-identity/no-write, or record-time validation into an executed verification command; non-contiguous and duplicate cases are deferred to an unspecified implementation step. A green run of the listed happy paths could therefore miss required CH-002 and FR-2 behavior.

6. **major** — **Anchor:** Files Touched and Verification, template regeneration contract. Template changes require the regenerated `build/` agents, `manifest.txt`, and `checksums.txt` to be shipped together, but none are listed, and `./install.sh && git diff --exit-code build/` does not verify manifest/checksum synchronization and fails when expected generated changes remain uncommitted.

7. **minor** — **Anchor:** Error Mapping versus `bin/seams.sh:matter_check_file` and `cmd_author`. The plan specifies `die` messages, but `matter --check` emits `FAIL` findings while authoring wraps findings in `slot contract violation(s)`; the claimed shared error mapping is not the behavior of both stated call paths.
