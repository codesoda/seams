REQUEST_CHANGES — The plan directly violates the session identity, append-only, seam-filter, and state/info contracts and leaves required command surfaces unplanned and unverified.

1. **blocker — Front matter `checklist_ids` / CH-031 master-plan item:** The plan declares `[CH-032]`, so it is not a plan for the assigned CH-031 checklist item.

2. **blocker — Design Decision 3 / `bin/seams.sh:usage_ledger`, `usage_collect`:** Rewriting `records/usage.jsonl` during `seams sessions` violates the acceptance requirement that the ledger remain append-only and that reads never mutate it. It also destroys the successive snapshots that `usage_collect` intentionally appends for grown sessions.

3. **blocker — Design Decision 2 / `bin/seams.sh:print_seam_sessions`:** Deduplicating by `session_name` contradicts the required latest entry per `session_id`; distinct sessions may share a human-facing name, while repeated records for one resumed session must collapse by ID. The existing code already uses `group_by(.session_id) | map(.[-1])`, contrary to the plan's proposed rule.

4. **blocker — Design Decision 4 / CH-031 `--seam` contract:** Excluding unmatched rows is the opposite of the required full-corpus view, where matches are ordered first and every unmatched row remains visible and flagged.

5. **blocker — Design Decision 5 / `bin/seams.sh:run_state`, `cmd_info`, `print_seam_sessions`:** Removing the state section violates the explicit requirement that both `seams state` and `seams info` retain their seam-scoped `## Sessions` output. Both commands currently call `print_seam_sessions`.

6. **major — Design Decision 1 / `bin/seams.sh`:** The cited `usage_rollup()` function does not exist; the current listing implementation is `print_seam_sessions()`, while `cmd_usage()` records or collects usage. The stated extraction point therefore cannot be followed as written.

7. **major — Goal and Design Decision 1 / `bin/seams.sh:print_seam_sessions`:** Keeping the existing yq pipeline cannot produce the required table: it emits only session name, agent ID, session ID, token total, and cost total, omitting `role` and `model`. The plan also does not specify column headers or the required `tokens_total` and `cost_total` field names.

8. **major — Goal and Verification / `--role`, `--last`, `--json`:** These options appear only as a feature list; the plan defines neither option parsing and interaction order nor the ordering key for `--last`, and it never specifies that `--json` must emit unprojected `seams.session-usage.v1` objects. The single combined `--last --role` assertion cannot establish any of those contracts.

9. **major — Files Touched / `bin/seams.sh:usage`, `usage_full`:** The plan never calls for updating either help function, although CH-031 requires both short and full help to document `sessions`; updating `template/shared/context-commands.md` is not CLI help.

10. **major — Files Touched and Verification / `template/shared/context-commands.md`, `build.sh`, `install.sh`:** This shared partial is inlined into multiple committed `build/pi/agents/*.md` files, but the plan omits the generated outputs and the required `./install.sh` regeneration of distribution metadata and checksums. A template-only edit would leave shipped prompts and `checksums.txt` stale.

11. **major — Verification / `tests/run-all-scenarios.sh`:** The proposed `tests/sessions.bats` is not discovered by the repository's `tests/seams-*-scenarios.sh` runner, and the repository has no Bats harness or dependency. The plan supplies no full-suite command that would exercise the new test with existing state/info coverage.

12. **major — Verification:** The proposed checks omit same-name distinct sessions, repeated records for one `session_id`, matched-first/unmatched-flagged seam output, every required table column, raw JSON shape, ledger byte-for-byte immutability, retained state/info sections, and short/full help. The manual eyeball check supplies no reproducible evidence for those acceptance criteria.
