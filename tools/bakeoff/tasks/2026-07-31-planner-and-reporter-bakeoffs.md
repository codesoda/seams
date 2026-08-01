# Task: Build + run planner-opus-vs-fable and reporter-budget bake-offs

**Status**: open
**Priority**: P2 — independent of the harder-fixtures track; can run in
parallel with it in a separate session.
**Read first**: `tools/bakeoff/AGENTS.md`, `tools/bakeoff/BAKEOFFS.md`,
the STUBs: `bakeoffs/planner-opus-vs-fable/STUB.md`,
`bakeoffs/reporter-budget/STUB.md`.

## Part 1 — planner-opus-vs-fable

Validates the biggest untested model change: fable-5 → opus-5 for
planner/scoper (made 2026-07-27 on DeepSWE implementation data; plan
AUTHORING quality was extrapolated, never measured).

- Variants: opus-5 high (incumbent) / fable-5 xhigh (deposed) / opus-5 medium
  (budget arm). Identical briefings; per-variant model+thinking in config.
- Tasks (need 3 per the floor): reuse
  `bakeoffs/writing-style-vs-ste/tasks/task-1.md` (CH-002 slot-lint plan) as
  task-1; author 2 more plan-authoring tasks. **Use real cadence master-plan
  material as the seed**: `~/projects/cadence/.worktrees/*/.seams/GH-*/`
  contains real scope files (`NNNN-*-scope.md`) and the plans that answered
  them — pick two checklist items from different domains (e.g. gh-1128's
  Cloudflare/ALB infra work, gh-1001's webhook member-sync work), copy the
  needed context into self-contained task files in the seams repo (generators
  cannot read ~/projects/cadence), and strip/rename anything sensitive.
- Scoring: `rubrics/planning-artifacts.md` (no answer key — authoring has no
  ground truth). Mitigate the known rubric-ceiling problem: add a **decision
  traps** section to each task (5-8 known-hard calls a good plan must pin,
  derived from what the real plan actually had to decide) and instruct judges
  to check coverage of each trap explicitly in their notes.
- Composite: weights quality 0.7 / speed 0.1 / cost 0.2; unitPrice from
  DeepSWE means: opus-high 6.08, fable-xhigh 13.41, opus-medium 3.29.
- 3 variants × 3 tasks × 5 samples = 45 candidates. Est. $25-35 (plans are
  long artifacts; judge load is the driver). State the estimate, record
  actuals.
- Decisions it can change: `template/pi/agents/{master-planner,seam-planner,
  seam-scoper}.md` model/thinking pins. Note current pins: planner high /
  scoper medium, all opus-5.

## Part 2 — reporter-budget

Is opus-5 low the right reporter, or can haiku do it / is sonnet-class needed?

- Variants: opus-5 low (incumbent) / haiku-4-5 (budget) / sonnet-4-6 (mid).
- Fixtures: 3 "evidence packs" — approved plan excerpt + implementer summary
  + verification run table + staged-file list + diff summary — from which the
  reporter writes the seam report. **Seed from real cadence pairs**: gh-1001
  has complete plan+report pairs (e.g.
  `0001-CH-001-snapshot-race-guards-{plan,report}.md`) — reconstruct the
  evidence pack a real report was written from, self-contained in the repo.
- Answer key per pack: the claims a correct report MUST make (verification
  outcomes with exact run-ids, divergences that must be surfaced) and traps
  (evidence that does NOT support a tempting claim — e.g. a passing subset
  run that doesn't cover the full suite; an unowned TODO that must appear in
  Deferred Cleanup). Criteria: claims_accuracy, completeness (both keyed),
  format_discipline (Human Summary rules, delta-not-design), slop. New rubric
  `rubrics/report-authoring.md`.
- Watch for the haiku fabrication temperament (scout-model run: haiku invented
  evidence under pressure) — the key should make fabrication detectable
  (any run-id not in the pack is invented).
- Composite: quality 0.5 / speed 0.2 / cost 0.3. unitPrice: opus-low ~1.66,
  haiku ~0.30, sonnet-4-6 ~5.52 (DeepSWE task means — flag as estimates).
- 3 × 3 × 5 = 45 candidates. Est. $20-30.
- Decisions: `template/pi/agents/seam-reporter.md` pin (currently opus-5 low).

## Process reminders (hard rules)

- ≥3 tasks × ≥5 samples × 3 judges before pin changes; gap must exceed
  within-variant sd; sub-0.3 gaps on subjective criteria are harness noise
  (documented repeatability drift).
- Never edit fixtures/keys after generation starts.
- Cost estimate before launch; actuals from the workflow run record into the
  ledger. Ledger entry + backlog row per run; `## Outcome` appended here.
- Template changes via `template/` + `./install.sh` + commit all four
  artifacts; propagate model pins to `~/projects/cadence/.worktrees/*/
  .pi/agents/` and `.worktrees/hybrid-seams` when a pin changes (see
  BAKEOFFS.md 2026-07-31 entries for the exact propagation pattern).

## Pre-registered predictions (score in Outcome)

- Planner: opus-5 high ≥ fable-5 xhigh on decision-trap coverage (the swap
  was right); opus-5 medium within noise of fable-5 xhigh at 1/4 the price.
- Reporter: haiku fabricates or over-claims in ≥1/15 samples (temperament);
  opus-low vs sonnet-4-6 quality gap < sd (the cheap pin holds).

## Correction note (2026-08-01)

The model comparisons remain historical evidence at an unproven common/default effort; requested high/xhigh/low values were not persisted by the pre-fix workflow. Model pins are narrowed, effort pins are provisional. See `../audits/2026-08-01-thinking-passthrough-impact.md`; reporter rerun: `2026-08-01-rerun-reporter-low.md`.

## Outcome (2026-07-31)

Both runs executed same-session; full stats in `BAKEOFFS.md` (entries
2026-07-31 planner-opus-vs-fable, run ms8ma168-ck2m2d; reporter-budget, run
ms8mava8-r1i9t1). Both hit Anthropic 429 pauses (two 45-candidate
all-Anthropic runs in parallel); journaled resumes completed them, but run
records carry only post-resume cost ($2.30 / $2.10) — true totals est.
$18–28 / $8–14 vs estimates $25–35 / $20–30.

**Design deviations** (recorded in the ledger): writing-style task-1 was NOT
reused — CH-002 has since been implemented in `bin/seams.sh`, so generators
could read the answers off the repo; replaced with a third cadence-seeded
task (RL-412 Cloudflare preflight decision gate). Decision traps went into a
hidden judges-only key rather than the task files — visible traps would be
enumerated by every model and recreate the rubric ceiling.

**Part 1 — planner**: quality three-way tie (C opus-medium 4.737 / A
opus-high 4.726 / B fable-xhigh 4.707; gaps ≪ sd). trap_coverage the only
discriminator: A 4.07 > C 3.96 > B 3.71. Composite: C 0.943 decisive.
Decisions: **fable→opus swap validated** (fable trails traps at 2–4× price;
no restoration); **medium downgrade HELD** — pack-fed authoring removed the
long-horizon discovery component where thinking depth is known to matter
(DeepSWE, scout-model); no pin changes.

**Part 2 — reporter**: A opus-low swept 5.000 on all criteria (sd 0.0); C
sonnet 4.839 dominated on all three facets; B haiku 4.222 with 4-5/15
samples fabricating or over-claiming (invented symbols, gap-softening at the
gate). Composite favored haiku (0.903) on price alone; quality overrides per
role stakes. Decision: **opus-5 low pin CONFIRMED**, no file changes.

**Prediction scoring** (pre-registered above): all four right —
(1) opus-high ≥ fable-xhigh on trap coverage: RIGHT (4.07 vs 3.71).
(2) opus-medium within noise of fable-xhigh at 1/4 price: RIGHT (4.737 vs
4.707, gap ≪ sd). (3) haiku fabricates/over-claims ≥1/15: RIGHT (4-5/15).
(4) opus-low vs sonnet gap < sd: RIGHT (0.16 < 0.254).

**Status**: closed. No template changes; no propagation needed. Follow-up
candidate noted in the ledger: planner-thinking-discovery (discovery-
inclusive test before any high→medium planner downgrade).
