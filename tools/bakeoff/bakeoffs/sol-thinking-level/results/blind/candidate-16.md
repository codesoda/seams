REQUEST_CHANGES — The plan violates CH-031’s identity, append-only, deduplication, visibility, and compatibility contracts and leaves required surfaces unverified.

1. **blocker — Front matter `checklist_ids`: CH-031 acceptance.** The plan binds seam 0003 to `CH-032`, while the assigned checklist item is `CH-031`; workflow traceability and completion would be recorded against the wrong requirement.

2. **blocker — Design Decision 3; `bin/seams.sh:usage_ledger`, `usage_collect`, and `print_seam_sessions`.** Rewriting `records/usage.jsonl` during listing directly violates the append-only and read-only-read contracts. Extracting the current helper also inherits `usage_autocollect`, which can append records and update the collection marker during `state`/`info`, so retaining that behavior would still make a read mutate telemetry.

3. **blocker — Design Decision 4; CH-031 `--seam` acceptance.** Excluding nonmatching rows is the opposite of the required full-corpus view: matched rows must sort first, while unmatched rows remain visible and flagged.

4. **blocker — Design Decision 5; `bin/seams.sh:run_state` and `cmd_info`.** Removing `run_state`’s `## Sessions` section expressly breaks the requirement that both `seams state` and `seams info` retain their seam-scoped session sections.

5. **major — Design Decision 2; `bin/seams.sh:print_seam_sessions`.** The required and existing deduplication key is `session_id` (`group_by(.session_id) | map(.[-1])`), not `session_name`. Grouping by name collapses distinct sessions that share a human label, including all unnamed sessions, and fails the latest-entry-per-`session_id` contract.

6. **major — Design Decision 1; `bin/seams.sh`.** There is no `usage_rollup()` symbol to extract from; the existing read surface is `print_seam_sessions()`, while `cmd_usage()` records or collects usage. The plan’s implementation premise therefore does not match the repository.

7. **major — Design Decision 1 and Goal; `bin/seams.sh:print_seam_sessions`.** The retained yq pipeline emits only session name, agent id, session id, token total, and cost total; it does not emit `role` or `model`. The submitted design has no code path for the required seven columns or their required `tokens_total` and `cost_total` identities.

8. **major — Design Decision 1; `bin/seams.sh:print_seam_sessions`.** The existing listing loop discards rows whose `session_name` is null or `-`. Reusing that listing logic cannot satisfy the requirement to list all recorded session IDs.

9. **major — Goal/Design Decisions; CH-031 `--json` acceptance.** No decision defines `--json` output as the latest raw `seams.session-usage.v1` objects; the only specified reused pipeline flattens records into sentinel-delimited table fields. The plan also gives no parsing or ordering semantics for independent `--role` and `--last` use.

10. **major — Files Touched; `bin/seams.sh:usage` and `usage_full`.** The file description promises only `cmd_sessions()` and dispatch wiring, and neither help function currently mentions `sessions`. The mandatory short and full help updates are unstated and unverified.

11. **major — Files Touched; `template/shared/context-commands.md` and repository `AGENTS.md`.** Changing this shared partial fans out into the committed `build/pi/agents/*.md` files and requires `./install.sh` to refresh `manifest.txt` and `checksums.txt`; none of those generated artifacts or that verification step appears in the plan.

12. **major — Files Touched/Verification; `tests/run-all-scenarios.sh`.** The repository test harness discovers only `tests/seams-*-scenarios.sh`, so `tests/sessions.bats` would not run in the project suite, and the plan adds no Bats integration. The proposed checks also omit same-ID refreshes, same-name distinct IDs, unnamed sessions, unmatched-row flagging/order, raw JSON shape, byte-preservation of the ledger, retained state/info sections, and both help surfaces.
