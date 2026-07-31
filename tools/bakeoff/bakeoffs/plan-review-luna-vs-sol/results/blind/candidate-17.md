REQUEST_CHANGES — The plan explicitly violates CH-031’s identity, visibility, immutability, output, and compatibility contracts.

1. **blocker — Front matter `checklist_ids`:** The plan declares `[CH-032]`, but the assigned checklist item is CH-031. This misbinds the seam to a different unit of work.

2. **blocker — Design Decisions 2 (`bin/seams.sh:print_seam_sessions`):** Deduplicating by `.session_name` contradicts the required latest row per `session_id`; distinct sessions may share a name, and unnamed sessions would collapse together. The existing code correctly uses `group_by(.session_id) | map(.[-1])`, so “keeping the same yq pipeline” also contradicts this decision.

3. **blocker — Design Decisions 3 (`bin/seams.sh:usage_ledger`, `usage_autocollect`, `print_seam_sessions`):** Rewriting `records/usage.jsonl` in place violates both append-only storage and the requirement that reads never mutate the ledger. Reusing `print_seam_sessions` without separating collection also preserves its read-time `usage_autocollect` call, which can append records.

4. **blocker — Design Decisions 4:** Excluding nonmatching rows under `--seam` is the opposite of CH-031’s full-corpus contract, which requires matched rows first and unmatched rows retained and flagged. The proposed behavior makes sessions silently invisible.

5. **blocker — Design Decisions 5 (`bin/seams.sh:run_state`, `cmd_info`, `print_seam_sessions`):** Removing the state “## Sessions” section directly violates the requirement that both `seams state` and `seams info` retain seam-scoped sections. The plan also gives no delegation mode that preserves those callers’ scoped behavior while `seams sessions --seam` retains and flags unmatched rows.

6. **blocker — Goal and Design Decisions 1 (`bin/seams.sh:print_seam_sessions`):** The reused pipeline emits only session name, agent id, session id, token total, and cost total; it has no role or model fields and no seven-column table contract. CH-031 requires `session_name`, `role`, `agent_id`, `session_id`, `model`, `tokens_total`, and `cost_total` columns.

7. **major — Goal / Design Decisions:** No design specifies `--role` matching, how `--last` determines recency after deduplication, option composition, or schema-preserving `--json` output. The existing pipeline converts records to positional display fields, so it cannot provide raw `seams.session-usage.v1` objects as submitted.

8. **major — Design Decisions 1 (`bin/seams.sh`):** `usage_rollup()` does not exist; the current listing implementation is `print_seam_sessions()`, called by `run_state` and `cmd_info`. The extraction plan therefore names the wrong source symbol and does not account for its two live callers.

9. **major — Files Touched / Verification (`bin/seams.sh:usage`, `usage_full`):** The plan includes neither changes nor assertions for the short and full help indexes. CH-031 explicitly requires both help surfaces to document `sessions`.

10. **major — Files Touched / Verification (`template/shared/context-commands.md`):** Changing a shared template requires `./install.sh` and committed regenerated `build/` output, `manifest.txt`, and `checksums.txt`; none appears in the file list or verification. The submitted scope would leave shipped prompts and remote-install metadata stale.

11. **major — Verification (`tests/run-all-scenarios.sh`, `tests/seams-route-scenarios.sh`):** `tests/sessions.bats` is not discovered by the repository harness, which runs only `tests/seams-*-scenarios.sh`, and no regression run covers the existing state/info session assertions. The two proposed happy-path checks omit same-name/different-id deduplication, unnamed sessions, ledger byte immutability, full-corpus seam ordering and flags, standalone role/last behavior, raw JSON fields, required columns, preserved state/info sections, and help text.
