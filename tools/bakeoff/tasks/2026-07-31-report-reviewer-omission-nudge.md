# Task: Report-reviewer omission-nudge A/B (luna-xhigh)

> **Correction (2026-08-01):** The prior Luna xhigh result proves model choice only; its effective effort was not persisted by the pre-fix workflow. Keep this prerequisite queued until the exact-effort report-review rerun passes. See `../audits/2026-08-01-thinking-passthrough-impact.md`.

**Status**: open
**Priority**: P3 — run AFTER calibration-v2 reports its verdict (its outcome
may change the baseline briefing this A/B builds on; test-before-ship rule).
**Read first**: `tools/bakeoff/AGENTS.md`, `tools/bakeoff/BAKEOFFS.md`
(2026-07-31 report-review-fixture entry, decision 2 — where this nudge was
queued — and the severity-calibration-prompt entry for why it was NOT
shipped untested), `bakeoffs/report-review-fixture/` and
`bakeoffs/hard-review-fixtures/` (both fixture sets are inputs).

## The question

Does adding one line to the report-reviewer briefing — "enumerate the
decisions the plan left open or pinned, and confirm the report surfaces how
each was resolved" — fix luna-xhigh's cross-domain omission-class blindness
(missed the glossed `--by-model` decision blocker in 2/5 samples on the old
set; the same class is 0%-sol-catch on the hard set) without a
precision/slop cost?

## Design

- **Prompt A/B on gpt-5.6-luna xhigh only** (the current seam-report-reviewer
  pin). One variable: the briefing.
  - A = the report-review baseline briefing
    (`bakeoffs/report-review-fixture/variants/B-luna.md`, or its
    calibration-v2-updated successor if that run shipped prompt changes —
    use whatever the live template's briefing equivalent is at run time and
    say which).
  - B = A + the single omission-nudge line above. Nothing else.
- **Tasks (4 report-review tasks = ≥3 domains)**: reuse
  `bakeoffs/report-review-fixture/tasks/task-{1,2,3}.md` (their keys are NOT
  luna-saturated — luna's misses are exactly what B targets) plus
  `bakeoffs/hard-review-fixtures/tasks/task-report-1.md`. All fixtures/keys
  frozen — never edit after generation starts.
- New experiment dir `bakeoffs/report-reviewer-omission-nudge/` with its own
  config.json (copy report-review-fixture's; both variants pin
  `openai-codex/gpt-5.6-luna` xhigh; rubric `rubrics/report-review.md`;
  answer keys: judges need BOTH keys — point `answerKey` at a small combined
  file that references the two, or run as two judged passes; keep it simple
  and document what you did).
- 2 variants × 4 tasks × 5 samples = 40 candidates, 3 judges.

## Measurement

- Primary: hit rate on the omission-class seeded defects specifically (old
  set: report-3 #2 glossed `--by-model` blocker, report-1 #6/#7; hard set:
  R1 #3 glossed `completed_at = NULL` blocker) — per-defect table, not just
  recall means.
- Guard: precision and slop B−A (the failure mode to watch: the nudge makes
  luna enumerate open decisions as padded findings — v1-severity-ladder-style
  inversion where instructed structure becomes noise).
- Also record: calibration on the minor-bait probes (the enumerate
  instruction must not upgrade style omissions to blockers).

## Ship criteria

Add the line to `template/pi/agents/seam-report-reviewer.md` only if:
omission-class hit rate improves by more than within-arm spread AND
precision/slop losses < 0.2. Then `./install.sh`, commit template + `build/`
+ `manifest.txt` + `checksums.txt`, propagate per the BAKEOFFS.md 2026-07-31
propagation pattern. Otherwise record hold with the failure mode.

## Cost

Luna generation is cheap ($0.61/artifact); judges dominate. 40 candidates
over medium-length reports: expect **$15-25**. State the estimate before
launch; record actuals from the workflow run record.

## Bookkeeping

Ledger entry + new backlog row status update + `## Outcome` here.

## Pre-registered predictions (score in Outcome)

- B lifts luna's omission-defect hit rate from ~60% to ≥85% on the seeded
  glossed-decision blockers.
- B costs ≤0.2 precision (enumeration stays scoped; the v1-style inversion
  does not recur).
- B does not fix the hard-set connection-omission class (R1 #9-style
  doc-pointer defects) — enumeration helps decisions-left-open, not
  quoted-text connection; expect that class to stay majority-missed.
