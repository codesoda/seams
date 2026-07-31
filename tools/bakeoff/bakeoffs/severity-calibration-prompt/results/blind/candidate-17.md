REQUEST_CHANGES — The plan reverses core CH-031 contracts, targets the wrong checklist item, and lacks an executable verification path for the required behavior.

1. **blocker — Design Decision 3; `bin/seams.sh:usage_ledger`, `usage_autocollect`, `print_seam_sessions`** — Rewriting `records/usage.jsonl` to remove rows violates the append-only and read-only requirements and can destroy historical usage records. Extracting the current read helper also preserves its call to `usage_autocollect`, which appends during `state` and `info` reads.

2. **major — front matter `checklist_ids`** — The plan declares `[CH-032]` while its stated scope and master-plan item are CH-031. The artifact therefore binds implementation and review evidence to the wrong checklist item.

3. **major — Design Decision 2; `bin/seams.sh:print_seam_sessions`** — The required and existing deduplication key is `session_id` (`group_by(.session_id) | map(.[-1])`), not `session_name`. Grouping by name silently collapses distinct sessions that reused a human-facing name and violates the requirement to list all sessions.

4. **major — Design Decision 4; `bin/seams.sh:print_seam_sessions`** — Excluding nonmatching names is the opposite of the `--seam` contract: the full corpus must remain visible, with matches ordered first and nonmatches flagged. The proposed behavior makes sessions silently invisible.

5. **major — Design Decision 5; `bin/seams.sh:run_state`, `cmd_info`, `print_seam_sessions`** — Removing the `seams state` Sessions section directly violates acceptance, which requires both `state` and `info` to retain their seam-scoped sections. Both read surfaces currently call `print_seam_sessions`; the plan supplies no preservation or delegation contract.

6. **major — Design Decision 1; `bin/seams.sh:print_seam_sessions`** — There is no `usage_rollup()` function in `bin/seams.sh`; the existing rollup is `print_seam_sessions()`. The stated extraction target cannot be followed as written and omits the actual `run_state` and `cmd_info` call-site refactor.

7. **major — Design Decision 1 and Goal; `bin/seams.sh:print_seam_sessions` yq projection** — The promised “same yq pipeline” emits only session_name, agent_id, session_id, tokens_total, and cost_total values. It cannot produce the required role and model columns, and the plan gives no replacement projection for all seven named columns.

8. **major — Goal and Verification; `bin/seams.sh:cmd_usage`/dispatch** — The plan names `--json` but never specifies how it returns unprojected `seams.session-usage.v1` rows after latest-per-session selection, and it has no JSON assertion. It likewise provides no independent coverage of `--role` or the ordering and selection semantics of `--last`.

9. **major — Design Decision 1 and Files Touched; `bin/seams.sh:usage`, `usage_full`** — The implementation steps mention only `cmd_sessions` and dispatch wiring, while both current help functions omit `sessions`. CH-031 explicitly requires both short and full help to document the command.

10. **major — Verification; `tests/run-all-scenarios.sh`, `tests/seams-route-scenarios.sh`** — The repository has no Bats harness, and its normal runner discovers only `tests/seams-*-scenarios.sh`, so `tests/sessions.bats` is not integrated into the project suite. The listed checks also omit ledger immutability, session-id deduplication, unmatched-row flagging/order, raw JSON, state/info retention, exact columns, and both help surfaces.

11. **major — Files Touched; `AGENTS.md` prompt workflow and `template/shared/context-commands.md`** — Editing this shared partial requires `./install.sh` and committed regenerated `build/pi/agents/*.md`, `manifest.txt`, and `checksums.txt`; none appear in scope or verification. Without those outputs, shipped remote installs retain stale agent documentation.
