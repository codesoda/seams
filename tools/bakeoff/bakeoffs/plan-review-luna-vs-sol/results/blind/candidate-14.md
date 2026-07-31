REQUEST_CHANGES — The plan targets the wrong checklist item and contradicts multiple explicit session, filtering, state, and ledger requirements.

1. **blocker** — `schema` front matter (`checklist_ids`) vs CH-031 / `fixture-plan-2.md`: the plan declares `[CH-032]` while the requested seam is CH-031. This misbinds the artifact to a different checklist item and cannot establish completion of the stated acceptance criteria.

2. **blocker** — Design Decision 3 (`records/usage.jsonl`) vs the CH-031 append-only contract: `cmd_sessions` is explicitly required to rewrite the ledger while listing. A read must not mutate the ledger, and compaction would also destroy the append-only history.

3. **blocker** — Design Decision 1 (`usage_rollup()`) vs `bin/seams.sh` (`print_seam_sessions`): no `usage_rollup()` function exists; the current rollup is in `print_seam_sessions`, whose yq pipeline groups by `.session_id` and keeps `.[-1]`. The proposed `group_by(.session_name)` changes the required latest-per-`session_id` rule and collapses distinct sessions sharing a name.

4. **blocker** — Design Decision 4 (`--seam` filter) vs CH-031 acceptance: excluding nonmatching rows violates the requirement that the full corpus remain listed, with unmatched rows flagged after matched rows. The plan defines neither the unmatched flag nor matched-first ordering.

5. **major** — Design Decision 5 (`seams state`) vs CH-031 acceptance and `bin/seams.sh` (`run_state`): removing `## Sessions` directly violates the requirement that `seams state` and `seams info` keep their seam-scoped section. The existing section is emitted by `run_state` and the info path calls `print_seam_sessions`.

6. **major** — Design Decision 1 and Goal vs `bin/seams.sh` (`print_seam_sessions`): the retained pipeline emits only session name, agent id, truncated session id, tokens, and cost. It does not emit the required role and model columns, so extracting it unchanged cannot satisfy the table contract.

7. **major** — Goal / Files Touched / Verification: no implementation or semantics are specified for `--role`, `--last`, or `--json`, including the requirement that JSON return raw `seams.session-usage.v1` rows. The single verification command checks only one combined filter and never checks JSON or raw-row behavior.

8. **major** — Files Touched / `bin/seams.sh` (`usage`, `usage_full`): the plan does not require updating either help block, despite the acceptance requirement that both `usage` and `usage_full` document `seams sessions`. Updating only `context-commands.md` leaves the CLI help contract undocumented.

9. **major** — Verification: the proposed checks do not cover latest-per-session-id deduplication, all required columns, matched-first plus flagged unmatched rows, ledger byte preservation, preservation of the state/info Sessions sections, or help output. The manual `--seam 0003` eyeball is insufficient to detect these contract failures.

10. **minor** — Risks: “read-path change” understates the planned destructive ledger rewrite and the missing schema/filter behavior. Calling the change low risk does not identify the data-loss and compatibility risks introduced by the design.
