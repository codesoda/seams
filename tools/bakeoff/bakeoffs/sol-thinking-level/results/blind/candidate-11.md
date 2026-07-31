REQUEST_CHANGES — The plan contradicts CH-031’s identity and core listing, filtering, immutability, compatibility, documentation, and verification contracts.

1. **blocker — Front matter `checklist_ids`: CH-031:** The plan declares `[CH-032]`, so it does not identify the CH-031 checklist item it claims to implement.

2. **blocker — Design Decision 3, `bin/seams.sh:usage_ledger`:** Rewriting `records/usage.jsonl` to compact duplicates directly violates the append-only and read-only ledger contract. The existing corpus intentionally appends a newer snapshot when a session grows and leaves consumers to select the last row per `session_id`.

3. **blocker — Design Decision 4, `bin/seams.sh:print_seam_sessions`:** Excluding nonmatching rows reverses the required `--seam` behavior: matching rows must be ordered first, while unmatched rows remain visible and flagged. The submitted design therefore makes part of the full issue corpus silently invisible.

4. **blocker — Design Decision 5, `bin/seams.sh:run_state` and `cmd_info`:** Removing the state “## Sessions” section violates the explicit compatibility requirement that both `seams state` and `seams info` retain seam-scoped sessions. The plan also does not preserve or delegate the existing `cmd_info` call to `print_seam_sessions` after the proposed extraction.

5. **blocker — Design Decisions 1–2, `bin/seams.sh:print_seam_sessions`:** `usage_rollup()` does not exist, and the actual rollup uses `group_by(.session_id) | map(.[-1])`, not `group_by(.session_name)`. Deduplicating by name merges distinct sessions that share a name and violates the required latest row per `session_id`.

6. **major — Design Decision 1 / Goal, `bin/seams.sh:print_seam_sessions`:** Keeping the existing yq pipeline cannot produce the promised columns: it emits only session_name, agent_id, session_id, tokens_total, and cost_total, omitting role and model. The plan names the desired fields but specifies no replacement projection or table contract.

7. **major — Goal and Verification, `bin/seams.sh:cmd_usage` / `usage_ledger`:** `--json` is never designed or tested, including the requirement to return raw `seams.session-usage.v1` objects rather than table projections or `seams.usage-record.v1` rows from the same ledger. The plan also gives no ordering/selection contract for applying `--role` and `--last` after latest-per-session reduction.

8. **major — Files Touched, `bin/seams.sh:usage` and `usage_full`:** Neither help surface is in scope even though CH-031 explicitly requires both to document `seams sessions`. Adding only a dispatch entry and agent-facing context documentation leaves the CLI’s short and full help incomplete.

9. **major — Files Touched / Verification, `template/shared/context-commands.md`, `build.sh`, and `install.sh`:** A shared partial change must be rebuilt and shipped with regenerated `build/pi/agents/*`, `manifest.txt`, and `checksums.txt`; the plan lists none of those outputs and never runs `./install.sh`. As submitted, the committed distribution can remain out of sync with the template source.

10. **major — Verification, `tests/run-all-scenarios.sh` and `tests/seams-route-scenarios.sh`:** `tests/sessions.bats` is outside the repository’s discovered `tests/seams-*-scenarios.sh` harness, so the proposed test is not run by the full scenario suite. Its two assertions also omit duplicate session IDs, same-name distinct sessions, all required columns, raw JSON, matched-first/flagged-unmatched seam behavior, ledger byte invariance, state/info preservation, and both help surfaces.
