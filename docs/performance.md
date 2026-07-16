# SEAMS Agent Performance Log

Tracks observed agent failure rates, root causes, and the model/prompt changes
made in response. Data sources: `.seams/commands.jsonl` ledgers in project
worktrees (verdict records) and ctx local agent-session history.

Metric to watch per change: ratio of `changes_requested --target report` to
first-round `approved` per seam in the ledgers.

---

## 2026-07-15 — Seam report / report-review baseline and changes

### Baseline stats

Sample: 4 recent issues in the cadence repo (GH-909, GH-567, GH-999, GH-605),
13 seams, all report-review verdicts sourced from
`agent-session:seam-report-reviewer-*` (verified not master-plan or seam-plan
reviews). Models at time of sample: reporter `anthropic/claude-sonnet-5`,
reviewer `openai-codex/gpt-5.5`.

| Metric | Value |
| --- | --- |
| Seams reviewed | 13 |
| Approved clean on first round | 6 (46%) |
| ≥1 `changes_requested` round | 7 (54%) |
| `changes_requested --target report` rounds | 8 |
| `changes_requested --target implementation` rounds | 1 |

### Failure reasons (report-side)

| Failure mode | Occurrences | Root cause |
| --- | --- | --- |
| Staged Files section ≠ `git diff --cached --name-status` (incl. gitignored `.seams/` entries listed; one miss survived to round 2) | 4+ rounds | List written from memory, never regenerated after final staging |
| Evidence overclaims — cited a Bugatti `report.md` whose own Status said FAILED as proof of pass; claimed a clean 18/18 run when transcripts showed manually adapted commands | 3 rounds | Evidence paths cited without opening the files |
| Behavior claims beyond the diff — "all call sites retry with server-derived delay" when only the worker path did | 1 round | Summarized intent instead of per-call-site diff behavior |
| Invalid YAML front matter (unterminated quote) — blocked `seams record` from recording the verdict | 1 round | Report never parse-checked before return |

Evidence (ctx): pi sessions `3c6dc764` (GH-605 0002 implementation catch +
report findings), `28dae4e4` (GH-999 0002 overclaim + bad evidence citation),
`ccb4686d` (GH-605 0002 round-2 invalid YAML), `a35db5d7` (GH-605 0003 round-2
staged-files mismatch); codex sessions `65937775`, `adf278c6` (earlier
`changed_files`/staged-state findings in ai-barometer).

### Notable reviewer catch

GH-605 seam 0002: reviewer cross-referenced Bugatti transcripts against the
checked-in test suite and found suite commands that had failed and were
manually adapted mid-run, while the report claimed a clean pass —
`changes_requested --target implementation`, a real defect missed by
seam-verifier. This argues against deep downgrades of the report-reviewer
model: it is not rubber-stamping.

### Changes made (2026-07-15)

Model config (`.pi/agents/`):

- `seam-reporter.md`: model `anthropic/claude-sonnet-5` → `anthropic/claude-sonnet-4-6`.
  Rationale: report writing is evidence summarization; the review loop catches
  its mistakes. Cheaper/faster writer, one notch down rather than Haiku.
- `seam-report-reviewer.md`: model kept at `openai-codex/gpt-5.5` (a proposed
  downgrade to `gpt-5.4-mini` was reverted after the ledger data showed a 54%
  first-round rejection rate and the implementation catch above).

Prompt (`.pi/agents/seam-reporter.md`) — the recurring failures were
compliance failures, not missing rules, so each failure mode was converted
into a mandatory command-driven check:

- New Workflow step 5 "Pre-return self-check (mandatory)":
  - `seams matter <report-path>` must parse cleanly (YAML validity);
  - Staged Files section + `changed_files` front matter regenerated from
    `git diff --cached --name-status` after final staging, exact match, no
    `.seams/` entries;
  - every cited evidence file must be opened and must itself support the
    claim (transcripts over top-level status; disclose retries/adapted
    commands — never describe a run as clean unless the transcript shows it);
  - behavior claims scoped to the staged diff per call site (shared plumbing
    ≠ per-caller behavior change).
- Staged Files section spec now states it must reproduce
  `git diff --cached --name-status` verbatim; reviewers diff the two.

### Expected effect / follow-up

If the self-check works, first-round report rejections should drop well below
54%, saving roughly one review round per seam — likely worth more than either
model swap. Re-measure after the next few issues; if the sonnet-4-6 reporter's
first-round rejection rate rises instead, revisit the reporter model before
touching the reviewer.

---

## 2026-07-15 — Master plan & seam plan review churn

### Baseline stats

Same sample (cadence GH-909/567/999/605 ledgers). Models: planners
`anthropic/claude-fable-5`, reviewers `openai-codex/gpt-5.6-sol`.

| Process | Plans | Verdicts | changes_requested | approved(_with_notes) | Worst case |
| --- | --- | --- | --- | --- | --- |
| Master plan review | 4 | 24 | 19 | 5 | analytics-fdw: 7 rejections |
| Seam plan review | 16 | 48 | 33 | 15 | GH-909 0001: 6 records |

Only 5 of 16 seam plans approved with ≤1 rejection round. Compare seam
reports: 54% one-round rejection, plans average multiple rejection rounds each.

### Ranked churn causes (converged across both processes)

1. **Fix-induced defects in newly added material** (~7 master rounds, ~10 seam
   findings) — revision-added SQL/fixtures/doc snippets/gates fail next round;
   planner never executes what it writes, reviewer does (live Postgres, enum
   files, DOM selectors). Includes incomplete propagation: flagged claim fixed
   in one file, identical string left elsewhere (gh-567 `PricingDisplay.tsx`
   bounced again at R4, unchanged since R1).
2. **Unverified planner claims in round 1** (~22 master findings, ~7 seam) —
   false "already documented/shipped/covered" claims, stale crate names,
   infeasible joins. Planner prompts already mandate grep-before-claiming —
   compliance failure of claude-fable-5 at both levels.
3. **Reviewer drip-feed / escalating depth — confirmed, structural**
   (~6 master rounds, 3+ seam cases): round-N blockers on text unchanged since
   round 1 (starkest: GH-567 0004 — R1 "design validated as sound", R2 design
   BLOCKER in untouched fixture spec; GH-909 "one more secret table" three
   rounds running against unchanged migrations). Root cause: each round ran as
   a fresh reviewer session, and execution-level verification often only began
   in round 2. ~25–30% of all rejection rounds contained at least one
   round-1-visible finding.
4. **Mechanical/format bounces** (~6 seam) and cosmetic one-liner rejections
   violating the reviewers' own approve-with-notes rule (1 per process).
5. **Environmental** — see headroom note below.

Evidence (ctx): master — events 39c69899, 3032343c (fix-induced), 83705708,
53c1bd5e (round-1 claims), af21a264, f7fd10cd (drip); seam — 79aaad86,
32c925c0, fa5ccf73, e0db0511 (fix-induced), eee428cd, 0b41b323 (claims),
c104c1b0 → 86e07504 (drip).

### Headroom / ccr transport corruption (environmental)

One gh-567 master-plan round was wasted on a verdict JSON degraded to
`<<ccr:...>>` placeholders (ctx event ac8d6407); GH-909 0001 R1 reviewer text
was also corrupted (85c6083f). Attributed to the **headroom** proxy's ccr
compression: `~/.headroom/logs/proxy.log` shows 21,692 compressions with **0
retrievals** (placeholders were never expanded back). Mangled session IDs from
the same layer are the suspected cause of failed reviewer session resumes —
which forced fresh-instance re-reviews and amplified cause #3, despite
`persist_session: true` being set on all four plan agents.

**Action item (done 2026-07-15):** headroom proxy killed (`headroom proxy
--port 8788`, pid 26756) and package uninstalled (`pipx uninstall
headroom-ai`). Verified: binary gone, ports 8787/8788 clear, no
`ANTHROPIC_BASE_URL`/`OPENAI_BASE_URL` routing in shell rc files, no headroom
provider in codex/claude configs, no persistent deployment profile. Data dir
`~/.headroom/` (ccr_store.db, proxy logs) left in place as evidence.
Remaining: re-test reviewer session resume on the next SEAMS session — if
resume works, re-reviews become naturally delta-based.

### Changes made (2026-07-15)

Prompts (`.pi/agents/`):

- `master-plan-reviewer.md` + `seam-plan-reviewer.md`: added **one-shot review
  discipline** — treat round 1 as the only guaranteed look; run the full
  verification battery in round 1 (not escalating depth over rounds); declare a
  coverage surface in Claims verified; re-reviews are deltas + declared gaps; a
  new finding on unchanged text must be named as an earlier miss; cosmetic-only
  ⇒ `Approve with notes` (guardrail against one-shot pressure inducing nitpick
  padding).

No model changes: gpt-5.6-sol reviewers are finding real defects every round —
churn is planner discipline + fresh-eyes process structure, not reviewer
weakness.

### Deferred / candidate follow-ups

- Planner pre-submit self-check gate (both planners): execute every new
  SQL/fixture/command snippet before resubmission; propagation-grep every
  corrected term across the whole plan; format lint. (Same pattern as the
  2026-07-15 reporter fix.)
- If fable-5 planners keep failing claims-accuracy after the self-check gate,
  revisit planner model.
- Re-measure both churn tables after headroom removal + next 2–3 issues.
  Success: rejection rounds per plan roughly halved (removing the
  round-1-visible ~25–30% and the environmental rounds).
