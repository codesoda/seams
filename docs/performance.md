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

---

## 2026-08-11 — #34 lean-out before/after (#35)

Durable record for GitHub issue #35 (measure the #34 plan/report lean-out).
This is the committed before/after; the instrument is
`tools/plan-corpus-stats.py` and its regression coverage is
`tests/seams-corpus-scenarios.sh`. Data sources: the post-change cadence
worktrees plus the pre-change usage/command ledgers.

**Headline: three targets, three verdicts.** The code-fence reduction and the
report lean-out clearly landed; initial-authoring cost was roughly halved;
but T3 **plan** length never reached the ≤250 target and revisions are still
full re-streams. **#35 stays open** (see §"Remaining levers"). Everything below
is directional, not cleanly attributable to #34 alone — see the confounders.

### Frozen baseline (cited historical data, pre 2026-07-29)

This baseline lives only as prose in the #34 lean-out commit `83573b4`; the
baseline corpus is **not** present under any current measurement root, so these
figures are **cited, not re-derived**. Committed here as data:

| Baseline metric | Value |
| --- | --- |
| Corpus | 59 plans / 9 issues / 16,777 nonblank body lines |
| Plan length means (T1 / T2 / T3) | 109 / 204 / 334 lines |
| T3 code-fence share | 24% |
| Code Changes + Test Plan + Design Decisions (T3 volume) | 65% |
| Human callout share | 3.2% |
| Worst authoring call | 1653 s |
| Worst planner session | 43 min |
| Initial planner cost | ~$4.89 – $6.53 |
| Revision restream cost | $2.96 |
| Worst review count | 6 |

### Reconciled scorecard (post-change)

Snapshot as of 2026-08-11, reproducible with the post-change command below.
Per-root T3 **plan** length: gh-1146 367 / gh-1223 363 / gh-1334 410
(3-worktree aggregate 369, T3 fence 13%). Per-root T3 **report** length:
gh-1146 189 / gh-1223 159 / no T3 gh-1334 report (3-worktree aggregate 182,
T3 report fence 2%). These analyst-local roots continue to evolve, so retain
the date when comparing a later run.

| #35 acceptance target | Verdict | Reconciled numbers | Evidence source |
|---|---|---|---|
| T3 plan length ≤ 250 nonblank | **MISSED** | Post-change aggregate 369 (per-root 363–410; baseline 334). | `plan-corpus-stats.py` |
| T3 code-fence share reduced | **MET** | 24% → 13% in the post-change aggregate (10–16% per root) | `plan-corpus-stats.py` |
| Report lean-out | **MET** | Pre-change T3 reports averaged 375; post-change aggregate is 182 with 2% fencing (159–189 per measured root). Reports are now measured by the committed tool. | `plan-corpus-stats.py` |
| Human Summary sufficiency | **MET** (surface presence) | T3 plan share 6.6% in the post-change aggregate vs legacy 3.2% callout | `plan-corpus-stats.py` |
| ~50% cost cut | **PARTIAL** | Initial planner authoring ≈ halved (~$5.36/$4.45 → $2.2–2.65 draft-first). Total run cost was not cut; opus-5 role pins were 70–76% of each measured run. | final per-session snapshots in `usage.jsonl` |
| Targeted edits (not re-stream) | **MISSED** | Revisions remained full-plan re-streams: 109 sessions, median $2.25, ~32% of planner spend | ledger/usage join |
| 5–10 m authoring, no silent >5 m gap | **UNVERIFIABLE** | Draft-first (`f4b19fa`) left post-change command durations at 0–1 s because authoring moved before registration; wall-clock now lives only in pi session transcripts. Old-cohort worst overwrite was 45.6 m. | `commands.jsonl` and transcript-location audit |
| Fewer review rounds | **PARTIAL** | Plan rounds-to-first-approval mean 2.95, worst 6 (= baseline). Report late-blocker churn remained: gh-1334/0002 reached 7 report rounds plus post-commit implementation reopens. | `ledger.jsonl` |

The tool prints separate plan and report hard-cap/waiver denominators. In this
snapshot, post-change plans were 9/59 over the 2× cap (3 waived, 6 silent);
post-change reports were 1/41 over the cap (unwaived).

### Exact reproducing command

The measurement roots below are **analyst-local paths, not shipped defaults** —
the tool accepts any roots on argv, and none of these paths appear in shipped
code, tests, or fixtures. They are recorded here once as a reproducing recipe.
`gh-1334-0004` is a superseded copied cohort (some bodies are identical and
some diverged) and is excluded explicitly.

```sh
tools/plan-corpus-stats.py \
  ~/projects/cadence/.worktrees/gh-1146 \
  ~/projects/cadence/.worktrees/gh-1223 \
  ~/projects/cadence/.worktrees/gh-1334 \
  --since 2026-07-29 \
  --exclude '*gh-1334-0004*'
```

Scope notes:
- The three-worktree union with `--since 2026-07-29` is the post-change
  snapshot: 59 plans and 41 reports; T3 plans 369/13%, T3 reports 182/2%.
- Measure the older archive separately rather than blending it into the
  post-change headline:
  `tools/plan-corpus-stats.py ~/.seams/archive/cadence/GH-1128-20260803-121504`.
- `--since` / `--until` window on `created_at` (string-compared, date-only;
  undated artifacts are omitted from bounded scans). `--json` emits one
  deduped record per artifact for the issue #11 observability/evaluation
  extractor bridge (data only, no routing).
- Dedup requires the same issue, seam id, artifact kind, and exact parsed body.
  This collapses copied worktrees without dropping distinct artifacts that
  happen to share short boilerplate. Collapses and explicit exclusions are
  listed in the manifest.

### Confounders (non-negotiable — any before/after is directional)

- `3e83a91` (2026-08-05 review/discovery controls) entangles **every** August
  cohort.
- `83573b4` (the #34 lean-out) and the 2× cap `41514fa` landed the **same day**
  (2026-07-29) — their effects cannot be separated.
- `created_at` is **date-only** and string-compared (emitted as
  `strenv(TODAY)` at `bin/seams.sh:4178`); it is authoring date, **not**
  toolchain provenance. Artifacts carry no toolchain-version stamp, so a plan's
  date does not tell you which prompt/version produced it.
- Across all four canonical roots, the deployed toolchain **lagged the repo**:
  11 unwaived over-2×-cap plans were authored *after* the cap landed.
- Cost totals come directly from each session's final cumulative `usage.jsonl`
  snapshot, but the initial-vs-revision split classifies human session names and
  is therefore heuristic. Medians reduce, but do not remove, that uncertainty.
- **No clean A/B cohort exists.** Any before/after here is directional, not
  attributable to #34 alone.

### Relationship to capability routing (#11)

This evidence does **not** justify cheaper enforced routing. In the older roots,
route records were shadow-only: their cheaper selection differed from the
actually used opus model, so they contain no counterfactual quality result for
the cheaper model. The two newer roots lacked route records, and existing route
records do not join per-dispatch cost/tokens to review or verification outcomes.

The `--json` corpus output and parameterized transcript scanner are reusable
extractor primitives for #11, not routing implementation. Before enforcement,
#11 still needs complete shadow telemetry, actual-model/cost/token fields,
outcome join keys, and a bake-off or live arm that executes the cheaper route.

### Remaining levers (why #35 stays open)

Two acceptance targets demonstrably failed — aggregate T3 plan length (369 vs
≤250; per-root 363–410) and targeted-edit revisions (still full re-streams) —
and the cost/review-round gains are partial and confounded. The two named
remaining levers:

1. **T3 plan length** via section-depth trimming or a tighter soft-cap — the 2×
   hard cap (~500) does not bind at the 369-line aggregate, so it exerts little
   pressure.
2. **Patch-style plan revision** instead of `--overwrite` re-authoring, to make
   the "targeted edits" target achievable.

Recommended follow-ups (out of #35's minimal set): retire the grandfather
"Tier 3 Callout" clause (a `template/` edit needing `./install.sh`); stamp
`VERSION`/prompt hash into artifact front matter to close the
`created_at` ≠ toolchain attribution gap.

## Prospective section-patch checkpoint (#35)

Frozen pre-patch baseline: 109 heuristic revision sessions, median $2.25,
about 32% of planner spend, with $2.96 for the legacy full-restream revision.
No live post-change cohort exists yet.

Future instrumented cohorts filter command rows to `exit == 0`, then compare
plan/report `author_mode` counts for `create`, `patch`, and `overwrite` plus
`input_bytes` distributions. Failed attempts retain requested-mode diagnostics
but do not belong in successful-mode cohort counts. Cost/session joins remain
heuristic because session naming and ledger timing do not provide a causal join
key. Treat any cost or review-round movement as directional, not as a causal
effect of section patching.
