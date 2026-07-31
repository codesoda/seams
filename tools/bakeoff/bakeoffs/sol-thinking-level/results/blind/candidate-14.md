REQUEST_CHANGES — The plan contradicts the assigned checklist and multiple required session-listing, ledger, and compatibility contracts.

1. **blocker — Front matter `checklist_ids`:** The plan declares `[CH-032]`, but the assigned master-plan item is CH-031. This seam therefore does not claim the item it is supposed to implement.

2. **blocker — Design Decision 2; `bin/seams.sh:print_seam_sessions`:** The proposed `group_by(.session_name)` violates the required latest-entry-per-`session_id` identity and can collapse distinct sessions that reuse a name, including all null names. The code claim is also false: the existing rollup already uses `group_by(.session_id) | map(.[-1])`, and no `usage_rollup()` symbol exists.

3. **blocker — Design Decisions 1 and 3; `bin/seams.sh:usage_autocollect`, `usage_collect`, and `print_seam_sessions`:** Rewriting `records/usage.jsonl` during listing directly violates the append-only, read-never-mutates contract. Preserving the existing path also preserves a second read mutation: `print_seam_sessions` calls `usage_autocollect`, which can append records through `usage_collect`.

4. **blocker — Design Decision 4:** Excluding nonmatching rows under `--seam` is the inverse of the acceptance contract. The command must retain the full issue corpus, order matches first, and flag rather than hide unmatched rows.

5. **blocker — Design Decision 5; `bin/seams.sh:run_state`, `cmd_info`, and `print_seam_sessions`:** Removing the state “## Sessions” section violates the explicit requirement that both `seams state` and `seams info` retain their seam-scoped sections. Both read surfaces currently delegate to `print_seam_sessions`, so the plan also fails to define how their scoped behavior remains distinct from the new command’s full-corpus `--seam` behavior.

6. **major — Design Decision 1 and Goal; `bin/seams.sh:print_seam_sessions`:** “Keeping the same yq pipeline” cannot produce the required table: the current pipeline emits only session name, agent ID, session ID, tokens, and cost, omitting role and model. The plan also names generic `tokens` and `cost` rather than establishing the required `tokens_total` and `cost_total` columns.

7. **major — Files Touched / dispatch design; `bin/seams.sh:usage` and `usage_full`:** The plan contains no help-text work even though both short and full help must document `sessions`. Adding only `cmd_sessions()` and a dispatch entry leaves both documented command indexes incomplete.

8. **major — Files Touched / Verification; `template/shared/context-commands.md`, `AGENTS.md`:** This shared partial is inlined into twelve committed `build/pi/agents/*.md` outputs, but the plan omits those generated files, `checksums.txt`, `manifest.txt`, and the required `./install.sh` regeneration. Shipping only the template edit leaves the install artifact and remote-install checksum set stale.

9. **major — Verification:** The proposed checks do not exercise duplicate records per `session_id`, reused session names, unmatched-row ordering and flags, ledger byte stability, state/info preservation, all seven table columns, raw-schema JSON, help text, or independent `--role` and `--last` behavior. The single combined `--last --role` assertion cannot establish either option’s filtering and ordering semantics.

10. **major — Files Touched `tests/sessions.bats`; `tests/run-all-scenarios.sh`:** The repository test runner discovers only `tests/seams-*-scenarios.sh`, and the repository has no Bats integration. The proposed test file is therefore absent from the normal suite and its verification command depends on an undeclared test runner.
