REQUEST_CHANGES — The plan contradicts multiple CH-031 acceptance criteria and is based on a nonexistent rollup function.

1. **blocker — Front matter `checklist_ids`: CH-031:** The submitted plan declares `[CH-032]`, so its artifact identity does not cover the CH-031 checklist item it claims to implement.

2. **blocker — Design Decision 2; `bin/seams.sh:print_seam_sessions`:** Deduplicating with `group_by(.session_name)` violates the required latest-entry-per-`session_id` contract; the existing implementation correctly groups by `.session_id`, so this decision would also regress distinct sessions that share a name.

3. **blocker — Design Decision 3; `bin/seams.sh:usage_ledger`, `usage_autocollect`, and `usage_collect`:** Rewriting `records/usage.jsonl` during listing directly violates the append-only, read-never-mutates contract. The plan also fails to account for the existing `print_seam_sessions` read path calling `usage_autocollect`, which can append through `usage_collect`.

4. **blocker — Design Decision 4; `bin/seams.sh:print_seam_sessions`:** Excluding unmatched rows under `--seam` violates the required full-corpus behavior: matched rows must be ordered first while unmatched rows remain visible and flagged.

5. **blocker — Design Decision 5; `bin/seams.sh:run_state` and `cmd_info`:** Removing the state "## Sessions" section violates the explicit requirement that both `seams state` and `seams info` retain their seam-scoped sections.

6. **blocker — Design Decision 1; `bin/seams.sh`:** There is no `usage_rollup()` to extract from; session listing is implemented by `print_seam_sessions()`, while `cmd_usage()` records or collects usage. This falsifies the plan's load-bearing implementation premise.

7. **blocker — Goal and Design Decision 1; `bin/seams.sh:print_seam_sessions`:** Reusing the existing pipeline cannot produce the required table: it emits only session name, agent ID, truncated session ID, tokens, and cost, with no role or model fields and no required column headings. The plan does not specify the exact `session_name`, `role`, `agent_id`, `session_id`, `model`, `tokens_total`, and `cost_total` output contract.

8. **blocker — Goal; `bin/seams.sh:print_seam_sessions`:** `--json` is only named, with no design ensuring untransformed `seams.session-usage.v1` rows; the proposed existing pipeline instead projects each row into five display fields.

9. **major — Goal and Design Decisions; `bin/seams.sh` dispatch:** The plan provides no parsing, ordering, or interaction semantics for `--role` and `--last`; no existing `sessions` command supplies those behaviors.

10. **major — Files Touched/Design Decisions; `bin/seams.sh:usage` and `usage_full`:** Both help functions currently omit `sessions`, but the plan specifies only `cmd_sessions()` and a dispatch entry for `bin/seams.sh`, not the acceptance-required short and full help updates.

11. **major — Verification:** The tests do not cover latest-per-`session_id` deduplication, every required table column, `--seam` matched-first/unmatched-flagged behavior, raw JSON rows, read immutability, retained state/info sections, or either help surface. The manual `--seam` eyeball cannot detect these contract regressions deterministically.
