REQUEST_CHANGES — The plan directly violates the session corpus, seam-filter, deduplication, and state-output contracts and does not provide executable coverage for the required CLI behavior.

1. **blocker — Anchor: Design Decisions 1 and 3; `bin/seams.sh:usage_ledger`, `usage_collect`, `usage_autocollect`, and `print_seam_sessions`.** Rewriting `records/usage.jsonl` during `seams sessions` violates the append-only and read-immutability requirements and destroys superseded observations; retaining the existing read path would also append through `usage_autocollect`, which the plan does not separate from listing.

2. **blocker — Anchor: Design Decision 4 (`--seam`); `bin/seams.sh:print_seam_sessions`.** Excluding unmatched rows is the opposite of the required full-corpus output: matched rows must be ordered first, while unmatched rows remain visible and flagged.

3. **major — Anchor: Design Decision 2 (Dedup rule); `bin/seams.sh:usage_collect` and `print_seam_sessions`.** The corpus contract and current collector use latest entry per `session_id`, while grouping by `session_name` merges distinct sessions that share a name and fails to collapse renamed observations of one resumed session.

4. **major — Anchor: Design Decision 5 (Simplify `seams state`); `bin/seams.sh:run_state` and `cmd_info`.** Removing the state "## Sessions" section directly violates the requirement that both `seams state` and `seams info` retain their seam-scoped session sections.

5. **major — Anchor: Design Decision 1 (keep the same yq pipeline); `bin/seams.sh:print_seam_sessions`.** The existing pipeline emits only session name, agent ID, session ID, token total, and cost total; it does not emit the required `role` and `model` columns or named `tokens_total` and `cost_total` columns.

6. **major — Anchor: Goal and Design Decisions; `bin/seams.sh:print_seam_sessions` and dispatch.** The plan names `--role`, `--last`, and `--json` but specifies no argument, ordering, or output contract for them, and the retained table pipeline cannot produce raw `seams.session-usage.v1` JSON rows.

7. **major — Anchor: Design Decision 1 (same listing logic); `bin/seams.sh:print_seam_sessions`.** The current bash loop skips every latest session row whose `session_name` is null or empty, so lifting it cannot satisfy the requirement to list all recorded sessions.

8. **major — Anchor: Design Decision 1; `bin/seams.sh` session-usage symbols.** `usage_rollup()` does not exist; the listing implementation is `print_seam_sessions()`, and its yq pipeline already groups by `.session_id`, so the claimed extraction target and “same pipeline” contradict the name-based dedup design.

9. **major — Anchor: Verification; CH-031 acceptance and `tests/seams-route-scenarios.sh:scenario_session_rollup`.** The proposed assertions omit latest-per-ID and same-name/distinct-ID cases, all required columns, matched-first/flagged-unmatched seam output, raw JSON fidelity, standalone role/last behavior, ledger byte immutability, retained state/info sections, and both help surfaces; a manual eyeball cannot establish those contracts.

10. **major — Anchor: Files Touched and Verification; repository `AGENTS.md` template build contract.** Editing `template/shared/context-commands.md` requires `./install.sh` and committed regenerated `build/` output, `manifest.txt`, and `checksums.txt`, but none of those artifacts or verification steps is in the plan.

11. **minor — Anchor: Files Touched and Design Decisions; `bin/seams.sh:usage` and `usage_full`.** The plan mentions only a dispatch entry and agent-context documentation, leaving out the acceptance-required short and full CLI help entries for `sessions`.

12. **minor — Anchor: front matter `checklist_ids`; master-plan item CH-031.** The plan declares `[CH-032]`, so artifact traceability points at the wrong checklist item.

13. **minor — Anchor: Files Touched and Verification; `tests/run-all-scenarios.sh`.** The repository runner discovers only `tests/seams-*-scenarios.sh`, and the plan declares neither Bats integration nor a runner change, so `tests/sessions.bats` would not run in the standard aggregate suite.
