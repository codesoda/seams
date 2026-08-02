REQUEST_CHANGES — The plan directly violates the full-corpus, append-only, deduplication, and retained-read-surface contracts and does not cover several required command behaviors.

1. **blocker — Design Decision 4 (`--seam` filter); CH-031 acceptance and `bin/seams.sh:print_seam_sessions`.** Excluding unmatched rows violates the requirement that `--seam` filter on top of the full corpus, place matches first, and retain every unmatched row with a flag; the proposed behavior makes sessions silently invisible.

2. **blocker — Design Decision 3 (Ledger hygiene); `bin/seams.sh:usage_ledger`, `usage_collect`, and `usage_autocollect`.** Rewriting `records/usage.jsonl` on a listing read violates both append-only storage and the explicit prohibition on mutation by reads. Reusing the current read helper without addressing its `usage_autocollect` call would also append during `sessions`, `state`, or `info` reads.

3. **major — Design Decision 2 (Dedup rule); `bin/seams.sh:usage_collect` and `print_seam_sessions`.** The corpus records refreshed totals as later rows for the same `session_id`, and the existing consumer correctly uses `group_by(.session_id) | map(.[-1])`; grouping by `session_name` would collapse distinct sessions that share a name and fail latest-entry-per-`session_id` acceptance.

4. **major — Design Decision 1 (Extract from the existing rollup); `bin/seams.sh:cmd_usage` and `print_seam_sessions`.** No `usage_rollup()` function exists: `cmd_usage` records or collects usage, while the current listing pipeline is in `print_seam_sessions`. The plan therefore names a nonexistent extraction source and does not account for the actual helper shared by `state` and `info`.

5. **major — Design Decision 5 (Simplify `seams state`); `bin/seams.sh:run_state`, `cmd_info`, and `print_seam_sessions`.** Removing the state section contradicts the requirement that both `seams state` and `seams info` retain their seam-scoped `## Sessions` sections. The current code calls `print_seam_sessions` from both surfaces, so this is an observable regression rather than deduplication of an internal path.

6. **major — Goal and Design Decision 1; `bin/seams.sh:print_seam_sessions`.** The promised table requires `session_name`, `role`, `agent_id`, `session_id`, `model`, `tokens_total`, and `cost_total`, but the proposed reuse of the current five-field pipeline has no `role` or `model` and truncates the session id in presentation. The verification checks only `agent_id`, so the required column contract is neither designed nor proven.

7. **major — Goal (`--role`, `--last`, `--json`) and Design Decisions.** The plan supplies no selection/order semantics for `--last` and no JSON path that emits raw `seams.session-usage.v1` objects; reusing the mapped table pipeline cannot preserve raw rows. A single combined `--last --role` assertion does not establish either standalone filter or raw JSON behavior.

8. **major — Verification; CH-031 acceptance and `tests/seams-route-scenarios.sh:scenario_session_rollup`.** The listed checks omit same-name distinct sessions, refreshed rows for one session ID, match-first/flagged-unmatched seam output, ledger byte stability, raw JSON fidelity, all required columns, retained state/info sections, and both help surfaces. The manual eyeball explicitly exercises the plan's rejected exclusion semantics and cannot close these gaps.

9. **major — Files Touched (`template/shared/context-commands.md`); repository prompt build pipeline.** A shared-template edit fans out into committed `build/pi/agents` output and requires regenerated `manifest.txt` and `checksums.txt`, but those artifacts and the required install/build verification are absent from the plan. Shipping only the template edit leaves distributed prompts and remote-install integrity metadata stale.

10. **minor — Front matter `checklist_ids`.** The plan claims CH-031 but declares `[CH-032]`, so its artifact metadata does not identify the checklist item being implemented.

11. **minor — Files Touched and Verification; `bin/seams.sh:usage` and `usage_full`.** CH-031 requires both help surfaces to document `sessions`, but the plan never names or verifies either help-text change.

12. **minor — Files Touched `tests/sessions.bats`; `tests/run-all-scenarios.sh`.** The repository runner discovers only `tests/seams-*-scenarios.sh`, and the plan adds no Bats integration, so the proposed test is outside the aggregate suite.
