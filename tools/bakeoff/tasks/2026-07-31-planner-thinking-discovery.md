# Task: Build + run planner-thinking-discovery (opus high vs medium, discovery-inclusive)

**Status**: open
**Priority**: P2 — follow-up to planner-opus-vs-fable (2026-07-31 ledger
entry), which found opus-5 medium quality-tied with opus-5 high on plan
authoring (overall 4.737 vs 4.726, trap_coverage 3.96 vs 4.07 — sub-0.3
harness noise) at 54% of the price, with an identical per-sample failure
signature. The downgrade was HELD because that run's tasks were pack-fed:
context packs pre-did the repo discovery, and thinking-level effects are
long-horizon (DeepSWE; scout-model run: "no effort cliff at lookup scale").
This run closes that gap: same comparison, but the generator must do its own
discovery in a real repo.
**Read first**: `tools/bakeoff/AGENTS.md`, `tools/bakeoff/BAKEOFFS.md`, the
2026-07-31 `planner-opus-vs-fable` ledger entry, and
`bakeoffs/planner-opus-vs-fable/tasks/decision-traps.md` (trap-key format to
copy).

## Decision this informs

`template/pi/agents/{master-planner,seam-planner}.md` thinking pin (currently
`high` on `anthropic/claude-opus-5`; unit prices from DeepSWE means:
opus-high ≈ $6.08/artifact, opus-medium ≈ $3.29). If medium holds parity on
trap_coverage WITH discovery included, downgrade both pins (and re-examine
seam-scoper, already medium). If high wins trap_coverage beyond noise, the
high pin is confirmed and the question is settled.

## Design

- **Variants (2)**: A = opus-5 `high` (incumbent) / B = opus-5 `medium`.
  Byte-identical briefings (copy
  `bakeoffs/planner-opus-vs-fable/variants/A-opus-high.md`, drop the
  "Context Pack is your only authority" bullet — replaced by discovery
  rules). One variable: thinking.
- **Tasks (3, discovery-inclusive)**: plan-authoring against THIS repo
  (`bin/seams.sh` + `template/shared/` + `tests/`), for **checklist items
  that are NOT implemented** — the fixture author must verify each is absent
  from `bin/seams.sh` before writing the task (grep the obvious symbols;
  this is the contamination check that disqualified reusing the
  writing-style CH-002 task). Author three plausible master-plan checklist
  items in different sub-domains, e.g.:
  1. a new `seams` CLI validation behavior (front-matter or body contract)
     — forces discovery of `fm_get`/yq collapse behavior, the unconditional
     dispatch tail, `validate_record_artifact` vs `matter_check_file` hook
     duality, and the legacy byte-compat guarantee;
  2. a new lifecycle/ledger behavior (`seams record`/`seams state`) —
     forces discovery of `records/ledger.jsonl` conventions, stage
     computation, and the record-scenarios byte-compat suite;
  3. a new template/install surface (`template/shared/` partial +
     `install.sh` regeneration) — forces discovery of the
     build/manifest/checksums contract and install-scenarios tests.
  Each task file: the checklist item + acceptance criteria + parameters +
  the standard rules block (style authority = briefing; forbidden paths:
  `.worktrees/`, any `.seams/`, `tools/bakeoff/` beyond the task+briefing;
  no hints; decisions-not-mechanics; output plan only). NO context pack —
  the repo is the pack: "read enough of `bin/seams.sh` and `tests/` to pin
  real function names and insertion points."
- **Traps (hidden key, 6-8 per task)**: the fixture author does the
  discovery FIRST and derives traps from what a strong plan must find in the
  repo — e.g. the `fm_get` absent/null/empty collapse (yq tag checks, not
  regex), the source-only test-hook necessity (dispatch tail runs
  unconditionally), record-scenarios-must-stay-green-unchanged as the
  byte-compat net, `install.sh` commit-together rule. A trap counts only if
  it requires having actually read the code. Key file lists per-trap: what a
  strong plan pins / tempting wrong / which repo facts (file:line) make it
  discoverable. Reuse `rubrics/planning-artifacts-traps.md` unchanged.
- **Config**: copy `bakeoffs/planner-opus-vs-fable/config.json`; 2 variants,
  weights 0.7/0.1/0.2, unitPrice 6.08 / 3.29, `generatorTier` big,
  `judgeTier` big, 5 samples, 3 judges. 2 × 3 × 5 = 30 candidates.
- **Timing matters here**: discovery time is part of the measurement — keep
  the sidecar protocol; report mean durations prominently (medium being
  faster at parity strengthens the downgrade; medium being slower or
  spinning on discovery is itself a finding).

## Process reminders (hard rules)

- ≥3 tasks × ≥5 samples × 3 judges before any pin change; a variant wins a
  criterion only if the gap exceeds the larger within-variant sd; sub-0.3
  gaps on subjective criteria are harness noise.
- Contamination check is mandatory per task: the planned surface must not
  already exist in the repo, and no shipped plan for it may exist anywhere a
  generator can read (`grep -r` the feature's obvious names, check
  `.worktrees/hybrid-seams/.seams/` — forbidden-path rules only defend
  against reading, not against pattern-matching a committed twin).
- Never edit fixtures/keys after generation starts.
- Run via the workflow tool (`workflow.js` + config as args). **Run all-
  Anthropic workflows one at a time, concurrency ≤6** — two parallel
  45-candidate Anthropic runs hit account 429s on 2026-07-31 and needed
  multiple manual `/workflows resume` calls, splitting cost records.
- Cost estimate out loud before launch (comparable: planner-opus-vs-fable 45
  candidates est. $18–28 actual; 30 discovery-inclusive candidates read more
  repo — est. $15–25). Actuals from the run record; ledger entry + backlog
  update + `## Outcome` here.
- If a pin changes: edit `template/pi/agents/*.md`, run `./install.sh`,
  commit template + `build/` + `manifest.txt` + `checksums.txt` together;
  propagate to `~/projects/cadence/.worktrees/*/.pi/agents/` and
  `.worktrees/hybrid-seams` per the BAKEOFFS.md propagation pattern.

## Pre-registered predictions (score in Outcome)

1. With discovery included, opus-high beats opus-medium on trap_coverage by
   MORE than the pack-fed run's 0.11 — the thinking effect appears at
   horizon. (If this gap exceeds sd, keep high; prediction is that it will
   be visible but may not clear sd at n=15/variant.)
2. opus-medium's mean generation duration is within 15% of opus-high's
   (medium does not spin on discovery).
3. Overall means stay within noise (the tie reproduces); the decision hinges
   on trap_coverage + duration, not overall.
4. Decision forecast: if trap_coverage gap < sd AND duration parity →
   downgrade planner pins to medium; any above-sd trap gap → high confirmed.
