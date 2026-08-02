REQUEST_CHANGES — The plan directly violates core CH-031 contracts and omits required shipping and verification work.

1. **blocker — Front matter `checklist_ids`**: The plan declares `[CH-032]`, but the assigned checklist item is CH-031. This misbinds the seam artifact to the wrong acceptance contract.

2. **blocker — Design Decisions 1 and 3; `bin/seams.sh` `print_seam_sessions()` / `usage_autocollect()` / `usage_ledger()`**: Rewriting `records/usage.jsonl` to remove rows violates the append-only and read-only listing requirements. The actual listing path also calls `usage_autocollect()`, which can append to the ledger, so lifting it without separating collection leaves another read mutation path.

3. **blocker — Design Decision 2; `bin/seams.sh` `print_seam_sessions()`**: Deduplicating by `session_name` can collapse distinct `session_id` values and conflicts with the required latest row per `session_id`. The existing code correctly groups by `.session_id`, so this is neither the current rule nor the required rule.

4. **blocker — Design Decision 4; `bin/seams.sh` `print_seam_sessions()`**: Excluding nonmatching names under `--seam` violates the requirement to retain the full corpus, order matches first, and flag unmatched rows. This design makes sessions silently invisible.

5. **blocker — Design Decision 5; `bin/seams.sh` `run_state()` / `cmd_info()`**: Removing the state `## Sessions` section directly violates the requirement that both `seams state` and `seams info` retain their seam-scoped sections.

6. **major — Design Decision 1; `bin/seams.sh` `print_seam_sessions()`**: `usage_rollup()` does not exist; the current listing implementation is `print_seam_sessions()`. Its yq projection contains only session name, agent id, session id, tokens, and cost, so keeping that pipeline also omits the required role and model columns.

7. **major — Goal and Verification (`--json`)**: The plan never specifies or tests that JSON output consists of raw `seams.session-usage.v1` records rather than the table projection. The single combined `--last --role` assertion also does not establish either filter's independent behavior or ordering.

8. **major — Files Touched; `bin/seams.sh` `usage()` / `usage_full()`**: Both help functions currently omit `sessions`, while the proposed `bin/seams.sh` work names only `cmd_sessions()` and dispatch. Updating `template/shared/context-commands.md` does not satisfy the CLI help acceptance criterion.

9. **major — Files Touched and Verification; `template/shared/context-commands.md`**: A shared-partial edit must be shipped through regenerated `build/pi/agents/*.md`, `manifest.txt`, and `checksums.txt`, but the plan lists none of those artifacts and never runs `./install.sh`. The documented repository build pipeline would therefore be left out of sync.

10. **major — Files Touched and Verification; `tests/run-all-scenarios.sh`**: The repository test runner discovers only `tests/seams-*-scenarios.sh`, so `tests/sessions.bats` will not run in the existing aggregate suite. The plan neither integrates the new test nor verifies default all-session output, latest-per-session-id selection, unmatched-row flags/order, ledger immutability, retained state/info sections, raw JSON, or help text.
