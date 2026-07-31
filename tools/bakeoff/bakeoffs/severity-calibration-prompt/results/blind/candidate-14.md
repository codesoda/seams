REQUEST_CHANGES — The plan contradicts CH-031’s identity, deduplication, ledger, seam-filter, and state-output contracts and relies on a nonexistent extraction target.

1. **blocker — Front matter `checklist_ids` / CH-031:** The plan declares `[CH-032]`, so it is scoped to the wrong master-plan checklist item despite claiming to implement CH-031.

2. **blocker — Design Decision 3 / `bin/seams.sh:usage_ledger`:** Rewriting `records/usage.jsonl` during `seams sessions` directly violates the acceptance requirement that this append-only ledger is never mutated by reads; the proposed “compaction” can destroy historical rows.

3. **blocker — Design Decision 4 / `bin/seams.sh:print_seam_sessions`:** Excluding unmatched rows under `--seam` is the opposite of the required full-corpus output, which must retain and flag unmatched rows while ordering matches first.

4. **blocker — Design Decision 2 / `bin/seams.sh:print_seam_sessions`:** Deduplicating by `session_name` violates the required latest-entry-per-`session_id` rule and collapses distinct sessions that reuse a human-facing name. The existing rollup correctly uses `group_by(.session_id)`.

5. **blocker — Design Decision 5 / `bin/seams.sh:run_state`:** Removing the state “## Sessions” section directly violates the requirement that `seams state` retain its seam-scoped section; `run_state` currently delegates that section to `print_seam_sessions`.

6. **blocker — Design Decision 1 / `bin/seams.sh:print_seam_sessions`:** `usage_rollup()` does not exist; the existing rollup is `print_seam_sessions()`. Its current projection contains only session name, agent ID, session ID, tokens, and cost, so “keeping the same yq pipeline” cannot produce the required role/model columns or raw `seams.session-usage.v1` JSON rows.

7. **major — Files Touched and Design Decisions / `bin/seams.sh:usage`, `usage_full`:** The plan limits the shell change to `cmd_sessions()` and dispatch and never scopes updates to either help function, although both currently omit `sessions` and acceptance explicitly requires both to document it.

8. **major — Files Touched / `template/shared/context-commands.md`:** This shared partial is inlined into multiple `build/pi/agents/*.md` files, but the plan omits the generated build outputs, `manifest.txt`, and `checksums.txt`. Repository policy requires those artifacts to be regenerated with `./install.sh` and committed with any shared-partial change.

9. **major — Verification:** The proposed checks do not assert latest-per-session-ID behavior, exact required columns, raw JSON schema rows, independent `--role`/`--last` behavior, full-corpus `--seam` ordering and unmatched flags, ledger byte preservation, retained state/info sections, or help text. The manual `--seam` eyeball cannot detect these contract regressions, and no full regression-suite or `./install.sh` verification command is included.
