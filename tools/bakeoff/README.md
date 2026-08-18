# Bake-off Harness

A/B evaluation harness for prompt/style/policy variants. Generators produce the
same artifact under different variants; blinded judges score against a rubric;
a synthesis agent aggregates per-variant results.

Agents: read `AGENTS.md` (design judgment, interpretation flags, mandatory
bookkeeping) before designing or running a bake-off. `BAKEOFFS.md` is the
backlog + run-history ledger.

## Layout

```
tools/bakeoff/
  workflows/
    bakeoff-flow.js           # candidate generation, official judging, synthesis
    shadow-judge-flow.js      # isolated perspective-judge calibration
  rubrics/<name>.md           # scoring criteria, 1-5 per criterion
  bakeoffs/<experiment>/
    config.json               # experiment definition (see schema below)
    variants/<id>-<label>.md  # one file per variant — the ONLY thing that differs
    tasks/<id>.md             # self-contained task prompt(s)
    results/
      blind/candidate-N.md    # generated artifacts, blinded
      judges/judge-N.json     # per-judge scores — model output ONLY
      mapping.json            # candidate -> variant (written at synthesis)
      report.md               # final verdict
      provenance.json         # what is valid, what is excluded, and why
      attempts/<n>-<status>/  # excluded runs, preserved as evidence
        README.md             #   why excluded + how to reproduce the finding
        support-scripts/      #   any helper script the attempt used
```

Larger experiments may nest the corpus (`results/corpus/blind/...`) when a
single results dir would be unreadable; keep the leaf names above.

**Every file an experiment produces belongs under its own `bakeoffs/<experiment>/`
directory.** Never leave analysis scripts, prompt dumps, intermediate JSON, or
scratch output at the repository root or in `tools/`. `tools/*.py` is reserved
for cross-cutting corpus tooling that is not tied to one experiment. A helper
written for one run goes in that run's `support-scripts/`, even — especially —
if it turned out to be a mistake.

Intermediates that are byte-reproducible from a preserved script plus frozen
inputs do not need preserving; say so in the attempt README instead.

`bakeoffs/**` is excluded from the repo's code-quality gate (see the root
`.aislopignore`). Experiment output is data: preserved attempts must stay
byte-identical to match their `provenance.json` sha256, so a linter pointed at
them would only ever pressure someone into editing evidence. The harness that
*runs* experiments (`workflows/`) and cross-cutting tooling (`tools/*.py`) stay
gated — a broken workflow script is a real defect, and one such syntax error was
found this way.

## config.json schema

```json
{
  "name": "experiment-name",
  "samplesPerCell": 2,
  "judges": 3,
  "judgeConfigs": [
    {"model": "anthropic/claude-opus-4-8", "thinking": "high"},
    {"model": "openai-codex/gpt-5.6-sol", "thinking": "high"},
    {"model": "openrouter/google/gemini-3.1-pro-preview", "thinking": "high"}
  ],
  "rubric": "tools/bakeoff/rubrics/planning-artifacts.md",
  "resultsDir": "tools/bakeoff/bakeoffs/<experiment>/results",
  "generatorTier": "medium",
  "judgeTier": "big",
  "criteria": ["decision_completeness", "verifiability", "density", "clarity", "slop"],
  "answerKey": "tools/bakeoff/bakeoffs/<experiment>/tasks/answer-key.md",
  "weights": { "quality": 0.6, "speed": 0.15, "cost": 0.25 },
  "requireAllCandidates": true,
  "requireAllJudges": true,
  "attestJudgeIdentity": true,
  "workspaceRoot": "tools/bakeoff/bakeoffs/<experiment>/results/workspaces",
  "auditDir": "tools/bakeoff/bakeoffs/<experiment>/results/audit",
  "preGeneratedCandidates": false,
  "preJudgeEvidence": {"path": ".../prejudge-validation.json", "sha256": "...", "validatedCandidates": 30},
  "defectIdsByTask": {"task-1": ["T1-1", "T1-2"]},
  "synthesisInstructions": ["Read mechanical audit JSON after unblinding."],
  "variants": [{ "id": "A", "label": "...", "file": "...", "model": "provider/id", "thinking": "high", "pipeline": null }],
  "tasks": [{ "id": "task-1", "file": "..." }]
}
```

## Running

Pass the contents of `workflows/bakeoff-flow.js` as the `script` of the pi
`workflow` tool, with `args` set to the parsed contents of the experiment's
`config.json`. This is the ordinary official generation/judging/synthesis entry
point. A controlled tool-use run that needs non-model validation between phases
uses `workflows/bakeoff-generation-flow.js` first, stops, runs its registered
deterministic validator directly, then runs `bakeoff-flow.js` with
`preGeneratedCandidates: true` and the verified `preJudgeEvidence` path, SHA,
and count. The generation-only flow deliberately rejects pipeline variants.
For a perspective-judge calibration, pass `workflows/shadow-judge-flow.js`
with explicit `{id,file}` blind candidates, the frozen rubric/key, an exact
provider-qualified `model`, explicit `thinking`, and a separate output file
under `results/shadow-<judge>-<run>/`. The shadow workflow validates the model
ID (no aliases/patterns), validates the requested effort, and includes model
and thinking in the schema-checked output. Shadow output must never replace
official judge files or affect the official synthesis. Run long workflows with
`background: true`, then inspect the persisted workflow run record for the
actual provider, model, and effective reasoning level before using results.

## Fairness rules

1. Only the variant file differs between cells. Same task prompt, same model
   tier, same instructions.
2. Task prompts must tell the generator: the variant file is the ONLY writing
   style authority — ignore style directives found in other repo docs.
3. Generators must not read ground-truth or other candidates' output
   (list forbidden paths in the task file).
4. Artifacts must not reveal their variant (no style-guide names in output).
5. Judges see only blind candidate files + the rubric. The candidate->variant
   mapping stays inside the workflow until synthesis.
6. `samplesPerCell >= 2` — single samples measure generation variance, not the
   variant.

## Model bake-offs

A variant may pin `model` (and `thinking`); when set, the model overrides
`generatorTier` for that variant's generators. For a fair model bake-off the
variant briefing files must be **identical** — the model is the only variable
(fairness rule 1, inverted). For objectively scorable tasks (e.g. reviewing a
fixture with seeded defects), set `answerKey`: judges read it as ground truth;
task files must list it as a forbidden path for generators.

Set `judgeConfigs` to pin each judge's exact `model` and `thinking`. Its length
sets the judge count. `judgeModels` remains a compatibility shorthand, and
`judges` + `judgeTier` remains the unpinned fallback. `attestJudgeIdentity`
requires each model-produced judge response to repeat its requested model and
effort; persisted workflow records still provide the independent identity
proof. Prefer judges spanning at least two vendors. Avoid using a judge from the
same vendor as a variant under test when practical; cross-vendor model bake-offs
can make that impossible. Verify every pinned judge with a one-candidate dry
pass before a full run. Set `requireAllCandidates` / `requireAllJudges` when a
registered design must fail closed rather than synthesize from survivors.

For controlled tool-use tasks, `workspaceRoot` gives every candidate a unique
`<workspaceRoot>/candidate-N` path in its generation briefing. `auditDir`
similarly gives it a unique mechanical-evidence output and hides that directory
from judges. Keep judge-facing final artifacts under `results/blind/`; package
commands, hashes, and other intervention evidence under `results/audit/` and
analyze it only after unblinding through `synthesisInstructions`. These fields
do not create or validate workspaces themselves: the task's preserved setup and
packaging scripts remain the executable contract. For split runs, the
coordinator verifies the deterministic validation file before any judge starts;
`preGeneratedCandidates` only loads that already-checked candidate set and binds
the supplied evidence identity into the judge/synthesis run. With `defectHits`,
`defectIdsByTask` also makes the workflow reject missing, duplicate, or unknown
keyed-defect rows in model judge responses.

## Pipeline variants

A variant may replace its single generator with independent passes followed by
one merge step:

```json
"pipeline": [
  {"model": "openai-codex/gpt-5.6-sol", "thinking": "high"},
  {"model": "openai-codex/gpt-5.6-luna", "thinking": "xhigh"},
  {"merge": true, "model": "anthropic/claude-haiku-4-5", "thinking": "low"}
]
```

Each non-merge entry receives the same task and variant briefing but cannot read
another pass. Exactly one `merge: true` entry unions the pass artifacts into the
single file judges see. The merge is instructed to deduplicate, retain the
higher severity and strongest anchors, and add no findings. Pipeline timing is
the sum of all pass and merge durations. Set the variant's `unitPrice` to the
full pass-plus-merge price. Omitting `pipeline` preserves single-generator
behavior.

## Good/fast/cheap composite

Set `weights` ({quality, speed, cost}, summing to 1) and per-variant
`unitPrice` ($/artifact). Generators self-record wall time (`date -u +%s` at
start/finish) into `candidate-N.meta.json` sidecars. Synthesis normalizes each
facet to 0..1 across variants — quality = (overallMean-1)/4, speed =
fastestMean/variantMean, cost = cheapestPrice/variantPrice — and reports both
the quality-only verdict and the weighted composite verdict, flagging any
disagreement. Timing is self-reported by the generator agents; treat it as
relative, not absolute.

## Backlog & run history

`BAKEOFFS.md` (this directory) is the single ledger: experiment backlog with
priorities, and one dated entry per run recording setup, final stats, and the
decisions taken (with the exact files changed). Update it whenever a run
finishes or a decision lands.

## Adding a new bake-off

Copy an existing folder under `bakeoffs/`, replace variants/tasks/rubric,
update config.json. `workflows/bakeoff-flow.js` is data-driven and needs no changes for ordinary
bake-offs. Use `workflows/shadow-judge-flow.js` for isolated judge calibration.
