REQUEST_CHANGES — The plan targets the wrong checklist item and directly contradicts the session identity, corpus visibility, ledger immutability, and compatibility requirements.

1. **blocker — Front matter `checklist_ids`: master-plan item CH-031.** The plan declares `[CH-032]`, so its durable scope does not claim the CH-031 item it is supposed to implement.

2. **blocker — Design Decision 2; `bin/seams.sh:print_seam_sessions`.** The required identity is `session_id`, and the existing pipeline already uses `group_by(.session_id) | map(.[-1])`; changing this to `group_by(.session_name)` collapses distinct sessions that reuse a name and can emit multiple rows for one renamed session.

3. **blocker — Design Decision 3; `bin/seams.sh:usage_ledger` / `usage_autocollect`.** Rewriting `records/usage.jsonl` to remove rows violates both the append-only ledger contract and the prohibition on read-side mutation. The proposed extraction also fails to address that the existing read helper calls `usage_autocollect`, which can append during `state` and `info` reads.

4. **blocker — Design Decision 4 (`--seam`).** Excluding unmatched rows is the inverse of the required full-corpus behavior: matched rows must sort first while unmatched rows remain visible and flagged.

5. **blocker — Design Decision 5; `bin/seams.sh:run_state`.** Removing `state`'s `## Sessions` section violates the explicit compatibility requirement that both `seams state` and `seams info` retain their seam-scoped session section.

6. **major — Design Decision 1; `bin/seams.sh`.** There is no `usage_rollup()` symbol to extract from; the existing implementation is `print_seam_sessions()`, called by `run_state()` and `cmd_info()`. The plan's stated implementation starting point therefore does not exist.

7. **major — Goal and Design Decision 1; `bin/seams.sh:print_seam_sessions`.** The existing “same yq pipeline” emits only session name, agent id, session id, tokens, and cost; it omits the required `role` and `model` columns. The plan does not specify a replacement table projection or headings that cover all seven required columns.

8. **major — Goal/Verification (`--role`, `--last`, `--json`).** The plan defines no argument semantics, ordering interaction, or raw-output behavior for these options, and its sole combined `--last --role` assertion cannot establish either filter independently. In particular, nothing requires `--json` to return unprojected `seams.session-usage.v1` rows after latest-per-`session_id` selection.

9. **major — Files Touched/Design; `bin/seams.sh:usage` and `usage_full`.** Both help surfaces currently omit `sessions`, while the plan only specifies `cmd_sessions()` and a dispatch entry. The acceptance-required short and full help changes are unstated and unverified.

10. **major — Verification; `tests/run-all-scenarios.sh` and `tests/seams-route-scenarios.sh:scenario_session_rollup`.** The proposed Bats file is not discovered by the repository's `tests/seams-*-scenarios.sh` runner, and the plan does not update the existing session-rollup coverage. Its checks omit latest-per-session deduplication, complete columns, full-corpus `--seam` ordering/flags, raw JSON, ledger byte immutability, retained `state`/`info` sections, and both help surfaces.

11. **major — Files Touched/Verification; `template/shared/context-commands.md`.** This shared partial is inlined into multiple shipped agent prompts, but the plan omits the regenerated `build/pi/agents/*.md`, `manifest.txt`, and `checksums.txt` artifacts and omits the required `./install.sh` regeneration check. Shipping only the template edit leaves installed agents and remote-install metadata stale.
