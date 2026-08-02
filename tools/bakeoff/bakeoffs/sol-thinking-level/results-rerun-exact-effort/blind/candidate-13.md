REQUEST_CHANGES — The plan contradicts multiple CH-031 acceptance requirements and does not cover the actual code, shipped artifacts, or regression surface.

1. **blocker — Front matter `checklist_ids`**: The plan declares `[CH-032]`, but this seam is assigned CH-031. This contradicts the master-plan mapping and would bind the artifact to the wrong checklist item.

2. **blocker — Design Decision 3 (`bin/seams.sh` / `usage_ledger`)**: Rewriting `records/usage.jsonl` during `seams sessions` directly violates the required append-only ledger and the requirement that reads never mutate it. Calling this a “read-path change” in Risks is also internally inconsistent with the planned compaction.

3. **blocker — Design Decision 4 (`bin/seams.sh` / `print_seam_sessions`)**: Excluding nonmatching names under `--seam` is the opposite of the required full-corpus behavior. Acceptance requires matched rows first and unmatched rows retained and flagged, so the proposed command would make sessions silently invisible.

4. **blocker — Design Decision 2 (`bin/seams.sh` / `usage_collect`, `print_seam_sessions`)**: Deduplicating by `session_name` violates the required latest-entry-per-`session_id` rule and can collapse distinct sessions that reuse a name. The current collector explicitly appends refreshed totals for a resumed session, and `print_seam_sessions` correctly uses `group_by(.session_id) | map(.[-1])`.

5. **blocker — Design Decision 5 (`bin/seams.sh` / `run_state`, `cmd_info`)**: Removing the state “## Sessions” section violates the explicit requirement that both `seams state` and `seams info` retain their seam-scoped session sections. The current callers at `run_state` and `cmd_info` both delegate to `print_seam_sessions`.

6. **major — Design Decision 1 (`bin/seams.sh` / `print_seam_sessions`)**: `usage_rollup()` does not exist; the existing session rollup is `print_seam_sessions()`. Its pipeline emits only session name, agent id, session id, tokens, and cost, so “keeping the same yq pipeline” cannot produce the required role and model columns.

7. **major — Goal and Design Decisions (`cmd_sessions` option contract)**: The plan gives no implementation semantics for `--role`, `--last`, or raw `--json`; only `--seam` is designed. In particular, the projected table pipeline cannot return raw `seams.session-usage.v1` rows, and the plan defines neither which ordering makes a row “last” nor how option composition selects it.

8. **major — Files Touched and Verification (`bin/seams.sh` / `usage`, `usage_full`)**: The plan mentions only the dispatch entry and omits the required short and full help-text changes. No verification checks either help surface.

9. **major — Files Touched (`template/shared/context-commands.md`, `build.sh`, `install.sh`)**: This shared partial is inlined into multiple committed `build/pi/agents/*.md` files, but the plan omits those generated outputs and `checksums.txt`/`manifest.txt`. Repository policy requires `./install.sh` after a shared-partial edit so shipped prompts and remote-install integrity metadata remain synchronized.

10. **major — Verification (`tests/sessions.bats`, `tests/run-all-scenarios.sh`)**: The repository test runner discovers only `tests/seams-*-scenarios.sh`, so the proposed Bats file is not integrated into the existing suite. The listed checks also omit latest-per-session-id behavior, same-name distinct sessions, raw JSON, all required columns, unmatched-row ordering/flags, ledger immutability, retained state/info sections, and both help surfaces.
