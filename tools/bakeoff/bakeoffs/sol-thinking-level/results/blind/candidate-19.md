REQUEST_CHANGES — The plan targets the wrong checklist item and explicitly violates the required deduplication, ledger, seam-filter, and compatibility contracts.

1. **blocker — Front matter `checklist_ids` / master-plan item CH-031:** The plan declares `[CH-032]`, so its identity does not match the CH-031 work it claims to implement.

2. **blocker — Design Decisions 1–2 / `bin/seams.sh:print_seam_sessions`:** The submitted dedup rule is `group_by(.session_name)`, but acceptance requires the latest row per `session_id`; distinct sessions sharing a human name would be collapsed. The claim that this keeps the existing pipeline is also false because the current pipeline already uses `group_by(.session_id) | map(.[-1])`.

3. **blocker — Design Decisions 1 and 3 / `bin/seams.sh:print_seam_sessions`, `usage_autocollect`, `usage_collect`:** Rewriting `records/usage.jsonl` to remove rows directly violates its append-only contract. The plan also leaves unaddressed the existing `print_seam_sessions` call to `usage_autocollect`, which can append to that ledger during `state` and `info` reads, so removing compaction alone would not make reads non-mutating.

4. **blocker — Design Decision 4 / `bin/seams.sh:print_seam_sessions`:** Excluding nonmatching rows under `--seam` is the opposite of the required full-corpus projection, which must retain and flag unmatched rows while ordering matches first.

5. **blocker — Design Decision 5 / `bin/seams.sh:run_state`, `cmd_info`:** Removing the `## Sessions` section from `seams state` breaks the explicit backward-compatibility requirement that both `state` and `info` retain their seam-scoped session sections.

6. **major — Design Decision 1 / `bin/seams.sh`:** `usage_rollup()` does not exist; the current session rollup is `print_seam_sessions()`, while manual collection is handled by `cmd_usage()`. The extraction step therefore cites a nonexistent source function and does not identify the actual callers that must continue working.

7. **major — Design Decision 1 and Goal / `bin/seams.sh:print_seam_sessions`:** The promised “same yq pipeline” projects only session name, agent id, session id, tokens, and cost, and the formatter truncates the session id; it cannot produce the required `role` and `model` columns or raw `seams.session-usage.v1` JSON rows. The plan gives no separate data path that reconciles table projection with raw `--json` output.

8. **major — Goal, Files Touched, and Verification / `bin/seams.sh:usage`, `usage_full`:** No plan step or assertion adds `sessions` to either required help surface, and the behavior and ordering of `--last` are not specified. Merely adding a dispatch case does not satisfy the documented-command contract.

9. **major — Files Touched / `template/shared/context-commands.md`:** This shared partial is inlined into multiple `build/pi/agents/*.md` files, but the plan omits the required `./install.sh` regeneration and the resulting generated build/checksum artifacts. Shipping only the template edit leaves installed and remote agent prompts stale.

10. **major — Verification / `tests/run-all-scenarios.sh`:** The repository has no Bats suite or declared Bats dependency, and `run-all-scenarios.sh` discovers only `tests/seams-*-scenarios.sh`, so `tests/sessions.bats` is not part of the existing test harness. The proposed checks also omit same-name/distinct-id and resumed-session deduplication, raw JSON fidelity, `--seam` match ordering and unmatched flags, ledger byte immutability, retained `state`/`info` sections, and both help surfaces.
