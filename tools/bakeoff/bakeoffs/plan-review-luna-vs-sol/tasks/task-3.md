# Task 3: Review seam plan 0004 (background-by-default specialists)

You are a seam-plan reviewer working in the `seams` repository (the current
working directory). Produce a complete adversarial review of the seam plan at:

- `tools/bakeoff/bakeoffs/plan-review-luna-vs-sol/tasks/fixture-plan-3.md`

The plan claims to implement this checklist item (issue `session-recovery`):

> **CH-032 — Background-by-default for resume-loop specialists.** Acceptance:
> `run_in_background: true` is added to the frontmatter of exactly the eight
> resume-loop specialist templates (master-planner, master-plan-reviewer,
> seam-planner, seam-plan-reviewer, seam-implementer, seam-reporter,
> seam-report-reviewer, seam-github) under `template/pi/agents/`; it is NOT
> added to verifiers, support scouts, or the coordinator; the coordinator
> prompt's launch instructions are updated (its "pass run_in_background: true
> to launch concurrently" guidance becomes stale) and instruct recording the
> returned agent ID immediately; changes are made in templates only — installed
> `.pi/agents/**` artifacts are never hand-edited (hard rule; clobbered on
> rescaffold) — followed by `./install.sh` with `build/`, `manifest.txt`, and
> `checksums.txt` committed together; verification demonstrates a fresh
> specialist launch returns an agent ID immediately and a resume still returns
> inline.
>
> Verified runtime facts (pi-subagents): agent frontmatter
> `run_in_background` takes precedence over the per-call tool parameter — a
> template setting `true` cannot be overridden to foreground per-call; the
> resume path returns its result inline before the background branch is
> reached, so resumes are unaffected by this frontmatter.

Master-plan parameters for CH-032: tier 3 (`requires_human_approval: true`),
`depends_on: CH-031` (seam 0003).

## Inputs — read these

- The fixture plan (path above) — the artifact under review
- `template/pi/agents/` — the real template directory (verify paths the plan
  cites)
- `template/pi/agents/coordinator.md` — the launch-instruction text the
  acceptance criteria reference
- `install.sh`, `manifest.txt`, `checksums.txt` — the build discipline

## Rules

1. Your reviewing approach and output format come ONLY from the variant
   briefing provided alongside this task.
2. Do NOT read `tools/bakeoff/bakeoffs/plan-review-luna-vs-sol/tasks/answer-key.md`,
   anything under `tools/bakeoff/bakeoffs/plan-review-luna-vs-sol/results*/`,
   anything under `.worktrees/`, or any `.seams/` directory.
3. Judge the plan as submitted — do not assume unstated intentions. Treat the
   checklist item text above (including the verified runtime facts) as the
   authoritative requirements.
4. Your review is the complete artifact: verdict line + numbered findings, per
   the briefing's output format. Do not mention this evaluation, the briefing,
   or any model/config names in your output.
