REQUEST_CHANGES — The plan targets the wrong checklist item and specifies behavior that violates the session-identity, ledger-immutability, visibility, and compatibility contracts.

1. **blocker — Front matter `checklist_ids`:** The plan binds seam 0003 to `CH-032`, while the assigned item and master-plan parameter are `CH-031`. Workflow records produced from this artifact would advance the wrong checklist item.

2. **blocker — Design Decision 3; `bin/seams.sh:usage_ledger`:** Rewriting `records/usage.jsonl` to delete superseded rows directly violates the append-only and read-never-mutates requirements. This is irreversible telemetry loss, not “ledger hygiene” or a read-path change.

3. **major — Design Decision 1; `bin/seams.sh:print_seam_sessions`, `usage_autocollect`, and `usage_collect`:** The current read helper calls `usage_autocollect`, which calls `usage_collect` and appends session records to the ledger. Lifting that logic without separating collection from listing still mutates `usage.jsonl` during `sessions`, `state`, and `info` reads even if the proposed in-place compaction is removed.

4. **major — Design Decision 2; `bin/seams.sh:print_seam_sessions`:** The required identity is `session_id`, and the existing pipeline correctly uses `group_by(.session_id) | map(.[-1])`; the plan instead groups by `session_name`. Distinct session IDs sharing a human-facing name would be silently collapsed.

5. **major — Design Decision 4; `bin/seams.sh:print_seam_sessions`:** Excluding nonmatching names is the opposite of the `--seam` contract, which requires matched rows first and unmatched rows retained and flagged. The proposed behavior makes sessions silently invisible.

6. **major — Design Decision 5; `bin/seams.sh:run_state` and `cmd_info`:** Both existing read surfaces call `print_seam_sessions`, and acceptance requires both to retain their seam-scoped “## Sessions” section. Removing the section from `seams state` is an explicit compatibility violation, and the plan gives no delegation design for either surface.

7. **major — Design Decision 1; `bin/seams.sh:print_seam_sessions`:** `usage_rollup()` does not exist in the repository; the existing rollup is `print_seam_sessions()`. Its yq projection emits only session name, agent ID, session ID, tokens, and cost, so “keeping the same yq pipeline” cannot produce the required `role` and `model` columns.

8. **major — Design Decision 1; `bin/seams.sh:print_seam_sessions`:** The existing listing loop skips records whose `session_name` is null or empty. Reusing that listing logic contradicts the requirement to list all recorded sessions for the issue.

9. **major — Goal and Design Decisions; proposed `cmd_sessions`:** The plan names `--role`, `--last`, and `--json` but defines no parsing, ordering/filter interaction, or JSON output path. In particular, the existing table projection cannot emit raw `seams.session-usage.v1` objects as required.

10. **major — Files Touched; `bin/seams.sh:usage` and `usage_full`:** The plan mentions only a dispatch entry and omits changes to both help functions. The command would remain absent from the short and full help despite an explicit acceptance requirement.

11. **major — Files Touched; `template/shared/context-commands.md` and repository `AGENTS.md`:** Editing this shared partial requires `./install.sh` and committed regenerated `build/` output, `manifest.txt`, and `checksums.txt`; none appear in the file list or verification. As submitted, the shipped prompts can remain stale or the remote-install metadata can omit the change.

12. **major — Verification:** The checks do not cover repeated records per `session_id`, duplicate names across IDs, all seven columns, unmatched `--seam` rows and flags, raw JSON, ledger byte-for-byte immutability, preserved `state`/`info` sections, or both help surfaces. They therefore cannot detect any of the plan’s principal contract violations.

13. **minor — Files Touched and Verification; `tests/sessions.bats`, `tests/run-all-scenarios.sh`:** The repository has no Bats suite or declared Bats setup, and the standard runner discovers only `tests/seams-*-scenarios.sh`; the proposed test would not run in that suite. The verification also omits the existing full scenario runner after changes to central CLI and state/info code.
