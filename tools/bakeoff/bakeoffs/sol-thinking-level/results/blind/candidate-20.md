REQUEST_CHANGES — The plan directly contradicts the session identity, deduplication, read-only ledger, seam-filter, and state/info preservation contracts, and its implementation and verification surfaces are incomplete.

1. **blocker** — **Anchor:** front matter `checklist_ids`; CH-031 master-plan item. The plan declares `[CH-032]`, so this seam is attached to the wrong checklist item and cannot satisfy CH-031 traceability.

2. **blocker** — **Anchor:** Design Decision 3; `bin/seams.sh:usage_autocollect`, `usage_collect`, and `usage_ledger`. The planned in-place compaction violates the explicit append-only/read-only contract; preserving the existing rollup path would also call `usage_autocollect`, whose `usage_collect` appends to the same ledger during a read.

3. **blocker** — **Anchor:** Design Decision 2; `bin/seams.sh:print_seam_sessions`. CH-031 requires the latest row per `session_id`, and the existing pipeline already uses `group_by(.session_id) | map(.[-1])`; grouping by `session_name` instead merges distinct sessions that share a human-facing name.

4. **blocker** — **Anchor:** Design Decision 4; `bin/seams.sh:print_seam_sessions`. Excluding unmatched names is the opposite of the required `--seam` behavior: the full issue corpus must remain visible, with matched rows first and unmatched rows retained and flagged.

5. **blocker** — **Anchor:** Design Decision 5; `bin/seams.sh:run_state` and `cmd_info`. Removing the state “## Sessions” section violates the requirement that both `seams state` and `seams info` retain their seam-scoped sections; both currently delegate to `print_seam_sessions`.

6. **major** — **Anchor:** Design Decision 1; `bin/seams.sh:print_seam_sessions`. There is no `usage_rollup()` symbol to extract from; the existing implementation is `print_seam_sessions`, called from `run_state` and `cmd_info`, so the stated extraction and caller migration cannot be followed as written.

7. **major** — **Anchor:** Goal and Design Decision 1; `bin/seams.sh:print_seam_sessions` yq projection. “Keeping the same yq pipeline” yields only `session_name`, `agent_id`, `session_id`, `tokens_total`, and `cost_total`; it cannot produce the required `role` and `model` columns, contradicting the plan's own goal.

8. **major** — **Anchor:** Goal and Verification; `bin/seams.sh:cmd_usage` and dispatch table. The plan gives no argument, ordering, or output design for `--role`, `--last`, or raw-row `--json`, and its tests exercise only a combined `--last --role` case; no check establishes independent filters, full-corpus default output, latest-per-ID behavior, or unprojected `seams.session-usage.v1` JSON.

9. **major** — **Anchor:** Files Touched and Verification; `bin/seams.sh:usage` and `usage_full`. CH-031 explicitly requires both help surfaces to document `sessions`, but the plan mentions only the new function and dispatch entry and provides no help assertion.

10. **major** — **Anchor:** Files Touched; `template/shared/context-commands.md`, `build.sh`, and `install.sh`. This shared partial is inlined into generated agents, but the plan omits the regenerated `build/pi/agents/*`, `manifest.txt`, and `checksums.txt` artifacts produced by `./install.sh`, leaving shipped prompts and remote-install metadata stale.

11. **minor** — **Anchor:** Files Touched and Verification; `tests/run-all-scenarios.sh`. The repository's standard runner discovers only `tests/seams-*-scenarios.sh`; `tests/sessions.bats` would not run in that suite, and the plan adds no runner integration or Bats dependency.
