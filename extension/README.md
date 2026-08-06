# pi-seams-session-roll

Ends a SEAMS coordinator session at a safe point so `seams work` can relaunch it
with a fresh context window.

## Why

A SEAMS coordinator session is long-lived and gets expensive as it grows: every
late turn drags the whole accumulated transcript. That context is pure overhead,
because SEAMS keeps its durable state in artifacts rather than in the
conversation — `seams state` and `seams progress` reconstruct everything. A
fresh session is cheap; a long one is not.

## How the roll is triggered

Two independent halves, so no step depends on the model judging its own context:

- **Arm** — `ctx.getContextUsage()` crosses `SEAMS_ROLL_THRESHOLD_PERCENT`
  (default 65). This is measured from real usage, not self-assessed.
- **Fire** — `seams roll-check` reports the moment is interruption-free.

Arming never exits on its own. If context fills mid-seam the roll waits, so no
human gate, no running specialist and no uncommitted work is ever cut off.

The safe point is `stage: handoff` with the PR already open. There the code is
committed and pushed, every specialist for the seam has finished, and the only
outstanding work is a zero-token CI wait that the coordinator already knows how
to recover on a cold start:

> On a cold start at `stage: handoff`, recover the PR deterministically from the
> artifact branch (`gh pr list --head <branch>`), then relaunch `seam-github` in
> resume-watch mode — or record `complete` directly if checks are already green.

The roll's precondition is deliberately the same `gh pr list --head <branch>`
that recovery runs, so "safe to roll" means literally "recovery will succeed".
Every other state fails closed, including the human-gate stages: a live
`/discuss` session has no recovery path and must never be interrupted.

The predicate lives in `seams roll-check`, not here, because every clause is
SEAMS semantics with scenario coverage. This extension is only the trigger.

## Why a sentinel file

`ctx.shutdown()` and a human pressing Ctrl+D both exit cleanly, so exit status
cannot carry intent. The extension writes `.seams/.session-roll` immediately
before requesting shutdown, and `seams work` relaunches if and only if that file
is present. A human quitting always wins.

## Surface

| | |
|---|---|
| automatic | arms on context threshold, fires at the next safe handoff |
| `/seams-roll` | roll now; still refuses unless the point is safe |
| `seams_roll_session` | agent tool, same safety check, for a deliberate hand-off |

## Install

Installed project-locally by `seams setup`. Manually:

```bash
pi install -l "$SEAMS_HOME/extension"
```

Then run the coordinator under the supervisor:

```bash
seams work
```

`SEAMS_MAX_ROLLS` (default 25) caps relaunches so a stuck loop cannot spin.
