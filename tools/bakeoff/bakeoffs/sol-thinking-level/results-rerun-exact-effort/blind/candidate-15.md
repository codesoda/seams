REQUEST_CHANGES — The plan directly violates the append-only, full-corpus seam-filter, session-identity, and state/info compatibility contracts and does not define or verify the remaining CLI surface.

1. **blocker** — **Design Decision 3 (Ledger hygiene); `bin/seams.sh:usage_ledger`, `usage_collect`**: Rewriting `records/usage.jsonl` to remove rows violates the acceptance requirement that the ledger remain append-only and never be mutated by reads. It also destroys the historical resumed-session records that make latest-per-session selection auditable.

2. **blocker** — **Design Decision 4 (`--seam` filter); `bin/seams.sh:print_seam_sessions`**: Excluding unmatched rows contradicts the required full-corpus behavior: matches must sort first, while unmatched rows remain visible and flagged. The proposed command would make recorded sessions silently invisible.

3. **major** — **Design Decisions 1–2; `bin/seams.sh:print_seam_sessions`**: `group_by(.session_name)` is not the existing rule and violates latest-entry-per-`session_id`; the current pipeline groups by `.session_id` and takes `.[-1]`. Distinct sessions sharing a human name would be collapsed, while renamed records for one session could produce multiple rows.

4. **major** — **Design Decision 5; `bin/seams.sh:run_state`, `cmd_info`, `print_seam_sessions`**: Removing the state "## Sessions" section directly violates the requirement that both `seams state` and `seams info` retain their seam-scoped sections. The plan does not state how either caller will delegate to the new path without changing that output contract.

5. **major** — **Design Decision 1; `bin/seams.sh`**: The cited `usage_rollup()` function does not exist; the current session rollup is `print_seam_sessions()`. The proposed extraction target and claim to preserve its pipeline therefore do not describe an implementable refactor of the repository as it stands.

6. **major** — **Goal and Design Decision 1; `bin/seams.sh:print_seam_sessions`**: Reusing the current fixed five-field pipeline cannot produce the required `session_name`, `role`, `agent_id`, `session_id`, `model`, `tokens_total`, and `cost_total` columns because it omits `role` and `model`. The current loop also skips rows with no `session_name`, contrary to listing all recorded sessions.

7. **major** — **Goal/Design Decisions; `bin/seams.sh` dispatch and argument parsing**: The plan names `--role`, `--last`, and `--json` but defines no parsing, ordering, or interaction semantics for them. In particular, it does not define how `--json` returns raw `seams.session-usage.v1` objects rather than the flattened table projection, and the sole combined `--last --role` check cannot establish either option independently.

8. **major** — **Files Touched (`template/shared/context-commands.md`)**: This shared partial is inlined into shipped agents, but the plan omits the generated `build/pi/agents/*.md`, `manifest.txt`, and `checksums.txt` updates required after running `./install.sh`. Editing only the template leaves installed and remote-distributed context commands stale.

9. **major** — **Verification; `tests/run-all-scenarios.sh`, `tests/seams-route-scenarios.sh:scenario_session_rollup`**: The proposed checks do not cover same-name distinct sessions, resumed-session latest selection, all required columns, raw JSON rows, seam match ordering and unmatched flags, ledger byte stability, retained state/info sections, or help output. `tests/sessions.bats` is also outside the repository runner's `tests/seams-*-scenarios.sh` discovery pattern, and no Bats integration or full regression command is specified.

10. **minor** — **Files Touched/Design Decisions; `bin/seams.sh:usage`, `usage_full`**: The plan limits the shell changes to `cmd_sessions()` and dispatch and never calls for updating either help surface, despite acceptance explicitly requiring both `usage` and `usage_full` to document `sessions`.

11. **minor** — **Front matter `checklist_ids`**: The plan declares `[CH-032]`, but the assigned checklist item is CH-031. This misbinds the artifact to the wrong master-plan acceptance item.
