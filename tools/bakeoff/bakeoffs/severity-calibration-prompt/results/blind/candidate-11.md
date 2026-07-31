REQUEST_CHANGES — The plan targets the wrong checklist item and explicitly violates CH-031’s identity, retention, filtering, and compatibility contracts.

1. **blocker — Front matter `checklist_ids` / CH-031 master-plan item:** The plan declares `[CH-032]`, so its durable scope does not claim the CH-031 item it is supposed to implement.

2. **blocker — Design Decision 3 / `bin/seams.sh:usage_ledger`:** Rewriting `records/usage.jsonl` during `cmd_sessions` directly violates the append-only ledger and read-only query requirements and would destroy superseded usage records.

3. **major — Design Decision 2 / `bin/seams.sh:usage_collect` and `print_seam_sessions`:** Deduplicating by `session_name` contradicts the required latest entry per `session_id`; distinct sessions may share a human-facing name, while resumed records for one session retain the same `session_id`.

4. **major — Design Decision 4 / `bin/seams.sh:print_seam_sessions`:** Excluding nonmatching rows under `--seam` is the opposite of the required full-corpus view, which must retain unmatched rows, flag them, and order matched rows first.

5. **major — Design Decision 5 / `bin/seams.sh:run_state`, `cmd_info`, and `print_seam_sessions`:** Removing the state sessions section violates the compatibility requirement that both `seams state` and `seams info` keep their seam-scoped `## Sessions` section.

6. **major — Design Decision 1 / `bin/seams.sh`:** There is no `usage_rollup()` to extract from; the existing rollup is `print_seam_sessions()`, whose pipeline already deduplicates by `session_id` and emits only session_name, agent_id, session_id, tokens_total, and cost_total. Keeping that pipeline cannot supply the mandatory role and model columns.

7. **major — Goal and Design Decisions / `bin/seams.sh:usage_collect`:** The plan gives no contract for `--json` preserving raw `seams.session-usage.v1` row shape, and its blanket name-based dedup rule conflicts with that raw-row requirement.

8. **major — Verification:** The proposed checks do not cover latest-per-session_id behavior, all required columns, unmatched-row flagging and ordering under `--seam`, raw `--json`, standalone `--role` and `--last`, ledger byte immutability, retained state/info sections, or help output.

9. **major — Files Touched and Verification / `tests/run-all-scenarios.sh`:** The repository test runner discovers only `tests/seams-*-scenarios.sh`, so `tests/sessions.bats` would not join the existing regression suite; the plan also identifies no repository Bats dependency or CI command that runs it.

10. **minor — Design Decisions and Files Touched / `bin/seams.sh:usage`, `usage_full`:** The plan names only `cmd_sessions()` and dispatch work in `bin/seams.sh` and never specifies the required additions to both short and full help surfaces.
