REQUEST_CHANGES — The plan targets the wrong checklist item and directly reverses the required deduplication, ledger, seam-filtering, and state-output contracts.

1. **blocker — Front matter `checklist_ids`; CH-031 acceptance.** The plan declares `[CH-032]`, so it is scoped to a different checklist item than the submitted CH-031 seam.

2. **blocker — Design Decision 3; `bin/seams.sh:usage_ledger` and `usage_collect`.** Rewriting `records/usage.jsonl` to remove rows violates both the append-only requirement and the requirement that reads never mutate the ledger; the existing collector deliberately appends newer snapshots for grown sessions.

3. **blocker — Design Decision 4; CH-031 `--seam` contract.** Excluding unmatched rows is the opposite of the required full-corpus view, which must retain and flag unmatched rows while ordering matched rows first.

4. **blocker — Design Decision 2; `bin/seams.sh:print_seam_sessions`.** Deduplicating by `session_name` would collapse distinct session IDs that share a name, while acceptance requires the latest record per `session_id`; the existing code already uses `group_by(.session_id) | map(.[-1])`, not the claimed name-based rule.

5. **blocker — Design Decision 5; `bin/seams.sh:run_state`, `cmd_info`, and `print_seam_sessions`.** Removing the state “## Sessions” section directly violates the requirement that both `seams state` and `seams info` retain their seam-scoped sections; both paths currently call `print_seam_sessions`.

6. **blocker — Design Decision 1; `bin/seams.sh:print_seam_sessions`.** `usage_rollup()` does not exist, and the actual rollup pipeline emits only session name, agent ID, session ID, tokens, and cost. Keeping that pipeline cannot produce the required `role` and `model` columns.

7. **blocker — Goal and Design Decision 1; `bin/seams.sh:print_seam_sessions`.** The plan supplies no raw-JSON path, while `--json` must emit raw `seams.session-usage.v1` rows; the existing pipeline transforms records into a flattened five-field stream.

8. **blocker — Files Touched and Design Decisions; `bin/seams.sh:usage` and `usage_full`.** The plan limits the shell change to `cmd_sessions` and dispatch and never specifies updates to either help surface, despite acceptance requiring both short and full help to document `sessions`.

9. **major — Goal and Verification; `--role` and `--last`.** These options have no independent behavior, ordering, or interaction with deduplication and `--seam` defined in the design; one combined happy-path assertion does not establish either option's contract.

10. **major — Files Touched; `template/shared/context-commands.md`, `build/pi/agents/*`, `manifest.txt`, and `checksums.txt`.** This shared partial is inlined into shipped agent prompts, but the plan omits the generated `build/` outputs and install manifests that `./install.sh` must regenerate and commit with a template change.

11. **major — Verification; `tests/run-all-scenarios.sh` and `tests/seams-route-scenarios.sh`.** `tests/sessions.bats` is not discovered by the repository's `tests/seams-*-scenarios.sh` runner, and the plan does not run the existing session-rollup regression suite affected by extracting `print_seam_sessions`.

12. **major — Verification; CH-031 acceptance.** The proposed checks omit latest-per-session-ID behavior, same-name distinct sessions, all seven columns, raw JSON rows, matched-first and flagged-unmatched seam output, ledger byte invariance, retained state/info sections, and both help surfaces; the manual check instead exercises the plan's rejected exclusion behavior.
