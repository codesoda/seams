REQUEST_CHANGES — The plan directly violates multiple CH-031 contracts and is based on the wrong existing implementation.

1. **blocker — Front matter `checklist_ids`:** The plan declares `[CH-032]`, while the assigned checklist item is CH-031. This would bind the seam artifact and its lifecycle records to the wrong requirement.

2. **blocker — Design Decisions 1 and 3; `bin/seams.sh:print_seam_sessions` / `usage_autocollect`:** Rewriting `records/usage.jsonl` during `seams sessions` violates both the append-only ledger contract and the prohibition on mutation by reads. The existing read rollup also calls `usage_autocollect`, which can append records, and the plan does not separate that collection side effect from the new read command.

3. **major — Design Decision 4, `--seam`:** Excluding unmatched rows is the opposite of the required full-corpus output with matched rows first and unmatched rows retained and flagged. The proposed behavior makes sessions silently invisible.

4. **major — Design Decisions 1 and 2; `bin/seams.sh:print_seam_sessions`:** `usage_rollup()` does not exist, and the actual session rollup is `print_seam_sessions()`, whose yq pipeline groups by `.session_id` and keeps `.[-1]`. Replacing that key with `.session_name` merges distinct sessions that share a human-facing name and violates the latest-entry-per-`session_id` contract.

5. **major — Design Decision 5; `bin/seams.sh:run_state`, `cmd_info`, and `print_seam_sessions`:** Removing the state "## Sessions" section explicitly violates the requirement that both `seams state` and `seams info` retain their seam-scoped sections. The plan also gives no preservation strategy for the `cmd_info` call site when extracting the shared printer.

6. **major — Design Decision 1; `bin/seams.sh:print_seam_sessions`:** Keeping the existing yq pipeline cannot produce the required columns: it emits only session name, agent ID, session ID, tokens, and cost, omitting `role` and `model`. The plan does not define a replacement table shape containing all seven required fields.

7. **major — Goal/Design Decisions; `bin/seams.sh:cmd_usage`:** The plan provides no argument parsing or output semantics for `--role`, `--last`, or `--json`; `cmd_usage` implements none of them and cannot supply a command implementation by extraction. In particular, nothing specifies how `--json` preserves raw `seams.session-usage.v1` rows rather than the existing flattened table fields.

8. **major — Files Touched and Verification; `bin/seams.sh:usage` / `usage_full`:** The plan mentions only a dispatch entry and does not require either help function to document `sessions`, despite CH-031 explicitly requiring both help surfaces. No verification checks short help, full help, or per-command help.

9. **major — Verification; `tests/run-all-scenarios.sh`:** The proposed checks omit latest-per-session-ID deduplication, same-name distinct sessions, matched-first/unmatched-flagged seam output, raw JSON shape, standalone role/last behavior, ledger immutability, all required columns, and retained state/info sections. `tests/sessions.bats` would also not be discovered by the repository runner, which only executes `tests/seams-*-scenarios.sh`, and the plan adds no runner integration.
