REQUEST_CHANGES — The plan targets the wrong checklist item and directly violates CH-031’s identity, retention, corpus-visibility, and compatibility contracts.

1. **blocker — Anchor: front matter `checklist_ids`; CH-031 assignment.** The plan declares `[CH-032]`, so the seam artifact is bound to a different checklist item than the one it claims to implement.

2. **blocker — Anchor: Design Decisions 1 and 3; `bin/seams.sh:print_seam_sessions`, `usage_autocollect`, and `usage_ledger`.** Rewriting `records/usage.jsonl` during listing destroys append-only history and violates the prohibition on mutation by reads. The existing listing path also calls `usage_autocollect`, which can append to that ledger, and the extraction plan does not remove this second read-side mutation.

3. **blocker — Anchor: Design Decision 4; CH-031 `--seam` contract.** Excluding unmatched rows is the opposite of the required full-corpus behavior: matches must sort first while unmatched sessions remain visible and flagged.

4. **blocker — Anchor: Design Decision 2; `bin/seams.sh:print_seam_sessions`.** Deduplicating by `session_name` merges distinct sessions that share a human label; CH-031 requires the latest row per `session_id`, which is also the key used by the current `group_by(.session_id) | map(.[-1])` rollup.

5. **blocker — Anchor: Design Decision 5; `bin/seams.sh:run_state` and `cmd_info`.** Removing the state “## Sessions” section violates the explicit compatibility requirement that both `seams state` and `seams info` retain their seam-scoped sections; both currently call `print_seam_sessions`.

6. **major — Anchor: Design Decision 1; `bin/seams.sh`.** `usage_rollup()` does not exist; the cited implementation is `print_seam_sessions()`, while `cmd_usage()` records or collects usage. The proposed extraction target therefore does not describe the code that must be refactored.

7. **major — Anchor: Design Decision 1; `bin/seams.sh:print_seam_sessions`.** Keeping the current pipeline cannot satisfy the table contract because it emits only session_name, agent_id, session_id, tokens_total, and cost_total, omitting role and model. Its shell loop also drops rows with a null session_name, contradicting “ALL recorded sessions.”

8. **major — Anchor: Goal and Verification; CH-031 `--json`, `--role`, and `--last` contracts.** The plan gives no implementation or ordering semantics for raw-schema JSON, role filtering, or selection of the last session; the sole combined `--last --role` assertion cannot establish any of those contracts. In particular, the proposed flattened yq output is not raw `seams.session-usage.v1` rows.

9. **major — Anchor: Files Touched and Verification; `bin/seams.sh:usage` and `usage_full`.** No planned change or assertion covers either required help surface, so `sessions` and its options can remain absent from both command indexes.

10. **major — Anchor: Verification; CH-031 acceptance.** The tests do not cover same-name distinct session IDs, resumed-session latest-row selection, ledger byte preservation, matched-first/unmatched-flagged seam output, raw JSON shape, or preservation of the state/info sections. The manual eyeball check supplies no repeatable evidence for the incorrect `--seam` behavior.

11. **major — Anchor: Files Touched and Verification; `tests/run-all-scenarios.sh`.** The repository test runner discovers only `tests/seams-*-scenarios.sh`, so `tests/sessions.bats` is not part of the standard suite and the plan adds no runner integration.

12. **major — Anchor: Files Touched and Verification; `template/shared/context-commands.md` and `AGENTS.md`.** Editing this shared partial requires `./install.sh` and committed regenerated `build/pi/agents/*`, `manifest.txt`, and `checksums.txt`; the plan omits those outputs and that verification step.
