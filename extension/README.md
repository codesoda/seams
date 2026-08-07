# pi-seams-session-roll

Ends a SEAMS coordinator session at a safe point so `seams work` can relaunch it
with a fresh context window.

## Why

A SEAMS coordinator session is long-lived and gets expensive as it grows: every
late turn drags the whole accumulated transcript. That context is pure overhead,
because SEAMS keeps durable state in artifacts rather than in the conversation
— `seams state` and `seams progress` reconstruct it, with one live `seams
handoff` packet added only at the focused handoff stage. A fresh session is
cheap; a long one is not.

## How the roll is triggered

Two independent halves, so no step depends on the model judging its own context:

- **Arm** — `ctx.getContextUsage()` crosses `SEAMS_ROLL_THRESHOLD_PERCENT`
  (default 65). This is measured from real usage, not self-assessed.
- **Fire** — `seams roll-check` reports the moment is interruption-free.

Arming never exits on its own. If context fills mid-seam the roll waits, so no
human gate, no running specialist and no uncommitted work is ever cut off.

The safe point is `phase: seams_in_progress`, `stage: handoff` with exactly one
OPEN PR whose immutable diff range owns the focused artifact's full
ledger-recorded commit. The PR head must contain that commit and its base must
exclude it. This admits pushed fixup descendants while rejecting stale PRs that
merely share the checkout branch and later stacked PRs that only inherit the
commit from their base.

The roll predicate deliberately reuses the same top-level resolver as `seams
handoff` and verified `seams record ... --source pr:*`. A cold start receives
that focused packet and resumes `seam-github` on its selected PR. Branch is only
diagnostic metadata. Unique MERGED, ambiguous, closed-only, unpublished,
missing-`gh`, malformed, authentication/network/API, and compare-proof results
all fail closed, as do every non-handoff and human-gate stage.

The predicate lives in `seams roll-check`, not here, because every clause is
SEAMS semantics with scenario coverage. This extension is only a
schema-validating trigger: it requires the `seams.roll-check.v1` key types and,
for `safe: true`, the expected phase/stage, a nonempty string PR, and the exact
`.seams/.session-roll` sentinel.

## Why a sentinel file

`ctx.shutdown()` and a human pressing Ctrl+D both exit cleanly, so exit status
cannot carry intent. The extension writes `.seams/.session-roll` immediately
before requesting shutdown, and `seams work` relaunches if and only if that file
is present. The write path is pinned to `<cwd>/.seams/.session-roll` rather than
trusted from JSON, so alternate or traversal payloads cannot redirect it. A
human quitting always wins.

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
