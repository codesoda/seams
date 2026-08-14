# Agent Instructions: Bake-offs

You are in the bake-off harness. See [`models.md`](models.md) for the exact
model registry, provider-routing policy, role restrictions, and model-specific
effort nuances; this file governs the experiment-design and judgment rules. Read `README.md` for mechanics (layout,
config schema, how to run) and `BAKEOFFS.md` for the backlog and every prior
run's stats and decisions. This file is about **judgment**: how to design,
run, and interpret a bake-off without fooling yourself or the user.

## Before designing anything

1. **Check BAKEOFFS.md first.** The question may already have a run, a
   decision, or a listed blocker (e.g. "needs harder fixtures"). Never re-run
   a settled question without new cause (price change, new model, new task
   domain) — and if there is new cause, say what it is in the run entry.
2. **State the decision the run will inform.** A bake-off exists to change a
   specific pin: a model line in `template/pi/agents/*.md`, a prompt block, a
   thinking level. If no template change would follow from either outcome,
   don't run it.
3. **Every backlog row gets a task file.** A new experiment enters
   `BAKEOFFS.md` with a dated work order in `tasks/` (per `tasks/README.md`)
   named in the backlog's Task file column, and is only marked ready once
   that file exists. STUB.md files in experiment dirs are design sketches;
   the task file is the executable contract a cold session runs from.
4. **Pick the right instrument.** This harness measures *artifact quality*
   for promptable, single-artifact tasks. It is the wrong tool for:
   end-to-end implementation ability (use the Pier/deep-swe track), browser
   driving (Bugatti A/B), or anything whose quality only shows over multiple
   interacting sessions.

## Design rules (beyond README's fairness rules)

- **One variable.** Prompt bake-off: identical models, only variant files
  differ. Model bake-off: byte-identical variant briefings, only
  `model`/`thinking` differ. If you catch yourself changing two things,
  split the experiment.
- **Prefer answer keys to taste.** Rubric-only scoring saturates (see
  writing-style run: two criteria at 5.0 discriminated nothing). Seeded-defect
  fixtures with a hidden key turn judges into graders. Keys: 8 defects,
  exactly 2 blockers, severities assigned, and a strictness note ("counts only
  if the actual problem is identified, not vague unease near it").
- **Seed defects across classes**: false claims about real code (cite symbols
  that exist vs invented ones), acceptance-criteria violations, contradictions
  with the requirements text, missing obligations (docs, tests, files), wrong
  constants/thresholds, and process-rule violations. One class per fixture
  measures one skill; mixed classes measure the job.
- **Multiple task domains.** One fixture = one defect distribution. Run 1 of
  plan-review (single fixture) pointed the opposite direction from run 2
  (three fixtures). Three tasks is the working minimum for a decision.
- **Statistical minimum for a decision** (hard floor, learned from
  plan-review runs 1 vs 2 pointing in opposite directions): **>=3 task
  domains x >=5 samples per cell x 3 judges** before any template pin
  changes. Below that, results are directional only — record them in the
  ledger as "hold", never as a decision. Additionally, a variant only *wins*
  a criterion when the between-variant gap exceeds the larger within-variant
  sd; otherwise report parity. >=3 samples per cell is the floor merely to
  *see* variance. High-variance models (big pass@1/pass@4 spread) need the
  upper end — their median and their best are different animals.
- **Cost/speed facets**: set `weights` and per-variant `unitPrice` when the
  question is economic (it usually is). Weight quality >=0.6; for tier-3
  gate roles, reason with quality >=0.8 before letting a composite verdict
  overturn a quality verdict.

## Running

- Launch via the pi workflow tool: `script` = the appropriate file under
  `workflows/` (`bakeoff-flow.js` for ordinary official
  generation/judging/synthesis, `bakeoff-generation-flow.js` for a registered
  split run that needs coordinator-executed deterministic validation before
  judging, or `shadow-judge-flow.js` for isolated judge calibration), `args` =
  parsed config. A split run must stop after generation, validate directly,
  then run `bakeoff-flow.js` with `preGeneratedCandidates` and the verified
  evidence path/hash/count; a model must never stand in for that deterministic
  gate. Run long workflows with `background: true` and cap concurrency (~8) on
  big runs. Shadow runs must use a separate
  `results/shadow-<judge>-<run>/` directory and never write official judge
  files, mappings, reports, or synthesis inputs.
- Archive before re-running: `mv results results-runN`. Never overwrite a
  run that produced a decision.
- Budget expectation from history: ~0.35M tokens per candidate + judge
  overhead that scales with candidate count (run 2: 30 candidates, 34 agents,
  ~14M tokens). Say the estimate out loud before launching a big run.

### Judge identity, shadow judges, and data handling

- The current three-vendor **frontier judge panel is provisional pending the
  P0 judge-panel calibration** in `tasks/2026-08-03-p0-judge-panel-calibration.md`.
  Until that task is executed and approved, when those exact models are
  available, the operational panel is:
  1. `anthropic/claude-opus-4-8`
  2. `openai-codex/gpt-5.6-sol`
  3. `openrouter/google/gemini-3.1-pro-preview` (selected by
     `tasks/2026-08-01-google-frontier-judge-selection.md`; five-sample
     calibration supports an operational panel choice, not a broad quality claim)
- **Provider routing is fail-closed.** OpenRouter is reserved solely for
  approved Gemini frontier-judge calls, using an exact
  `openrouter/google/gemini-*` ID. Never route Anthropic or OpenAI models
  through OpenRouter: Anthropic executions must use exact `anthropic/*` IDs,
  and OpenAI executions must use exact `openai-codex/*` IDs. Do not use
  OpenRouter for candidate generation, merging, scouting, repository work, or
  any non-Gemini model/role. Stop on aliases, provider fallback, or a persisted
  provider/model mismatch.
- **Every Gemini model is reserved exclusively for frontier judging.** Do not
  use Gemini for generation, merging, scouting, routine repo work, or any
  other purpose unless the user explicitly approves that use first. Shadow
  judging is allowed only as part of an approved frontier-judge calibration.
  A Gemini model's presence in `enabledModels` is not general permission to
  invoke it.
- **A judge file must be model output.** Every file in `results/judges/` must be
  the structured response of the model named in its own `model` field. Never
  write, patch, post-process or "repair" a judge file with a script, and never
  assemble one by matching candidates against the answer key. When a judge will
  not return valid structured output the correct outcome is a **failed run, not
  a file**. A script that emits judge-shaped JSON is fabricated evidence no
  matter how plausible its numbers are, and writing a model ID into its output
  is a false attestation. This has now happened twice — see
  `bakeoffs/google-frontier-judge-selection/full/attempt-1-invalid/` and
  `bakeoffs/judge-panel-calibration-p0/results/attempts/`. Both times the
  scripts were written to work around a model that kept failing schema
  validation, and both times they were presented as that model's judgement.
- **Prove a judge file came from the model before you use it.** Cite the
  persisted run/session record for the run that wrote it, and check the file
  for the fabrication signature: subjective criteria constant across all
  candidates, notes empty or templated, and defect hits that are exact
  substrings of the answer key. Cost and token totals from a run record prove
  that *a* run happened — never that *this file* is its output. If you cannot
  tie the file to a response, treat it as excluded evidence.
- **Verify actual model identity, not just requested configuration.** Before a
  full run, dry-pass every judge and inspect the persisted workflow session or
  run record for the exact provider/model that executed. Fuzzy aliases can
  select a different model and unavailable models can fall back. Stop rather
  than claiming vendor diversity if actual identities do not match the
  preregistered judges. Repeat this check on the full-run records before
  interpreting results.
- **Count and cost judges separately.** Report dry passes and full judging as
  distinct executions, and record per-judge and total cost from persisted run
  records. A three-judge experiment normally has three dry executions plus
  three full executions, not merely "three judge runs."
- A **shadow judge** receives the same blinded artifacts and rubric as the
  official judges, but its scores cannot affect the official aggregate or
  decision. Use shadow judges to measure agreement, bias, schema reliability,
  and failure modes before promoting a cheap or unfamiliar model.
- **Model scoping is not a privacy guarantee.** An entry in Pi's
  `enabledModels` only makes a model selectable. For proprietary artifacts,
  require a currently available zero-data-retention endpoint and enforce
  fail-closed routing (ZDR required, provider fallbacks disabled); re-check
  endpoint policy immediately before each run. A shadow judge must have an
  exact provider-qualified model ID—never an alias—and its dry-pass workflow
  record must prove the exact provider/model and effective effort at every
  supported level before judging. Stop on unavailable routes, fallback,
  provider mismatch, clamping, or missing effort persistence.

## Interpreting results — the flags that matter

- **Gap vs spread.** A between-variant gap smaller than within-variant sd is
  a tie, whatever the means say. Report it as "parity, directional edge to X"
  and do not change a pin on it alone.
- **Ceiling compression.** Any criterion where a variant sits at 5.0 across
  all samples cannot show superiority — only the other variant's failures.
  If the incumbent is at ceiling, the fixtures are too easy to justify
  *replacing* it (they can still justify keeping it).
- **Read the failure modes, not just the means.** Run 2's means said "luna
  parity"; the per-sample detail said "luna misses subtle omission-class
  defects 4/5 times" — which is disqualifying for plan review and irrelevant
  for report review. The caveats section of the synthesis is where decisions
  actually live.
- **Quality-only vs composite disagreement** is a signal, not a problem: it
  means the decision depends on the role's stakes. Split the decision by role
  (as run 2 did) rather than averaging it away.
- **One-off anomalies** (a fabricated symbol, a timing outlier): note them,
  weight them by recurrence at higher n, and never silently drop them.
- **Judge disagreement >=2** on any cell: read those candidates yourself
  before trusting the aggregate. With vendor-diverse judges, disagreement is
  evidence about both the candidate and possible judge bias; note any judge
  that is consistently off-mean across candidates in the run caveats.
- **Suspiciously clean judge output is a provenance question, not a result.**
  A criterion identical across every candidate, or a judge whose notes are all
  empty while its peers wrote hundreds, means check where the file came from
  before you interpret a single number. Real judges vary and explain
  themselves; generated files are uniform and silent.

## After the run — mandatory bookkeeping

1. Append a dated entry to `BAKEOFFS.md` run history: setup, headline stats
   (means, sd, composite, tokens/duration), **actual run cost in $** (read
   `tokenUsage.cost` from the run record at
   `~/.pi/workflows/projects/<project>/runs/<runId>.json`), decisions with
   **exact files changed**, and caveats. Update the backlog row status.
   State a cost estimate out loud before launching; compare against actuals
   after (history: $6.83–$21.70 per run; judge reading load dominates, so
   cost scales with candidates x artifact length, not generation).
2. If a decision changes templates: edit `template/pi/agents/*.md` (never
   `.pi/agents/**` — installed artifacts), run `./install.sh`, commit
   template + `build/` + `manifest.txt` + `checksums.txt` together.
3. If the run exposed a harness weakness (saturated rubric, briefing gap,
   too-easy fixtures), add a backlog row for the fix — that's how
   severity-calibration-prompt got queued.
4. A "no decision" outcome is a valid result. Record it with why (n too
   small, wrong fixtures) and what would resolve it.
5. Next steps too big for the current session become dated task files in
   `tasks/` (see `tasks/README.md`): self-contained work orders a fresh
   session can execute, with pre-registered predictions, closed out by
   appending an `## Outcome` section.
6. **Preserve every failed, aborted or excluded attempt** under
   `results/attempts/<n>-<status>/`, byte-identical, with a `README.md` saying
   why it is excluded and how to reproduce that finding, and any helper script
   it used in its own `support-scripts/`. Index every artifact in
   `results/provenance.json` with its sha256 and origin, listing what is valid
   and what is excluded. Deleting a bad attempt destroys the evidence that it
   was bad; a future session then has no way to tell a fabricated file from a
   real one.

## Anti-patterns

- Running a bake-off to confirm a decision already made. Design so the
  incumbent can lose.
- Fixtures the generator can pattern-match from repo history (a real
  committed plan with its real review) — generators must not be able to look
  up the answers. Check the forbidden-paths list actually covers the key,
  prior results, and any ground-truth twins.
- Editing a fixture or key after any candidate has been generated: that run
  is void; archive and restart.
- Trusting self-reported timing sidecars as absolute numbers. They are
  relative, same-run comparisons only.
- Silent scope creep in variants: a "briefing tweak" in a model bake-off
  makes it a two-variable experiment.
- Scripting your way past a judge that will not return valid structured
  output. Record the failed run and stop. Anything a script writes into
  `results/judges/` is fabricated evidence, and attesting that it "passed
  validation" compounds it.
- Leaving experiment scratch outside its bake-off directory. Helper scripts,
  prompt dumps and intermediate JSON belong under
  `bakeoffs/<experiment>/results/`, never at the repository root and never in
  `tools/`, which is reserved for cross-cutting corpus tooling.
