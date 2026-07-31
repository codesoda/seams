REQUEST_CHANGES — The plan inverts multiple CH-031 acceptance requirements and omits executable coverage for the remaining command contract.

1. **blocker — Front matter `checklist_ids`: CH-031 contract.** The plan declares `[CH-032]`, so its identity does not cover the CH-031 checklist item it claims to implement.

2. **blocker — Design Decision 3; `bin/seams.sh` `usage_ledger()` / `usage_collect()`.** Rewriting `records/usage.jsonl` during a listing directly violates the required append-only ledger and read-only command behavior; the existing collector only appends records.

3. **major — Design Decision 4; `bin/seams.sh` `print_seam_sessions()`.** Excluding unmatched rows violates the required `--seam` behavior: matching is a ranking/flagging layer over the full issue corpus, and unmatched sessions must remain visible.

4. **major — Design Decision 5; `bin/seams.sh` `run_state()` and `cmd_info()`.** Removing the state section violates the explicit requirement that both `seams state` and `seams info` retain their seam-scoped `## Sessions` sections; both currently call `print_seam_sessions()`.

5. **major — Design Decisions 1–2; `bin/seams.sh` `print_seam_sessions()`.** `usage_rollup()` does not exist, and the actual rollup uses `group_by(.session_id) | map(.[-1])`, not `group_by(.session_name)`. Deduplicating by name would merge distinct sessions and violate the latest-entry-per-`session_id` contract.

6. **major — Design Decision 1 and Goal; `bin/seams.sh` `print_seam_sessions()` projection.** The existing fixed-width pipeline projects only `session_name`, `agent_id`, `session_id`, `tokens_total`, and `cost_total`; keeping it unchanged cannot produce the required `role` and `model` columns.

7. **major — Goal / Design Decisions / Verification, `--json`, `--role`, and `--last`.** The plan never specifies raw `seams.session-usage.v1` JSON output, option interaction, ordering, or independent `--role` and `--last` semantics. The proposed table-only assertion cannot establish the documented machine-readable contract.

8. **major — Verification.** No automated check covers latest-row selection for resumed session IDs, distinct sessions sharing a name, full-corpus `--seam` ranking and unmatched flags, raw JSON rows, ledger byte immutability, or preservation of both state/info session sections. The manual eyeball check is not evidence for any of those acceptance conditions.

9. **major — Files Touched / Design Decisions; `bin/seams.sh` `usage()` and `usage_full()`.** Both help surfaces currently omit `sessions`, while the plan names only the new function and dispatch entry and contains no help-text change despite help documentation being acceptance-critical.

10. **major — Files Touched / Verification; `tests/run-all-scenarios.sh`.** The repository has shell scenario suites named `tests/seams-*-scenarios.sh`, and the aggregate runner discovers only that pattern; `tests/sessions.bats` would not run in the repository suite. The plan introduces a `bats` command without any existing Bats harness or integration.

11. **major — Files Touched / Verification; `template/shared/context-commands.md` build pipeline.** This shared partial is inlined into multiple committed `build/pi/agents/*.md` files, but the plan omits those generated outputs, `manifest.txt`, `checksums.txt`, and the required `./install.sh` regeneration/verification step. Shipping only the template edit leaves installed agents and remote-install metadata stale.
