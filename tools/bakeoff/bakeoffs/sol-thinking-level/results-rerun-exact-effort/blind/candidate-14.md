REQUEST_CHANGES — The plan contradicts the seam identity and multiple explicit command, visibility, immutability, and compatibility requirements.

1. **blocker — Front matter `checklist_ids` / CH-031 master-plan item:** The plan declares `[CH-032]`, so its durable traceability targets a different checklist item than the assigned CH-031 capability.

2. **blocker — Design Decision 3 / `bin/seams.sh:usage_ledger`, `usage_autocollect`, `print_seam_sessions`:** Rewriting `records/usage.jsonl` to discard rows directly violates the append-only, read-never-mutates contract. Reusing the current read path also leaves `print_seam_sessions` calling `usage_autocollect`, which can append to that ledger during `state`, `info`, or `sessions` reads.

3. **blocker — Design Decision 2 / `bin/seams.sh:print_seam_sessions`:** Deduplicating by `session_name` collapses distinct sessions that share a human-facing name, violating “ALL recorded sessions” and latest-entry-per-`session_id`; the existing implementation correctly uses `group_by(.session_id)`.

4. **blocker — Design Decision 4 / `bin/seams.sh:print_seam_sessions`:** Excluding nonmatching names under `--seam` is the inverse of the required full-corpus behavior, which keeps unmatched rows visible and flagged after matched rows.

5. **major — Design Decision 5 / `bin/seams.sh:run_state`, `cmd_info`:** Removing the state “## Sessions” section violates the requirement that both `seams state` and `seams info` retain their seam-scoped session sections.

6. **major — Design Decision 1 / `bin/seams.sh:print_seam_sessions`:** `usage_rollup()` does not exist; the current rollup is `print_seam_sessions()`. Its yq projection emits only session name, agent id, session id, tokens, and cost, so “keeping the same yq pipeline” cannot produce the required role and model columns.

7. **major — Goal and Verification / `bin/seams.sh:print_seam_sessions`:** The plan gives no contract or check for `--json` returning unprojected `seams.session-usage.v1` rows, and no check for latest-per-session-id selection, `--seam` ordering/flags, ledger byte immutability, all seven columns, or preservation of both state/info sections. The lone combined `--last --role` assertion does not independently establish either option’s filtering and ordering semantics.

8. **major — Files Touched and Verification / `bin/seams.sh:usage`, `usage_full`:** The acceptance-required short and full help entries are absent from the plan; documenting only `template/shared/context-commands.md` does not make `seams --help` or `seams help --full` describe `sessions`.

9. **major — Files Touched / `template/shared/context-commands.md`, `AGENTS.md`:** A shared-template edit must ship regenerated `build/pi/agents/*`, `manifest.txt`, and `checksums.txt`, but none are included and `./install.sh` is absent from verification. The proposed documentation therefore would not reach the committed distribution artifact.

10. **major — Files Touched `tests/sessions.bats` / `tests/run-all-scenarios.sh`:** The repository test runner discovers only `tests/seams-*-scenarios.sh`, and the repository declares no Bats invocation or dependency. The proposed test is outside the existing suite and cannot provide regression coverage through the project’s test entry point.
