REQUEST_CHANGES — The plan directly violates CH-031’s identity, data-retention, corpus-visibility, deduplication, and compatibility contracts and does not cover the required CLI surface.

1. **blocker — Front matter `checklist_ids`: CH-032 vs. master-plan CH-031.** The plan is registered against the wrong checklist item, so its records cannot establish completion of CH-031.

2. **blocker — Design Decision 3; `bin/seams.sh:usage_ledger`, `usage_autocollect`, and `print_seam_sessions`.** Rewriting `records/usage.jsonl` to delete superseded rows directly violates the append-only and read-only-read contracts; retaining the current rollup behavior would also let a listing append through `print_seam_sessions` → `usage_autocollect` → `usage_collect`. This destroys historical raw rows and makes a read mutate the ledger.

3. **blocker — Design Decision 4 (`--seam`).** Excluding nonmatching names is the opposite of the required full-corpus output with matches first and unmatched rows retained and flagged. The proposed behavior makes sessions silently invisible.

4. **blocker — Design Decision 5; `bin/seams.sh:run_state`, `cmd_info`, and `print_seam_sessions`.** Removing the `seams state` “## Sessions” section violates the explicit compatibility requirement that both `state` and `info` retain their seam-scoped sections.

5. **major — Design Decision 2; `bin/seams.sh:print_seam_sessions`.** Deduplicating by `session_name` violates the required latest row per `session_id` and would collapse distinct sessions that reuse a name. The existing pipeline already uses `group_by(.session_id) | map(.[-1])`, contrary to the plan’s claimed extraction rule.

6. **major — Design Decision 1; `bin/seams.sh`.** There is no `usage_rollup()` symbol to extract from; the existing implementation is `print_seam_sessions()`. Its retained five-field pipeline emits session_name, agent_id, session_id, tokens_total, and cost_total, so “keeping the same yq pipeline” cannot supply the required role and model columns.

7. **major — Goal and Design Decisions; required `--role`, `--last`, and `--json` behavior.** The plan gives no selection or ordering rule for `--last` and no path that emits unmodified `seams.session-usage.v1` objects for `--json`; the only specified implementation is the transformed table pipeline. Verification exercises only a combined role/last table case and never checks raw JSON or either option independently.

8. **major — Files Touched and dispatch/help work; `bin/seams.sh:usage` and `usage_full`.** The plan specifies only a dispatch entry and does not specify either required help-text update. Editing `template/shared/context-commands.md` does not document the command in the CLI’s `usage` and `usage_full` surfaces.

9. **major — Files Touched; `template/shared/context-commands.md` and the repository prompt build pipeline.** A shared-partial change requires regenerated committed `build/` outputs plus `manifest.txt` and `checksums.txt`, but none are in scope and `./install.sh` is absent from verification. The shipped prompt artifact would therefore remain stale.

10. **major — Files Touched and Verification; `tests/sessions.bats` vs. `tests/run-all-scenarios.sh`.** The repository runner discovers only `tests/seams-*-scenarios.sh`, so the proposed Bats file is outside the full-suite gate. The listed checks also omit latest-per-session-id fixtures, duplicate names, unmatched seam rows and flags, role/model columns, ledger byte identity, retained state/info sections, both help surfaces, and raw JSON fidelity.
