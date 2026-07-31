REQUEST_CHANGES — The plan directly contradicts CH-031’s identity, ledger, filtering, deduplication, output, and state/info contracts and relies on a nonexistent rollup function.

1. **blocker** — **Anchor:** front matter `checklist_ids`; master-plan item CH-031. The plan declares `[CH-032]`, so it is scoped to the wrong checklist item despite claiming to implement CH-031.

2. **blocker** — **Anchor:** Design Decision 3; `bin/seams.sh:usage_ledger` / `usage_collect`. Rewriting `records/usage.jsonl` during `seams sessions` violates the acceptance requirement that the ledger remain append-only and that reads never mutate it.

3. **blocker** — **Anchor:** Design Decision 4; `bin/seams.sh:print_seam_sessions`. Excluding nonmatching rows implements the opposite of the required `--seam` behavior, which must filter/rank against the full corpus while retaining and flagging unmatched rows.

4. **blocker** — **Anchor:** Design Decision 5; `bin/seams.sh:run_state` and `cmd_info` call sites for `print_seam_sessions`. Removing the state section violates the explicit requirement that both `seams state` and `seams info` retain their seam-scoped `## Sessions` section.

5. **blocker** — **Anchor:** Design Decision 2; `bin/seams.sh:print_seam_sessions` yq pipeline. Deduplicating by `session_name` violates the required latest-entry-per-`session_id` rule and collapses distinct sessions that reuse a human-facing name; the existing code already uses `group_by(.session_id) | map(.[-1])`.

6. **blocker** — **Anchor:** Design Decision 1; `bin/seams.sh:print_seam_sessions`, `usage_autocollect`, `usage_ledger`, and `cmd_usage`. No `usage_rollup()` symbol exists, and the actual listing code is `print_seam_sessions()`; the proposed extraction source is therefore false and cannot be implemented as written.

7. **blocker** — **Anchor:** Goal and Design Decision 1; `bin/seams.sh:print_seam_sessions` row projection. Keeping the existing yq pipeline yields only session name, agent id, session id, token total, and cost total; it omits the required `role` and `model` columns and does not use the required `session_name`, `tokens_total`, and `cost_total` column contract.

8. **major** — **Anchor:** Goal/Design Decisions and Verification; `bin/seams.sh` `seams.session-usage.v1` schema in `usage_collect`. The plan gives no output path for `--json` to emit raw schema rows and does not specify independent `--role` or `--last` selection semantics; the sole combined `--last --role` assertion cannot verify those contracts.

9. **major** — **Anchor:** Files Touched and Design Decision 1; `bin/seams.sh:usage` and `usage_full`. Neither help function is included in the described CLI changes, despite acceptance explicitly requiring both help surfaces to document `sessions` and its options.

10. **major** — **Anchor:** Files Touched/Verification; `tests/run-all-scenarios.sh` and `tests/seams-route-scenarios.sh:scenario_session_rollup`. `tests/sessions.bats` is not discovered by the repository’s `seams-*-scenarios.sh` runner, and no Bats dependency is declared; the proposed checks also omit full-corpus seam ordering/flags, raw JSON rows, latest-per-session deduplication, ledger immutability, and state/info preservation.

11. **major** — **Anchor:** Files Touched/Verification entry for `template/shared/context-commands.md`; repository `AGENTS.md`. A shared prompt partial change requires `./install.sh` plus regenerated `build/pi/agents/*` and checksum/install artifacts, but the plan lists none of those outputs and no required regeneration command.
