REQUEST_CHANGES — The plan contradicts multiple core CH-031 contracts and omits executable coverage for the remaining command surface.

1. **blocker — Front matter `checklist_ids`:** The plan declares `[CH-032]`, but this seam is assigned CH-031. The artifact therefore does not claim the checklist item it is supposed to implement.

2. **blocker — Design Decision 3; `bin/seams.sh:usage_ledger` / `usage_autocollect`:** Rewriting `records/usage.jsonl` during listing directly violates the append-only, read-never-mutates contract. The plan also does not address that the existing `print_seam_sessions` read path calls `usage_autocollect`, which can append to the same ledger.

3. **blocker — Design Decision 4:** Excluding nonmatching sessions violates `--seam`'s full-corpus contract. The plan provides neither matched-first ordering nor the required flag on unmatched rows.

4. **blocker — Design Decision 5; `bin/seams.sh:run_state` / `cmd_info`:** Removing the state `## Sessions` section violates the requirement that both `seams state` and `seams info` retain their seam-scoped sections. Both commands currently delegate to `print_seam_sessions`.

5. **blocker — Design Decision 2; `bin/seams.sh:print_seam_sessions`:** Deduplicating by `session_name` can collapse distinct `session_id` values and fails the required latest-entry-per-`session_id` identity rule. The existing pipeline actually uses `group_by(.session_id) | map(.[-1])`, so the plan's claim about the current rollup is false.

6. **major — Design Decision 1; `bin/seams.sh`:** The cited `usage_rollup()` function does not exist; the current listing implementation is `print_seam_sessions()`. An extraction plan anchored to a nonexistent symbol does not identify the actual call sites in `run_state` and `cmd_info` that must remain compatible.

7. **major — Goal and Design Decision 1; `bin/seams.sh:print_seam_sessions`:** Keeping the same yq pipeline cannot produce the accepted columns: its row shape contains only `session_name`, `agent_id`, `session_id`, `tokens_total`, and `cost_total`, with no `role` or `model`. The plan specifies no replacement row shape or headers for all seven required columns.

8. **major — Goal / Design Decisions:** The plan names `--role`, `--last`, and `--json` but specifies no parsing, ordering, or composition semantics for them. In particular, it does not require `--json` to emit unprojected `seams.session-usage.v1` objects rather than the table pipeline's flattened values.

9. **major — Files Touched / Verification; `bin/seams.sh:usage` and `usage_full`:** Neither help function currently mentions `sessions`, and the plan does not identify or verify either required help update. A dispatch entry alone does not satisfy the documented-command acceptance criterion.

10. **major — Files Touched; `template/shared/context-commands.md` and repository build policy:** This shared partial is inlined into multiple `build/pi/agents/*.md` outputs, but the plan omits `./install.sh` and the required regenerated `build/` files, `manifest.txt`, and `checksums.txt`. Shipping only the template edit leaves distributed prompts stale.

11. **major — Verification / `tests/sessions.bats`; `tests/run-all-scenarios.sh`:** The repository's test runner discovers only `tests/seams-*-scenarios.sh`, so the proposed Bats file is not part of the standard suite. The two listed assertions also omit latest-per-session-id behavior, unmatched-row flags and ordering, ledger byte immutability, raw JSON schema, role/model columns, retained state/info sections, and both help surfaces.

12. **minor — Risks:** Calling this a read-path change while explicitly performing in-place ledger compaction is internally inconsistent. The “Low” rating does not account for destructive telemetry loss or compatibility changes to state output.
