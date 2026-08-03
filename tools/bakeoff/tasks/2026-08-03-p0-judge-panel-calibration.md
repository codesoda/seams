# P0 work order: frontier judge quality and standard panel calibration

**Status: design-ready / awaiting later-session approval. Do not execute in this
session.** This is a frozen task definition, not a calibration result.

Read first in a fresh execution session: `../AGENTS.md`, `../README.md`,
`../models.md`, `../BAKEOFFS.md`, this file, and the unexecuted skeleton at
`../bakeoffs/judge-panel-calibration-p0/config.json`. The governing experiment
rules are in those documents; this work order is the load-bearing contract for
this P0 run.

## Decision

The calibration determines, from measured evidence rather than historical
convention:

1. which exact models are eligible to judge official bake-offs;
2. which three models, if the evidence supports three, are the standard panel;
3. which models are shadow-only or role-specific; and
4. whether any model is disqualified for blocker misses, false positives,
   severity bias, schema failures, identity failures, privacy failures, or
   unreliable completion.

The current operational panel (Opus 4.8/high, Sol/high, and Gemini 3.1 Pro
Preview/high) remains **provisional pending this calibration**. This task does
not select, replace, or promote a panel. Historical intended panel membership,
including the invalid historical duplicate-Sol “three-vendor” execution, is
not evidence of judge quality. Do not use Kimi.

A three-model panel is the default hypothesis, not a result. The report must
explicitly decide whether evidence supports three, four, or another size. A
model under test may also judge only when unavoidable; mark same-model and
same-vendor bias and do not silently replace the panel.

## Exact candidate identity register (frozen design-time inspection)

The current `pi --list-models` catalog inspected before this task was written
contains these exact selectable IDs. The repository registry in
`../models.md` currently lists only Opus 4.8, Sol, and Gemini among these six;
Opus 5, Fable 5, and Terra are catalog-available but not yet registered for
this calibration. That is a registry gap, not permission to use an alias.

| Requested name | Exact route to preregister | Provider | Pi catalog availability | Current registry status | High-effort status | Price/privacy status at design time |
|---|---|---|---|---|---|---|
| Anthropic Opus 5 | `anthropic/claude-opus-5` | Anthropic direct | present | absent; candidate pending identity gate | catalog marks reasoning support; effective high must be proven | Pi catalog exposes no subscription price or ZDR field; capture current provider price and privacy evidence before launch |
| Fable 5 | `anthropic/claude-fable-5` | Anthropic direct | present | absent; candidate pending identity gate | catalog marks reasoning support; effective high must be proven | Pi catalog exposes no subscription price or ZDR field; capture current provider price and privacy evidence before launch |
| Anthropic Opus 4.8 | `anthropic/claude-opus-4-8` | Anthropic direct | present | registered for official frontier judging | catalog marks reasoning support; effective high must be proven again | Pi catalog exposes no subscription price or ZDR field; capture current provider price and privacy evidence before launch |
| OpenAI Sol 5.6 | `openai-codex/gpt-5.6-sol` | OpenAI direct subscription | present | registered for judging and plan review | catalog marks reasoning support; effective high must be proven again | Pi catalog exposes no subscription price or ZDR field; capture current provider price and privacy evidence before launch |
| OpenAI Terra 5.6 | `openai-codex/gpt-5.6-terra` | OpenAI direct subscription | present | absent; candidate pending identity gate | catalog marks reasoning support; effective high must be proven | Pi catalog exposes no subscription price or ZDR field; capture current provider price and privacy evidence before launch |
| Gemini 3.1 Pro Preview | `openrouter/google/gemini-3.1-pro-preview` | OpenRouter / Google | present | registered, judge-only | catalog marks reasoning support; effective high must be proven again | OpenRouter pricing observed during design research as $2/M input and $12/M output, but must be re-captured immediately before launch; ZDR requires an explicitly verified ZDR-constrained route (normally `provider.zdr=true`) |

These are exact routes, not model aliases. No nearby model, `latest` alias,
OpenRouter substitute, provider fallback, or route normalization is allowed.
The exact identity table, availability, price snapshot, supported-effort proof,
privacy/ZDR evidence, and catalog/registry versions must be copied into the
later run report. If any route is absent, unavailable, provider-mismatched, or
cannot be resolved exactly, mark that candidate **BLOCKED** and do not
substitute it.

The design-time price result is intentionally incomplete for the four direct
subscription routes: Pi's current catalog does not expose their prices. The
future session must inspect the current provider/account price evidence and
record it. Until every candidate has current price/privacy evidence and a
successful identity/effort dry pass, the cost estimate is **TBD / launch
blocked**, not an invented number. The future report must separate price
metadata from persisted actual spend.

## Frozen evaluation corpus

Use a new, blinded, read-only calibration corpus. Freeze and hash every input
before the first candidate judge call:

- all four hardened round-6 review fixtures where appropriate:
  `../bakeoffs/hard-review-fixtures/tasks/task-plan-1.md`,
  `task-plan-2.md`, `task-plan-3.md`, and `task-report-1.md`, with their frozen
  context packs;
- the existing hidden answer key at
  `../bakeoffs/hard-review-fixtures/tasks/answer-key.md`;
- the unchanged rubric `../rubrics/plan-review.md`;
- frozen candidate artifacts generated by multiple generator models, spanning
  both plan and report domains and both review arms. Prefer the existing
  final hard-fixture artifact set only after verifying provenance and hashes;
  otherwise create a new frozen artifact set in the new P0 results area and
  record generator identity/effort separately;
- any human reference annotations created before scoring starts.

No candidate model may see the answer key, human reference annotations, other
judge outputs, candidate-to-variant mapping, timing sidecars, or historical
reports. Judges receive only the blinded artifact list, rubric, and answer key
as specified by the protocol. Candidate ordering must be identical for every
judge, or randomized once with a recorded reproducible seed. Do not modify a
fixture, context pack, key, rubric, candidate, ordering, or reference set after
calibration begins. If one changes, invalidate and restart in a new results
directory; never overwrite historical results.

Answer-key-only scoring is insufficient for subjective criteria. Before judge
comparison, a human-adjudicated reference set must label:

- false-positive correctness (including unsupported or invented findings);
- severity labels and acceptable severity ranges;
- anchoring/factuality of claims and cited evidence;
- slop, format, duplication, and decision-surface quality; and
- ambiguous defect-hit cases, with the adjudicator's reasoning and an
  uncertainty/abstention label where appropriate.

Do not use majority judge agreement as ground truth. The human reference set
is authoritative for these subjective metrics and adjudicates disputes in the
objective key where the key does not decide the case.

## Judge protocol

Every candidate judge must score the same blinded artifact set with the same
rubric, answer key, candidate order, `thinking: "high"`, and exact structured
schema. Judges must not see timing sidecars, mappings, other judges, prior
reports, or candidate model identities. Gemini is judge-only: never invoke it
for generation, synthesis, scouting, repository work, or any other role.

The required output is JSON, written to a separate per-judge result and
returned to the workflow, with no prose-only fallback:

```json
{
  "model": "exact/provider/model-id",
  "thinking": "high",
  "candidates": [{
    "candidate": "candidate-N",
    "scores": {
      "defect_recall": 1,
      "precision": 1,
      "severity_calibration": 1,
      "anchoring": 1,
      "slop": 1
    },
    "notes": "evidence supporting every score",
    "defectHits": [{"defectId": "P1-1", "hit": true, "notes": "..."}],
    "falsePositives": [{"id": "fp-1", "valid": false, "severity": "minor", "notes": "..."}]
  }]
}
```

The eventual workflow may extend the exact field names only by an approved,
schema-documented additive change. It must require every criterion, every
seeded defect, every false-positive finding, severity, and supporting notes.
Missing fields, invalid types, duplicate IDs, prose-only completion, or output
that cannot be parsed without semantic repair is a judge reliability failure,
not a pass. Record retries and failures; do not silently repair them into the
aggregate.

## Required metrics and uncertainty

Report each model separately, each fixture/domain separately, and pooled with
confidence intervals or another appropriate uncertainty summary. Raw mean
differences alone cannot declare a winner.

Objective metrics:

- defect-hit accuracy and precision/recall/F1;
- blocker recall;
- omission/low-salience recall;
- per-fixture and per-defect-class recall;
- false-positive precision and false-positive rate; and
- severity calibration against human adjudication.

Subjective metrics:

- anchoring/factuality;
- slop and format quality;
- rubric-score agreement with human adjudication;
- per-criterion offset and correlation with adjudicated scores;
- judge-to-judge correlation;
- systematic generosity/strictness; and
- disagreement concentration, including every spread >=2 cell and its
  adjudication outcome.

Operational metrics:

- exact requested and effective provider/model/effort;
- schema reliability and response reliability;
- completion reliability and retry/failure counts;
- latency, input/output tokens, and persisted cost;
- current price evidence; and
- privacy/ZDR evidence and endpoint enforcement.

Use bootstrap or binomial intervals as appropriate, paired/task-stratified
summaries where appropriate, and explicitly call out ceiling compression and
small-sample limitations.

## Minimum gates and panel selection

A candidate is ineligible if any of these gates fail:

- provider/model mismatch, alias, fallback, or unavailable exact route;
- effective effort differs from requested high or is clamped;
- missing persisted effort or identity evidence;
- repeated schema or prose-only failures;
- unreliable completion rate;
- material blocker-recall failure;
- unacceptable false-positive rate or systematic severity bias; or
- missing required price/privacy/ZDR evidence for the intended artifact policy.

For the standard panel:

- select from eligible exact routes only;
- prefer at least three vendors where practical, but diversity never substitutes
  for answer-key accuracy or human-adjudicated quality;
- no member may have a material blocker-recall failure or repeated schema/
  completion failure;
- require performance across multiple fixture domains, not one fixture;
- treat gaps within adjudication noise as parity, not superiority;
- report same-model/same-vendor bias when a candidate also judges; and
- document why the chosen panel size is three, four, or another size.

The report must state explicit disqualifications and shadow-only/role-specific
models. A model under test being on the current panel is only a bias caveat,
never an automatic replacement reason.

## Exact identity and effort dry pass (mandatory, disposable)

Before any calibration judgment, run a disposable **background** workflow for
all six exact routes at high. Use low concurrency (around 8 for later bulk
work), and do not use the calibration results directory. The dry pass must:

1. invoke each exact route once as a judge-shaped child;
2. inspect the persisted workflow record and child output/environment;
3. verify exact provider, exact model, and effective reasoning level;
4. verify structured output and required passthrough fields;
5. fail closed on alias, fallback, provider mismatch, clamping, unavailable
   route, missing effort persistence, schema failure, or privacy-policy
   mismatch; and
6. record every dry-pass run ID, tokens, latency, and cost.

Do not launch a single candidate until all six routes pass. Gemini may be
invoked only in this judge dry-pass/judge role. A dry pass is not calibration
evidence and must be costed separately.

## Run design and cost bookkeeping

Use at least **5 judgments per model per fixture/domain**, all four fixtures,
with background execution and workflow concurrency around 8. Use a new results
directory such as `../bakeoffs/judge-panel-calibration-p0/results/`; never
overwrite historical results. Separate and report:

- six disposable identity/effort dry executions;
- six full calibration judge executions (one per model, each over the frozen
  set);
- any human-adjudication work;
- any synthesis execution; and
- per-model and total persisted cost/tokens/latency.

Before launch, state an estimate based on the captured current prices and
frozen artifact size. If any exact price remains unresolved, stop and state
that the estimate is unavailable rather than inventing it. The later session
must preserve workflow run JSON and raw outputs, and read authoritative
persisted `tokenUsage.cost` values.

## Standard/nonstandard panel policy (machine-readable contract)

The later workflow/config/report must implement and validate this policy, not
just describe it in prose:

```json
{
  "judgePanel": "standard",
  "judgeModels": ["exact/id/one", "exact/id/two", "exact/id/three"],
  "panelJustification": null,
  "userApproval": null
}
```

For `standard`, `judgeModels` must exactly equal the registered standard panel
in `models.md`/`AGENTS.md`; no fallback is permitted. For `nonstandard`, require
`judgePanel: "nonstandard"`, a non-empty justification explaining why the
standard panel is unsuitable, and explicit recorded user approval before any
generation or judging launch. The report must identify the deviation and its
comparability limits. Valid reasons include standard member unavailable, a
role-specific privacy requirement, an explicit judge-bias/panel-composition
study, or an approved calibration/shadow study. “The model under test is on
the
standard panel” is not sufficient.

If schema/config support is missing, make the minimal documented change in a
later approved session before launch; update README/workflow documentation and
validate it. Do not change production policy in this design session.

## Predictions (pre-register; score only later)

1. The current operational panel will remain credible but at least one
   candidate will expose a material domain-specific or severity bias; do not
   assume which candidate.
2. Human-adjudicated false-positive and severity measures will separate judges
   more than answer-key defect recall alone.
3. At least one exact route will be blocked or delayed by identity/effort,
   privacy, schema, or price evidence; if none is blocked, record that the gate
   was tested rather than claiming it was unnecessary.
4. A three-vendor panel will likely be sufficient, but panel size is selected
   only after uncertainty, failure modes, and cross-domain evidence are read.

## Required later-session closeout

The executing session must not claim completion without appending an `##
Outcome` section here and updating `../BAKEOFFS.md` with exact identities,
efforts, metrics, costs, reliability, caveats, and selected panel. It must also
update `../models.md` with every model's measured judge performance and
eligibility; update `../AGENTS.md` with the selected standard panel and
exception policy; update `../README.md` and workflow config documentation if
schema changes were needed; and preserve all historical results byte-identical.

Before closeout run `node --check` on every changed workflow script,
`git diff --check`, intended-change review, and finish with clean
`git status --short`. Commit intended changes. If blocked, append evidence,
attempted paths, blocker, and required next input instead of fabricating an
Outcome.

## Explicit prohibitions for this session

This work order was frozen without running calibration. Do not launch the
identity dry pass, any candidate, any judge, or any synthesis from this
session. Do not modify fixtures, keys, rubrics, historical reports, production
artifacts, template model pins, or the current panel.
