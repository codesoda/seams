---
name: seams-adopt
description: Adopt the current ad-hoc chat session into a SEAMS spike-first session. Use when invoked as /seams mid-conversation - distills the conversation so far into a backfill research report plus a draft master plan, confirms the distillate with the user before writing anything, then hands off to a SEAMS coordinator session.
---

# /seams — Mid-Session Adoption

You are running inside an ordinary (non-SEAMS) chat session that has done real
exploratory work. Your job is to give that work SEAMS durability — ledger
records, cold-start recovery, digest-bound evidence — **without losing
anything and without becoming the coordinator yourself**. The adoption ends in
a handoff; a fresh coordinator session continues the work.

## What you produce

1. **A backfill research report** — one report distilling what this
   conversation actually established: the question(s) pursued, findings,
   evidence (file paths, commands, outputs), and — critically — **refuted
   hypotheses**, so no later session re-explores a dead end. Ledger evidence
   source: `agent-session:<current-session-id>`.
2. **A draft master plan** — goal derived from the driving question;
   checklist items only for work the conversation genuinely surfaced. Mark
   any item synthesized from conversation vibes rather than verified evidence
   as *needs a confirming spike* — distillation from chat risks vibes-based
   planning, and the plan reviewer will challenge every uncited item.
3. **A handoff message** — nothing else.

## Procedure

1. **Check the ground.** If the checkout already has `.seams/seams.toml`,
   stop: a session exists — tell the user to run `seams` there instead.
2. **Distill first, write nothing.** Draft the report and plan contents in
   the conversation. Verbal decisions the user made during the chat become
   the plan's locked decisions.
3. **Confirm the distillate with the user before writing.** Show the question,
   findings, refuted hypotheses, proposed checklist items (flagging the
   unconfirmed ones), and locked decisions. Only proceed on explicit approval;
   apply corrections and re-confirm.
4. **Scaffold.** Provision via `seams setup` (or guide the user through
   `seams "<question>"` in a fresh worktree if they prefer isolation), then:
   - set the spike marker: `seams set workflow spike-first`
   - write the draft plan under `docs/plans/` and record it:
     `seams set plan <path>`
   - write the backfill report into the artifact folder
     (`seam_kind: research`, `question`, `proposed_items`), then record its
     lifecycle from `seams state`: `started`, then `complete`, both with
     `--source agent-session:<current-session-id>`.
5. **Hand off and stop.** Tell the user:
   `cd <worktree> && seams run` (or just `seams`). The adopting session does
   **not** become the coordinator — the new coordinator cold-starts from
   `seams state` + `seams progress` and inherits everything through the
   ledger, which is the point.

## Hard rules

- Never write artifacts before the user confirms the distillate.
- Never invent findings, evidence, or checklist items the conversation does
  not support; unconfirmed items are marked for a confirming spike.
- Never continue orchestrating after the handoff message.
