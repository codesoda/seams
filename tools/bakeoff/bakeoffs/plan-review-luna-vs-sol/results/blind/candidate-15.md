REQUEST_CHANGES — The plan directly violates the command’s identity, append-only ledger, full-corpus seam view, deduplication, and state/info compatibility contracts.

1. **blocker — Front matter `checklist_ids`**: The plan declares `[CH-032]`, but this seam is assigned CH-031. This binds the artifact and any checklist-derived session matching to the wrong acceptance item.

2. **blocker — Design Decision 3 “Ledger hygiene”; `bin/seams.sh:usage_ledger`, `usage_autocollect`**: Rewriting `records/usage.jsonl` during `cmd_sessions` violates both the append-only requirement and the prohibition on read-time mutation. Calling the existing autocollect path while listing would also append during a read, so the claimed “read-path change” does not preserve the contract.

3. **blocker — Design Decision 4 `--seam` filter; `bin/seams.sh:print_seam_sessions`**: Excluding nonmatching names is the opposite of the required full-corpus view, where matching rows come first and every unmatched row remains visible and flagged. The proposed behavior makes recorded sessions silently invisible.

4. **blocker — Design Decision 5; `bin/seams.sh:run_state`, `cmd_info`, `print_seam_sessions`**: Removing “## Sessions” from `seams state` directly violates the requirement that both `state` and `info` retain their seam-scoped section. The plan also gives no delegation path that preserves the existing `cmd_info` call site.

5. **major — Design Decision 2; `bin/seams.sh:print_seam_sessions`**: Deduplicating by `session_name` violates the required latest-entry-per-`session_id` identity and collapses distinct sessions that reuse a human-facing name. The existing rollup explicitly uses `group_by(.session_id) | map(.[-1])`, contrary to the plan’s characterization.

6. **major — Design Decision 1; `bin/seams.sh:print_seam_sessions`**: `usage_rollup()` does not exist; the cited rollup is implemented in `print_seam_sessions()`. Its current yq projection contains only session_name, agent_id, session_id, tokens_total, and cost_total, so “keeping the same yq pipeline” cannot produce the required role and model columns.

7. **major — Goal and Design Decisions**: The plan does not define `--last` ordering or whether it applies before or after `--role`/`--seam`, and it does not specify that `--json` emits unprojected `seams.session-usage.v1` objects. Treating all four options generically as filters leaves the raw-JSON contract and deterministic selection behavior unstated.

8. **major — Verification**: The automated scenario omits same-name/different-ID and resumed-session fixtures, exact role/model columns, full-corpus `--seam` ordering and unmatched flags, raw JSON, ledger byte preservation, retained `state`/`info` sections, and both help surfaces. The single combined `--last --role` assertion cannot independently verify either option’s semantics.

9. **major — Files Touched; `template/shared/context-commands.md`, `bin/seams.sh:usage`, `usage_full`**: The plan names no `usage()` or `usage_full()` help updates even though both must document `sessions`. Editing the template also requires regenerated `build/` output plus `manifest.txt` and `checksums.txt`, none of which appear in the file set or verification.
