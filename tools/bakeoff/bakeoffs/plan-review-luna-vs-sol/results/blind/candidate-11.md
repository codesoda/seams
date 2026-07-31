REQUEST_CHANGES — The plan contradicts CH-031’s identity, ledger, deduplication, visibility, and state contracts and omits required help and verification work.

1. **blocker — Front matter `checklist_ids`.** The plan declares `[CH-032]`, but this seam is assigned CH-031; implementing it would leave the claimed checklist item outside the seam’s declared scope.

2. **blocker — Design Decision 3; `bin/seams.sh` `usage_autocollect()` / `print_seam_sessions()`.** Rewriting `records/usage.jsonl` during `cmd_sessions` directly violates the append-only and read-never-mutates requirements; extracting the current display path without addressing its call to `usage_autocollect()` would also let `sessions`, `state`, and `info` append during reads.

3. **blocker — Design Decision 4.** Excluding unmatched session names violates the required `--seam` behavior: the full corpus must remain visible, with matches first and nonmatches explicitly flagged.

4. **blocker — Design Decision 5; `bin/seams.sh` `run_state()` / `cmd_info()`.** Removing `## Sessions` from `seams state` contradicts the explicit requirement that both `state` and `info` retain their seam-scoped sections; both commands currently call `print_seam_sessions()`.

5. **major — Design Decision 2; `bin/seams.sh` `print_seam_sessions()`.** Deduplicating by `session_name` collapses distinct `session_id` values that share a human name, whereas CH-031 requires the latest row per `session_id`; the existing rollup already uses `group_by(.session_id) | map(.[-1])`.

6. **major — Design Decision 1; `bin/seams.sh`.** `usage_rollup()` does not exist, so the stated extraction point is false; the existing implementation is `print_seam_sessions()`, backed by `usage_ledger()` and `usage_autocollect()`.

7. **major — Design Decision 1 and Verification; `bin/seams.sh` `print_seam_sessions()`.** Keeping the current yq projection cannot produce the required table because it emits only `session_name`, `agent_id`, `session_id`, `tokens_total`, and `cost_total`, omitting `role` and `model`; the proposed table check asserts only the `agent_id` column.

8. **major — Files Touched; `bin/seams.sh` `usage()` / `usage_full()`.** Neither help function is included in the planned work, although both must document `sessions`; adding only a dispatch arm and agent-context documentation does not satisfy the CLI help contract.

9. **major — Design Decisions and Verification (`--json`, `--role`, `--last`).** The plan gives no output contract for unprojected `seams.session-usage.v1` JSON rows and no ordering or filter-order rule for `--last`; its single combined `--last --role` assertion does not verify raw JSON, role filtering independently, or latest-row selection per session id.

10. **major — Verification; `tests/run-all-scenarios.sh` / `tests/seams-route-scenarios.sh`.** The checks omit repeated records for one session id, duplicate names across different ids, ledger byte preservation, seam match ordering and nonmatch flags, all seven table columns, retained `state`/`info` sections, and short/full help; those are the failure-prone acceptance boundaries of this change.

11. **major — Files Touched and Verification; `template/shared/context-commands.md`.** This shared partial is inlined into twelve `build/pi/agents/*.md` artifacts, but the plan omits regenerated `build/` outputs, `manifest.txt`, `checksums.txt`, and the required `./install.sh` regeneration check.

12. **minor — Files Touched / Verification; `tests/run-all-scenarios.sh`.** The repository’s test runner discovers only `tests/seams-*-scenarios.sh`, so `tests/sessions.bats` is not integrated into the established full-suite command and no Bats dependency is declared.
