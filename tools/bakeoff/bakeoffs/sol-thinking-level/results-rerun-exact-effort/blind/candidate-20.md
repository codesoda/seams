REQUEST_CHANGES — The plan targets the wrong checklist item and directly violates the append-only, corpus-visibility, deduplication, and retained-rollup contracts.

1. **blocker — Front matter `checklist_ids`:** The plan declares `CH-032`, but this seam is for CH-031. The submitted artifact therefore does not track the checklist item it claims to implement.

2. **blocker — Design Decision 3 / `bin/seams.sh:usage_ledger`:** Rewriting `records/usage.jsonl` during `cmd_sessions` is a read-time mutation of a ledger required to remain append-only and unmodified by reads. Calling the compaction “ledger hygiene” does not change the data-loss contract violation.

3. **blocker — Design Decision 4 / `bin/seams.sh:print_seam_sessions`:** Excluding nonmatching rows contradicts the required `--seam` behavior: matching is an ordering/flagging overlay on the full issue corpus, and unmatched rows must remain visible. The proposed manual verification even eyeballs this contract without asserting visibility or flags.

4. **blocker — Design Decision 5 / `bin/seams.sh:run_state` and `cmd_info`:** Removing the `seams state` Sessions section directly violates the requirement that both `state` and `info` retain their seam-scoped sections. The current functions both call `print_seam_sessions`, so this is an explicit regression rather than cleanup.

5. **major — Design Decision 2 / `bin/seams.sh:print_seam_sessions`:** Deduplicating by `session_name` violates the latest-entry-per-`session_id` rule and contradicts the existing pipeline, which uses `group_by(.session_id) | map(.[-1])`. Distinct sessions sharing a name would collapse, while one renamed session could appear more than once.

6. **major — Design Decision 1 / `bin/seams.sh:print_seam_sessions`:** Keeping the current yq pipeline cannot produce the required columns: it emits only session_name, agent_id, session_id, tokens_total, and cost_total, omitting role and model. The verification also never asserts role or model columns.

7. **major — Goal and Design Decisions:** The plan names `--role`, `--last`, and `--json` but defines no parsing, filter ordering, `--last` scope, or raw-row JSON contract. In particular, nothing states that JSON preserves complete `seams.session-usage.v1` rows rather than the table projection.

8. **major — Design Decision 1 / `bin/seams.sh`:** `usage_rollup()` does not exist, so the stated extraction source is false. The existing session rollup is `print_seam_sessions()`; `cmd_usage`, `usage_autocollect`, and `usage_ledger` are separate existing symbols with different responsibilities.

9. **major — Files Touched and Design Decision 1 / `bin/seams.sh:usage` and `usage_full`:** The plan specifies only a command function and dispatch entry, while both help surfaces currently omit `sessions`. The required short and full help documentation is therefore absent from the planned work.

10. **major — Verification:** The checks do not cover latest-per-session-id behavior, same-name distinct sessions, seam match-first/unmatched-flagged output, independent `--role` and `--last` behavior, raw `--json`, ledger byte immutability, retained `state`/`info` sections, or either help surface. A combined `--last --role` assertion and an eyeball test cannot establish those independent contracts.

11. **major — Files Touched and Verification / `tests/run-all-scenarios.sh`:** `tests/sessions.bats` is not discovered by the repository test runner, which executes only `tests/seams-*-scenarios.sh`, and the repository has no existing Bats suite. The proposed regression coverage therefore sits outside the project’s full-suite harness.

12. **major — Files Touched / `AGENTS.md` prompt-build workflow:** Editing `template/shared/context-commands.md` fans out into generated `build/pi/agents/*.md` files and requires regeneration of `manifest.txt` and `checksums.txt` through `./install.sh`. Those shipped artifacts and that verification step are missing, so remote installs would not receive a synchronized command description.
