REQUEST_CHANGES — The plan targets the wrong checklist item and explicitly violates the required identity, ledger, seam-filter, and state-output contracts.

1. **blocker — Front matter `checklist_ids`: CH-031 master-plan item:** The plan declares `[CH-032]`, so the artifact is not traceable to the CH-031 work it claims to implement.

2. **blocker — Design Decision 3 (`Ledger hygiene`) / `bin/seams.sh:usage_ledger`:** Rewriting `records/usage.jsonl` to compact duplicates directly violates the append-only ledger and read-without-mutation requirements. The plan classifies this write as a read-path change despite making listing destructive.

3. **blocker — Design Decision 4 (`--seam` filter):** Excluding unmatched rows is the inverse of the acceptance contract, which requires the full corpus to remain visible with matched rows first and unmatched rows flagged.

4. **blocker — Design Decision 5 (`Simplify seams state`) / `bin/seams.sh:run_state`, `cmd_info`, `print_seam_sessions`:** Removing the state `## Sessions` section violates the explicit requirement that both `seams state` and `seams info` retain their seam-scoped sections. Both commands currently delegate that section to `print_seam_sessions`.

5. **major — Design Decision 2 (`Dedup rule`) / `bin/seams.sh:print_seam_sessions`:** Deduplicating by `session_name` violates the required latest-entry-per-`session_id` identity and can collapse distinct sessions sharing a human-facing name. The existing rollup already uses `group_by(.session_id) | map(.[-1])`, contrary to the plan's proposed rule.

6. **major — Design Decision 1 (`Extract from the existing rollup`) / `bin/seams.sh`:** `usage_rollup()` does not exist; the current listing implementation is `print_seam_sessions()`, while `cmd_usage()` records or collects usage. The cited extraction point and claimed existing pipeline are therefore not implementable as written.

7. **major — Goal and Design Decision 1 / `bin/seams.sh:print_seam_sessions`:** Reusing the current pipeline does not establish the required seven-column output: it extracts only session_name, agent_id, session_id, tokens_total, and cost_total, omitting role and model. The plan also gives no raw-object path for `--json`; the cited pipeline reshapes records rather than emitting raw `seams.session-usage.v1` rows.

8. **major — Files Touched and Design Decisions / `bin/seams.sh:usage`, `usage_full`:** No help-text change is planned for either command index, although acceptance requires both `usage` and `usage_full` to document `sessions`. Updating `template/shared/context-commands.md` does not satisfy CLI help.

9. **major — Goal and Verification (`--role`, `--last`, `--json`):** The plan names these options but specifies no selection/order semantics and never verifies `--json` schema preservation. A single combined `--last --role` assertion cannot show that either option works independently or composes with `--seam` and JSON output.

10. **major — Verification / `tests/sessions.bats`:** The proposed checks omit latest-per-session-id behavior, same-name distinct sessions, required role/model columns, full-corpus seam ordering and flags, ledger byte-for-byte immutability, retained state/info sections, and both help surfaces. The manual `--seam` eyeball follows the plan's rejected exclusion semantics and cannot validate the acceptance contract.
