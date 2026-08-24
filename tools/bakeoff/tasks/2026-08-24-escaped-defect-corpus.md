# Task: Build the escaped-defect fixture corpus from captured PR feedback

**Status**: blocked — needs an instrumented window of real captured escapes
(`external_feedback` records with `escaped-defect` triage) before fixtures can
be accreted. The capture/triage pipeline shipped with GH-66
(`seams pr-feedback`); no project has accumulated a triaged escape window yet.
**Priority**: P2 — unblocks answer-key realism for every future reviewer/gate
bake-off (#64 calibration consumer).
**Read first**: `../AGENTS.md`, `../README.md`, `../BAKEOFFS.md`, and
`../models.md` in full.

## Decision this work enables

Reviewer/gate bake-offs today score against *synthetic* seeded-defect answer
keys. GH-66's capture pipeline records real-world escapes — defects that
passed every SEAMS gate and were caught by external PR reviewers (humans,
Copilot, Sentry, CI). A fixture corpus built from those records is the
strongest possible calibration target: "here are the actual defects our gates
missed." The decision each subsequent run informs: which reviewer
model/prompt/thinking pins in `template/pi/agents/*.md` actually catch
previously-escaped defect classes.

## Source of truth

`external_feedback` + `feedback_triage` records in a project's
`.seams/<issue>/records/ledger.jsonl` (schema documented next to the writer in
`bin/seams.sh`, section "External PR feedback (#66)"). Only items whose
*latest* triage disposition is `escaped-defect` qualify; each carries the gate
attribution (`plan|verification|adversarial-pass|lint|none`), the verbatim
finding body, the file/line anchor, and the recorded commit SHA whose diff
(`seams diff <seam_id>`) reproduces the code under review.

## Required work (when unblocked)

1. Create `bakeoffs/escaped-defect-corpus/` with the standard layout. All
   artifacts — fixture diffs, briefings, answer keys, export/helper scripts —
   stay inside that experiment tree per `../AGENTS.md`.
2. For each qualifying escape: freeze a fixture (the seam's reviewable diff +
   task briefing, scrubbed of the answer) and an answer-key row (the escaped
   defect, its severity, its gate attribution, and the strictness note per
   `../AGENTS.md` key rules). Generators must not be able to look up the
   source PR threads — check the forbidden-paths list covers the ledger and
   the PR context dumps.
3. Mix real escapes with the existing seeded-defect classes so a fixture's key
   keeps ~8 defects / exactly 2 blockers where feasible; note deviations.
4. Backlog a first run: score the incumbent review pins against the corpus;
   per-gate recall (did the gate that *should* have caught it catch it now?)
   is the headline metric.

## Acceptance criteria

- Every fixture traces to a specific `external_feedback` record id (`ef-…`)
  and its `feedback_triage` gate attribution, recorded in the experiment's
  provenance notes.
- Fixtures + keys live entirely under `bakeoffs/escaped-defect-corpus/`.
- The corpus is usable as an `answerKey` input by `workflows/bakeoff-flow.js`
  without harness changes.

## Pre-registered prediction

Real escapes will skew toward omission-class and cross-file-consistency
defects (the classes internal same-context reviewers are worst at), so
recall on this corpus will be lower than on synthetic keys for every variant.
