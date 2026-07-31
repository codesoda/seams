REQUEST_CHANGES — The plan directly contradicts CH-031’s identity, corpus, immutability, filtering, deduplication, output, and compatibility contracts, and its verification cannot detect those failures.

1. **blocker — Front matter `checklist_ids` / CH-031 acceptance.** The plan declares `[CH-032]` for work explicitly assigned to CH-031, so checklist traceability and derived progress would credit the wrong requirement.

2. **blocker — Design Decision 3 and `bin/seams.sh:usage_autocollect`.** Rewriting `records/usage.jsonl` to compact duplicates violates the append-only and read-does-not-mutate contract; retaining the existing read path also remains mutating because `print_seam_sessions` calls `usage_autocollect`, which can append collected rows.

3. **blocker — Design Decision 4 / `bin/seams.sh:print_seam_sessions`.** Excluding nonmatching rows under `--seam` violates the required full-corpus output, matched-first ordering, and explicit flagging of unmatched rows.

4. **blocker — Design Decision 5 / `bin/seams.sh:run_state` and `cmd_info`.** Removing the state “## Sessions” section violates the requirement that both `seams state` and `seams info` retain seam-scoped session sections; both commands currently call `print_seam_sessions`.

5. **blocker — Design Decision 2 / `bin/seams.sh:print_seam_sessions`.** CH-031 requires the latest row per `session_id`, and the existing implementation already uses `group_by(.session_id) | map(.[-1])`; grouping by `session_name` would collapse distinct sessions that reused a name and fail to collapse renamed records for one session.

6. **blocker — Goal and Design Decision 1 / `bin/seams.sh:print_seam_sessions`.** The existing projection contains only session name, agent ID, session ID, tokens, and cost, and it truncates the session ID; keeping that pipeline cannot produce the required `role` and `model` columns or a complete seven-column listing.

7. **major — Design Decision 1 / `bin/seams.sh`.** `usage_rollup()` does not exist; the current rollup is `print_seam_sessions()`, while `cmd_usage()` implements collection and manual usage recording. The plan’s stated extraction point is therefore not an implementable code anchor.

8. **major — Goal, Design Decisions, and Verification.** The plan gives no parsing, ordering, or output contract for `--role`, `--last`, or `--json`, and never verifies that JSON emits raw `seams.session-usage.v1` objects after latest-per-session deduplication. The single combined `--last --role` assertion cannot establish either option independently.

9. **major — Files Touched / `bin/seams.sh:usage` and `usage_full`.** Neither design nor verification updates the short and full CLI help, although CH-031 explicitly requires both help surfaces to document `sessions` and its options.

10. **major — Files Touched / `template/shared/context-commands.md`.** This shared partial is inlined into shipped `build/pi/agents/*.md`; the plan omits the generated outputs, `manifest.txt`, `checksums.txt`, and the required `./install.sh` regeneration, so the documented command would not reach shipped agent prompts.

11. **major — Verification / repository test harness.** The repository runs `tests/seams-*-scenarios.sh` through `tests/run-all-scenarios.sh`, contains no Bats setup, and would not discover `tests/sessions.bats`; the proposed verification is therefore outside the established suite. It also omits assertions for duplicate IDs, duplicate names, all required columns, seam match ordering and flags, ledger byte stability, state/info retention, help text, and raw JSON rows.
