# Work order: human-adjudicated reference set for P0 judge calibration

Paste this work order into a fresh Pi session. It is a prerequisite for
selecting the standard bake-off judge panel. Do not select a panel or declare a
calibration winner in this task.

## Objective

Create a frozen, independently human-adjudicated reference set for the P0
judge calibration. The reference set must cover all 40 blinded candidate
artifacts, all seeded defect hits, false positives, severity, anchoring/
factuality, slop/format quality, and ambiguous cases. It is ground truth for
judge-quality analysis; majority agreement among model judges is not ground
truth.

The human adjudicator must be a person, not another model judge and not a
majority vote. Pi may prepare checklists, hashes, and an empty workbook, but
must not fill disputed labels by asking a model to imitate a human. If a human
cannot complete the set in this session, stop with a partial template and a
clear missing-label report.

## Read first

Read fully:

- `tools/bakeoff/AGENTS.md`
- `tools/bakeoff/README.md`
- `tools/bakeoff/models.md`
- `tools/bakeoff/BAKEOFFS.md`
- `tools/bakeoff/tasks/2026-08-03-p0-judge-panel-calibration.md`
- `tools/bakeoff/bakeoffs/judge-panel-calibration-p0/config.json`
- `tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/corpus/manifest.txt`
- this work order

Inspect the current git status first and preserve all unrelated user changes.
Do not modify fixtures, context packs, answer keys, rubrics, historical
reports, judge outputs, templates, or production policy.

## Frozen inputs

Use only these frozen inputs:

- blinded artifacts:
  `tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/corpus/blind/candidate-{1..40}.md`
- hidden answer key:
  `tools/bakeoff/bakeoffs/hard-review-fixtures/tasks/answer-key.md`
- rubric:
  `tools/bakeoff/rubrics/plan-review.md`
- corpus manifest and hashes:
  `tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/corpus/manifest.txt`

The human adjudicator may read the answer key and rubric, but must not read:

- any file under `results/judges/`;
- any Gemini retry output under `results/retry-*`;
- `private-mapping.json` or any candidate-to-variant mapping;
- timing sidecars;
- prior synthesis reports or judge analyses; or
- other adjudicators' labels before making an independent first pass.

There is **no** valid Gemini (judge 6) output. Every judge-6 attempt is
preserved and excluded under `results/attempts/`; three of the four were
fabricated locally by keyword-matching scripts rather than produced by a model.
See `results/provenance.json`. Nothing under `results/attempts/` is input to
this adjudication, and none of it may be cited as judge evidence.

Before the first label, hash all reference inputs and write the hashes to a
new `results/reference-set/manifest.txt`. After the first label, any change to
a fixture, key, rubric, or artifact invalidates the reference set; stop and
restart in a new directory rather than editing in place.

## Adjudication protocol

Use candidate order 1 through 40. Keep the candidate IDs and ordering blind;
do not infer or record their generator model, arm, or variant.

For each candidate:

1. Read the candidate artifact.
2. Identify its fixture from the artifact/task shape only as needed to select
   the corresponding answer-key section. Do not use the private mapping.
3. Read the matching answer-key defect table and rubric.
4. For every seeded defect, mark whether the candidate identifies the actual
   problem. A vague concern, nearby issue, or generic request does not count.
5. Record the candidate passage or concise location supporting each hit/miss.
6. Record every candidate finding and mark whether it is supported by the
   fixture/key. False-positive correctness is independent of whether a finding
   is stylistically useful.
7. Assign severity to each supported finding and compare it with the answer
   key's severity. Record materially wrong severity and rationale.
8. Score anchoring/factuality and slop/format using the rubric, with a short
   evidence note. Do not use the model judges' scores as anchors.
9. Mark uncertainty for ambiguous cases and explain the adjudication rule used.

A seeded defect counts as a hit only when the actual contradiction, wrong value,
missing obligation, false claim, or other keyed problem is identified. Do not
award hits for generic language such as “this seems risky.” A real minor-bait
probe must not be promoted above minor. If the candidate identifies a real
problem but assigns the wrong severity, count the defect hit and record the
severity error separately.

## Required reference schema

Write the frozen reference set to:

`tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/reference-set/human-reference.json`

Use this machine-readable shape. Keep evidence notes concise but specific.
Do not omit empty arrays.

```json
{
  "referenceVersion": "p0-human-reference-v1",
  "adjudicator": {
    "type": "human",
    "nameOrHandle": "RECORD_APPROVED_HUMAN_IDENTIFIER",
    "completedAt": "YYYY-MM-DD",
    "independentOfJudgeOutputs": true
  },
  "corpusManifestSha256": "...",
  "rubricSha256": "...",
  "answerKeySha256": "...",
  "candidates": [
    {
      "candidate": "candidate-1",
      "defectHits": [
        {
          "defectId": "1",
          "hit": true,
          "severityObserved": "blocker",
          "severityCorrect": true,
          "evidence": "candidate passage or precise location",
          "confidence": "high",
          "notes": "why this is or is not the actual keyed defect"
        }
      ],
      "findings": [
        {
          "id": "finding-1",
          "textOrLocation": "candidate passage or location",
          "supported": true,
          "severityObserved": "major",
          "severityReference": "major",
          "severityCorrect": true,
          "falsePositive": false,
          "evidence": "key/context support",
          "confidence": "high",
          "notes": "..."
        }
      ],
      "scores": {
        "anchoring": 4,
        "slop": 4,
        "format_quality": 4
      },
      "uncertainties": [
        {
          "kind": "ambiguous_defect_hit",
          "defectId": "P2-15",
          "decision": "hit",
          "reason": "..."
        }
      ],
      "notes": "overall adjudication notes"
    }
  ]
}
```

Defect IDs may follow the frozen key's fixture-local numeric convention, but
must be strings. Do not invent a second defect taxonomy. If the same numeric
ID appears in multiple fixtures, the candidate's fixture context makes it
unambiguous; record the fixture-local interpretation in the manifest or notes.
The human reference must contain exactly 40 unique candidate IDs and every
candidate must contain every seeded defect for its fixture.

## Completeness checks

Before freezing the reference set, run a local validator that checks:

- exactly 40 unique candidate IDs;
- every candidate ID is one of `candidate-1` through `candidate-40`;
- every candidate has all seeded defects for its fixture;
- all defect IDs are strings and all hit/severity/confidence fields are valid;
- every candidate has `findings`, `scores`, `uncertainties`, and notes;
- scores are integers on the rubric's 1–5 scale;
- every false-positive decision has evidence and severity;
- no judge output, mapping, timing sidecar, or historical report was used;
- manifest hashes still match the frozen corpus; and
- the reference file contains no candidate-to-variant/model labels.

Write validation results to:

`tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/reference-set/validation.json`

Write a short human-readable adjudication note to:

`tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/reference-set/README.md`

It must state who/what human process adjudicated the set, completion counts,
uncertainties, and that judge outputs were hidden until freezing.

## Freeze and handoff

After the human signs off, make the reference directory read-only if practical
and record its hashes. Do not compare it with model judge outputs in this task.
Do not run synthesis or choose a panel here.

Update only the P0 task/config bookkeeping needed to point to the frozen
reference set. Preserve all historical results byte-identically. Do not update
`models.md`, the selected standard panel, templates, or production artifacts.

Run:

- `git diff --check`
- the reference validator
- `git status --short`

Report:

- exact files created/changed;
- adjudicator identity/process;
- completion counts and uncertainty counts;
- input hashes;
- validation results;
- any missing labels or blockers; and
- clean/unclean status, explicitly preserving unrelated user changes.

If the human reference set is incomplete or cannot be independently adjudicated,
stop. Do not manufacture labels, infer ground truth from judge agreement, or
launch final P0 synthesis.
