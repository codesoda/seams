REQUEST_CHANGES — The plan targets the wrong checklist item and explicitly violates the session identity, append-only, full-corpus, and state-output contracts.

1. **blocker — Front matter `checklist_ids`:** The plan declares `CH-032`, but the assigned master-plan item is `CH-031`. This binds the seam to the wrong acceptance contract.

2. **blocker — Design Decision 3 (`bin/seams.sh` `usage_ledger` / `usage_autocollect`):** Rewriting `records/usage.jsonl` in place directly violates the append-only ledger contract and the requirement that reads never mutate it. Reusing the current read path without separating `usage_autocollect` would also append during a listing read.

3. **blocker — Design Decision 4 (`bin/seams.sh` `print_seam_sessions`):** Excluding unmatched rows for `--seam` contradicts the required full-corpus output, where matches are ordered first and every unmatched row remains visible and flagged.

4. **blocker — Design Decision 2 (`bin/seams.sh` `print_seam_sessions`):** The required identity key is `session_id`, and the existing rollup actually uses `group_by(.session_id) | map(.[-1])`; the plan's claim that the rollup deduplicates by `session_name` is false. Grouping by name merges distinct sessions that share a human label and merges all null-name sessions.

5. **blocker — Design Decision 5 (`bin/seams.sh` `run_state` / `cmd_info`):** Removing the `seams state` "## Sessions" section violates the explicit compatibility requirement that both `state` and `info` retain their seam-scoped sections. Both commands currently call `print_seam_sessions`, so this is an observable regression rather than internal consolidation.

6. **major — Design Decision 1 and Goal (`bin/seams.sh` `print_seam_sessions`):** The existing yq projection contains only `session_name`, `agent_id`, `session_id`, `tokens_total`, and `cost_total`, then skips rows with no name; it has neither `role` nor `model`. Keeping that pipeline cannot produce the required seven columns or list all recorded sessions.

7. **major — Design Decision 1 / Verification (`bin/seams.sh` session-row projection):** The plan does not define `--json` as unprojected `seams.session-usage.v1` objects; reusing the current array projection would not be raw-row JSON. It also specifies no behavior or coverage for `--role`, `--last`, option composition, or JSON field preservation beyond one combined table assertion.

8. **major — Files Touched / Design Decisions (`bin/seams.sh` `usage` and `usage_full`):** The implementation steps mention only `cmd_sessions` and dispatch wiring in `bin/seams.sh`; they omit updates to both help functions required by acceptance. Updating `template/shared/context-commands.md` does not make `seams --help` or `seams help --full` document the command.

9. **major — Verification:** The proposed checks do not exercise latest-entry-per-`session_id`, duplicate names, full-corpus default output, matched-first and flagged-unmatched seam output, raw JSON, read immutability, retained `state`/`info` sections, model/role/cost columns, or either help surface. The manual eyeball check supplies no repeatable assertion for the most contract-sensitive filter.

10. **major — Files Touched / Verification (`template/shared/context-commands.md`):** This shared partial is inlined into multiple committed `build/pi/agents/*.md` files, but the plan omits those generated outputs and the required `manifest.txt` and `checksums.txt` regeneration. It also omits `./install.sh`, so the shipped prompts and remote-install metadata would remain stale.
