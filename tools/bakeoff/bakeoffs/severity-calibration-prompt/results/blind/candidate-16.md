REQUEST_CHANGES — The plan contradicts the command’s identity, corpus, deduplication, immutability, output, and compatibility contracts.

1. **blocker — Front matter `checklist_ids`:** The plan declares `[CH-032]`, but seam 0003 is assigned CH-031. This contradicts the master-plan checklist item the seam must implement.

2. **blocker — Design Decision 1; `bin/seams.sh`:** `usage_rollup()` does not exist. The current listing code is `print_seam_sessions()`, while `cmd_usage()` records or collects usage; the stated extraction point is a false load-bearing code claim.

3. **blocker — Design Decision 2; `bin/seams.sh:print_seam_sessions`:** The plan changes deduplication to `group_by(.session_name)`, but acceptance requires the latest record per `session_id`, and the existing pipeline correctly groups by `.session_id`. Distinct sessions that share a name would be silently collapsed.

4. **blocker — Design Decisions 1 and 3; `bin/seams.sh:usage_autocollect` / `usage_ledger`:** Rewriting `records/usage.jsonl` in place violates its append-only contract, and lifting the current read path also retains `usage_autocollect()`, which can append during `state`, `info`, or `sessions` reads. The plan therefore violates both “append-only” and “never mutated by reads.”

5. **blocker — Design Decision 4:** Excluding nonmatching rows under `--seam` is the opposite of the required full-corpus view. Matched rows must be ordered first while unmatched rows remain visible and flagged.

6. **blocker — Design Decision 5; `bin/seams.sh:run_state` / `cmd_info`:** Removing the `## Sessions` section from `seams state` directly violates the requirement that both `state` and `info` retain their seam-scoped sections.

7. **blocker — Goal and Design Decision 1; `bin/seams.sh:print_seam_sessions`:** The promised unchanged yq pipeline emits only `session_name`, `agent_id`, `session_id`, `tokens_total`, and `cost_total`; it drops `role` and `model` and flattens records, so it cannot produce all required table columns or raw `seams.session-usage.v1` JSON rows.

8. **major — Goal / Design Decisions:** The plan gives no contract for `--role`, `--last`, or `--json`, including their ordering and composition after latest-per-session deduplication. The only flag-specific automated case combines `--last` and `--role`, so independent failures and raw-row fidelity are unchecked.

9. **major — Files Touched / help text; `bin/seams.sh:usage` and `usage_full`:** The plan specifies only a dispatch entry and agent-facing template documentation; it never specifies the acceptance-required additions to either CLI help function. Both functions currently omit `sessions`.

10. **major — Files Touched / Verification; `template/shared/context-commands.md` and `build.sh`:** This shared partial is inlined into shipped `build/pi/agents/*.md`, but the plan omits regenerated build outputs and the required `./install.sh` regeneration of `manifest.txt` and `checksums.txt`. Editing only the template leaves shipped prompts and download checksums stale.

11. **major — Verification; `tests/run-all-scenarios.sh`:** The proposed `tests/sessions.bats` is not discovered by the repository runner, which executes only `tests/seams-*-scenarios.sh`. The listed checks also omit same-name/different-ID sessions, resumed-session latest selection, unmatched-row flags and ordering, ledger byte immutability, `role`/`model` columns, raw JSON schema fields, retained `state`/`info` sections, and both help surfaces.
