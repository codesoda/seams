## Context commands

To orient, run these — don't crawl plan files or grep front matter:

- `seams progress` — every seam: shipped / in flight / anomalies / next (catch up on what's shipped vs pending).
- `seams state` — phase, next_action, current_seam (+ plan/report links), and locations (artifact folder, master plan, branch).
- `seams matter <file>` — one artifact's front matter (`--fields a,b,c`, `--all`, `--json`); no `awk`/`grep` needed.

Read a full plan/report **body** only when a decision needs it.

Need more than these give? Run `seams ask --agent <your subagent type> "<what you need>"` — it points you to the right artifact and logs the gap so these commands improve. Use the subagent type you were launched as for `--agent`.
