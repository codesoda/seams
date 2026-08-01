# Task: Run calibration-v2 (demotion-biased severity prompt A/B)

**Status**: open
**Priority**: P2 — unblocked 2026-07-31 by `bakeoffs/hard-review-fixtures/`.
**Read first**: `tools/bakeoff/AGENTS.md` (judgment + statistical floor),
`tools/bakeoff/BAKEOFFS.md` (especially the 2026-07-31
severity-calibration-prompt entry — v1's ladder BACKFIRED — and the
hard-review-fixtures entry), `bakeoffs/calibration-v2/STUB.md`,
`bakeoffs/hard-review-fixtures/README.md` (fixture provenance + caveats).

## The question

Can a demotion-biased severity prompt fix the persistent ~3.0-3.4
severity_calibration floor on sol-high reviews **without recall cost**?
v1 (an explicit blocker/major/minor ladder) inverted its intent: sol
pattern-matched 6-9 findings per review into the blocker definition
(1.89 vs 3.09 baseline, all 15 pairs). The lesson: plausible calibration
prose can backfire — this rewrite must be tested before any template ships.

## Design

- **Prompt A/B on gpt-5.6-sol high only.** One variable: the briefing file.
  - A = `bakeoffs/hard-review-fixtures/variants/A-sol.md` verbatim (baseline).
  - B = same file + a demotion-biased block, exactly this bias: "default to
    major; blocker requires an acceptance-criteria violation or false
    ground-truth claim you can quote from the context pack; when unsure,
    demote; expect most findings to be major or minor."
  - Do NOT bundle the queued report-reviewer omission-nudge line ("enumerate
    decisions the plan left open; confirm the report surfaces each") into B —
    that is a second variable. If budget allows, run it as its own small A/B
    on task-report-1 afterwards; otherwise leave it queued.
- **Tasks**: all four from `bakeoffs/hard-review-fixtures/config.json`
  (task-plan-1/2/3, task-report-1) — satisfies the ≥3-domains floor.
- **Fixtures are frozen**: never edit any `fixture-*`, `context-*`, or
  `answer-key.md` once generation starts. If a fixture defect is discovered
  mid-run, archive and restart the whole run.
- Copy the library's config.json to `bakeoffs/calibration-v2/config.json`;
  variants A/B both pin `openai-codex/gpt-5.6-sol` / high, same unitPrice
  (3.47 — composite is irrelevant here; weight quality 1.0 or omit weights).
  `resultsDir` → `bakeoffs/calibration-v2/results`.
- 2 variants × 4 tasks × 5 samples = 40 candidates, 3 judges. Launch via the
  pi workflow tool (`workflow.js` + config as args), concurrency ~8.

## Measurement

- Primary: severity_calibration B−A (paired per task/sample where possible).
  The four minor-bait probes (one per fixture, marked ⚠ in the key) are the
  canonical probe — count bait-inflation rate per arm explicitly.
- Guard metric: defect_recall B−A. **B must not lose recall.** The smoke
  baseline for sol-high on task-plan-1 is 4/5/5 (mean 4.67) — there is
  headroom but it is thin; report recall against the key's per-fixture
  ladder, and also report raw defect-counts (x/17 etc.) since ladder buckets
  compress.
- Also record blockers-filed-per-review by arm (v1's failure signature was
  blocker-count inflation; v2's failure signature would be blocker-count
  collapse — seeded blockers demoted to major).
- Hardness gate (from the fixture library's caveats): if sol mean recall
  across all four fixtures is ≥4.8 in this run, the set is still too easy —
  record the run as **hold**, do not change templates, and open a
  fixture-hardening task (add connection-omission-class defects; see the
  hard-review-fixtures README design lesson).

## Ship criteria (decision this run informs)

Template edit to `template/pi/agents/{seam-plan-reviewer,master-plan-reviewer,
seam-report-reviewer}.md` ONLY if all three hold at n=20/arm:
1. severity_calibration gap (B−A) > larger within-arm sd,
2. defect_recall B−A gap > −(smaller within-arm sd) (no real recall cost),
3. seeded blockers still filed as blockers in B (no demotion of true
   blockers — check the per-sample detail, not just means).
Otherwise: record as hold with the failure mode. If shipping: edit templates,
`./install.sh`, commit template + `build/` + `manifest.txt` +
`checksums.txt` together, propagate per the BAKEOFFS.md 2026-07-31
propagation pattern.

## Cost

Estimate before launch and record actuals from
`~/.pi/workflows/projects/seams-*/runs/<runId>.json` → `tokenUsage.cost`.
Reference: severity-calibration-prompt v1 was $29.47 for 30 candidates + 34
agents; this run is 40 candidates but the hard-fixture artifacts are longer
(fixture+pack ~600 lines/task). Expect **$30-45**; judge reading load
dominates.

## Bookkeeping

Ledger entry in `BAKEOFFS.md` (setup, stats incl. bait-inflation and
blocker-count tables, $, decisions with exact files, caveats); update the
calibration-v2 backlog row; append `## Outcome` here scoring the predictions.

## Pre-registered predictions (score in Outcome)

- B improves severity_calibration by ≥0.5 vs A (the demotion bias lands).
- B does not collapse: bait-inflation rate drops without seeded blockers
  being demoted (v1's inversion does not recur in mirror image).
- Recall parity: |B−A| recall < 0.2 (calibration prose doesn't change what
  sol finds, only how it labels).

## Correction note (2026-08-01)

The prompt A/B result remains usable at the shared actual/default effort, but the configured `high` effort was not persisted by the pre-fix workflow. It does not validate a high-effort pin. See `../audits/2026-08-01-thinking-passthrough-impact.md`.

## Outcome (2026-07-31, run ms8lppo9-6z1mwf)

Run completed: 40 candidates + 3 judges + synthesis, 44 agents, 8.37M
tokens, 1099s, **$26.14** actual (estimate $35–40; task band $30–45).
Results in `bakeoffs/calibration-v2/results/`; ledger entry in BAKEOFFS.md.

**Verdict: A wins decisively — the demotion block BACKFIRED.**
severity_calibration A 3.48 vs B 2.72 (paired B−A −0.77, sd 0.685, t(19)≈5.0,
14/20 pairs favor A — gap exceeds within-arm sd). Recall guard held (A 4.93 /
B 4.95). Bait-inflation 0% in both arms (verified per candidate). B filed
6.65 blockers/review vs A's 3.80 against a key of 3 — the "quotable
AC-violation or false ground-truth claim" bar acted as a promotion license,
not a brake. Seeded blockers were NOT demoted in B.

**Hardness gate FIRED**: sol mean recall ≥4.8 across all four fixtures
(4.93/4.95 vs 4.67 smoke). Recorded as hold for recall-dependent questions;
`tasks/2026-07-31-harden-review-fixtures-v2.md` opened; ensemble-review
flipped to blocked.

**Ship criteria**: 1 failed (gap is negative), 2 passed (no recall cost),
3 passed (no true-blocker demotion). No templates edited.

**Omission-nudge follow-up**: left queued (budget existed, but the set is
saturated for recall and vendor-diverse-judges is flagged for before the
next big run).

### Pre-registered prediction scoring

1. "B improves severity_calibration by ≥0.5" — **WRONG**, and not merely
   short: B moved −0.77. Second consecutive inversion of intended
   calibration prose.
2. "B does not collapse: bait-inflation drops without seeded blockers being
   demoted (v1's inversion does not recur in mirror image)" — **WRONG in
   the interesting half**: seeded blockers were indeed not demoted, and
   bait-inflation had no room to drop (0% in both arms), but v1's inversion
   DID recur — same sign (inflation), not mirror image. The predicted
   v2-specific failure signature (blocker collapse) never appeared.
3. "Recall parity |B−A| < 0.2" — **CORRECT** (0.02). Calibration prose
   changed labels, not what sol finds.

Lesson recorded: sol treats any per-finding severity *definition* as an
argumentation target; a v3 should test a structural constraint (blocker
budget) instead of severity prose.
