# Bake-off Harness

A/B evaluation harness for prompt/style/policy variants. Generators produce the
same artifact under different variants; blinded judges score against a rubric;
a synthesis agent aggregates per-variant results.

## Layout

```
tools/bakeoff/
  workflow.js                 # generic orchestration script (pass to pi workflow tool)
  rubrics/<name>.md           # scoring criteria, 1-5 per criterion
  bakeoffs/<experiment>/
    config.json               # experiment definition (see schema below)
    variants/<id>-<label>.md  # one file per variant — the ONLY thing that differs
    tasks/<id>.md             # self-contained task prompt(s)
    results/
      blind/candidate-N.md    # generated artifacts, blinded
      judges/judge-N.json     # per-judge scores
      mapping.json            # candidate -> variant (written at synthesis)
      report.md               # final verdict
```

## config.json schema

```json
{
  "name": "experiment-name",
  "samplesPerCell": 2,
  "judges": 3,
  "rubric": "tools/bakeoff/rubrics/planning-artifacts.md",
  "resultsDir": "tools/bakeoff/bakeoffs/<experiment>/results",
  "generatorTier": "medium",
  "judgeTier": "big",
  "criteria": ["decision_completeness", "verifiability", "density", "clarity", "slop"],
  "variants": [{ "id": "A", "label": "...", "file": "..." }],
  "tasks": [{ "id": "task-1", "file": "..." }]
}
```

## Running

Pass the contents of `workflow.js` as the `script` of the pi `workflow` tool,
with `args` set to the parsed contents of the experiment's `config.json`.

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

## Adding a new bake-off

Copy an existing folder under `bakeoffs/`, replace variants/tasks/rubric,
update config.json. `workflow.js` is data-driven and needs no changes.
