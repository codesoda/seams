# Bake-off Task Files

Dated, self-contained work orders for fresh agent sessions. When bake-off work
spawns a next step too big for the current session (fixture authoring,
new-experiment builds, external A/Bs), write it here as
`YYYY-MM-DD-short-name.md` and launch a fresh session on it later.

Rules for task files:

- **Self-contained**: a cold session with no conversation history must be able
  to execute it. Name exact files, commands, and acceptance criteria. Link the
  governing docs (`../AGENTS.md`, `../BAKEOFFS.md`, `../README.md`) rather than
  restating them, but restate anything load-bearing that a session might skip.
- **One deliverable per file.** Split independent work into separate files so
  sessions can be spun off in parallel.
- **Lifecycle**: when a task is done, do not delete the file — append a
  `## Outcome` section (date, what shipped, ledger entry reference) so the
  folder doubles as a work log. Update `../BAKEOFFS.md` as usual; the ledger
  remains the source of truth for run results.
- Task files may pre-register predictions (per AGENTS.md: design so the
  incumbent can lose) — record them so the outcome section can score them.
