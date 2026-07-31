REQUEST_CHANGES — The plan contradicts the command contract, cites a nonexistent implementation source, and omits required shipping and verification work.

1. **blocker — Front matter `checklist_ids`**: The plan declares `[CH-032]`, but this seam is for CH-031. This misbinds the artifact to the wrong master-plan checklist item.

2. **blocker — Design Decision 3 (`bin/seams.sh:usage_ledger`)**: Rewriting `records/usage.jsonl` to remove superseded rows directly violates the append-only acceptance criterion. It also destroys the historical records that `usage_collect()` intentionally appends when a session grows.

3. **blocker — Design Decision 2 (`bin/seams.sh:print_seam_sessions`)**: Deduplicating by `session_name` violates the required latest-entry-per-`session_id` identity and can collapse distinct sessions that reuse a human-facing name. The existing implementation correctly groups `.session-usage.v1` rows by `.session_id`, not `.session_name`.

4. **blocker — Design Decision 4 (`--seam`)**: Excluding unmatched rows violates the requirement that `--seam` operate over the full corpus, order matches first, retain unmatched rows, and flag them. The proposed behavior makes sessions silently invisible.

5. **blocker — Design Decision 5 (`bin/seams.sh:run_state`, `cmd_info`, `print_seam_sessions`)**: Removing the `seams state` “## Sessions” section directly violates the requirement that both `seams state` and `seams info` retain their seam-scoped sections. `run_state()` and `cmd_info()` currently both delegate to `print_seam_sessions()`.

6. **major — Design Decision 1 (`bin/seams.sh`)**: `usage_rollup()` does not exist; the current rollup is `print_seam_sessions()`. The claimed extraction source and “same yq pipeline” premise therefore do not match the repository.

7. **major — Goal and Design Decision 1 (`bin/seams.sh:print_seam_sessions`)**: The existing five-field pipeline emits session name, agent ID, session ID, tokens, and cost; it omits the required role and model columns. Keeping that pipeline cannot satisfy the plan's own seven-column goal.

8. **major — Goal / Design Decisions**: The plan gives no behavior for `--role`, `--last`, or raw `--json` output beyond naming the options. In particular, the proposed transformed table pipeline cannot emit raw `seams.session-usage.v1` rows, and no ordering or filter interaction is defined for `--last`.

9. **major — Files Touched / help contract (`bin/seams.sh:usage`, `usage_full`)**: The stated `bin/seams.sh` work is limited to `cmd_sessions()` and dispatch, with no update to either help function. The acceptance criterion explicitly requires both short and full help to document `sessions`.

10. **major — Files Touched (`template/shared/context-commands.md`)**: Editing this shared partial requires `./install.sh` and committed regenerated `build/` outputs, `manifest.txt`, and `checksums.txt`; none are listed. Without those generated changes, the shipped agent prompts and remote-install metadata remain stale.

11. **major — Verification / `tests/sessions.bats`**: The proposed test is neither discovered by `tests/run-all-scenarios.sh`, which only runs `tests/seams-*-scenarios.sh`, nor runnable with the repository's current tooling because `bats` is not provided. The only automated verification command therefore does not integrate with the test suite.

12. **major — Verification**: The checks omit latest-per-session-ID behavior, same-name distinct sessions, raw JSON schema/fields, matched-first and flagged-unmatched `--seam` output, standalone `--role` and `--last` semantics, ledger byte preservation, retained state/info sections, and both help surfaces. The manual eyeball cannot establish these acceptance criteria.
