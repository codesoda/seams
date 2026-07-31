REQUEST_CHANGES — The plan directly violates CH-031’s data-preservation, corpus-visibility, identity, and compatibility contracts and relies on a nonexistent rollup function.

1. **blocker** — **Anchor:** Design Decisions §3; `bin/seams.sh` `usage_ledger()` and `print_seam_sessions()`. **Why it matters:** Rewriting `records/usage.jsonl` to remove rows violates the append-only contract, while retaining `print_seam_sessions()`’s `usage_autocollect()` call would also make a read append to that ledger.

2. **blocker** — **Anchor:** Design Decisions §4; CH-031 `--seam` acceptance. **Why it matters:** Excluding unmatched rows is the opposite of the required full-corpus output, where matches come first and every unmatched row remains visible and flagged.

3. **blocker** — **Anchor:** Design Decisions §2; `bin/seams.sh` `print_seam_sessions()`. **Why it matters:** Grouping by `session_name` merges distinct session IDs that share a human label and fails the required latest-entry-per-`session_id` identity rule; the existing code correctly groups by `.session_id`.

4. **blocker** — **Anchor:** Design Decisions §5; `bin/seams.sh` `run_state()` and `cmd_info()`. **Why it matters:** Removing the state “## Sessions” section directly violates the requirement that both `seams state` and `seams info` retain their seam-scoped session sections.

5. **blocker** — **Anchor:** front matter `checklist_ids: [CH-032]`; Goal and CH-031 master-plan item. **Why it matters:** The plan is bound to the wrong checklist item, and existing `print_seam_sessions()` loads `checklist_ids` to construct its session-name matcher, so the mismatch also selects the wrong names for seam 0003.

6. **major** — **Anchor:** Design Decisions §1; `bin/seams.sh` `print_seam_sessions()`. **Why it matters:** The promised reuse maps only session name, agent ID, session ID, tokens, and cost, omitting the required `role` and `model` columns; its bash loop also drops rows with an empty session name, contradicting “ALL recorded sessions.”

7. **major** — **Anchor:** Design Decisions §1; `bin/seams.sh` `cmd_usage()` and `print_seam_sessions()`. **Why it matters:** No `usage_rollup()` function exists in the cited file; the current rollup is `print_seam_sessions()`, whose seam-only formatting and deduplication behavior differ from the claimed extraction source.

8. **major** — **Anchor:** Goal, Design Decisions §§1–2, and Verification; `bin/seams.sh` `usage_collect()`. **Why it matters:** The plan never defines or tests the required `--json` output of raw `seams.session-usage.v1` records, and its proposed name-based grouping does not identify the latest raw row per session ID.

9. **major** — **Anchor:** Files Touched and Verification; `bin/seams.sh` `usage()` and `usage_full()`. **Why it matters:** Neither help surface is included in the stated work or checks, despite CH-031 explicitly requiring both to document `sessions` and its options.

10. **major** — **Anchor:** Files Touched; `template/shared/context-commands.md` and `template/pi/agents/*.md`. **Why it matters:** Editing this shared partial requires regenerated `build/pi/agents/*.md` output and an `./install.sh` run to refresh install metadata and checksums, but the plan lists none of those shipped artifacts or that command.

11. **major** — **Anchor:** Files Touched `tests/sessions.bats` and Verification; `tests/run-all-scenarios.sh`. **Why it matters:** The repository test runner discovers only `tests/seams-*-scenarios.sh`, so the proposed Bats file is outside the established suite and will not run in the aggregate regression command.

12. **major** — **Anchor:** Verification. **Why it matters:** The checks do not cover append-only byte preservation, full-corpus `--seam` ordering and unmatched flags, session-ID deduplication, role/model columns, raw JSON, or retained state/info sections, so every disputed acceptance contract can regress while the plan’s checks pass.

13. **minor** — **Anchor:** Risks. **Why it matters:** Calling this a read-path change is internally inconsistent with the explicit in-place ledger rewrite, and “small ledger compaction” understates destructive deletion of historical usage rows.
