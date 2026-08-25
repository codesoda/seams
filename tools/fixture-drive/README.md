# fixture-drive — seams vs itself, over time

Benchmark harness for issue #80: drive a **frozen toy project** end-to-end
through the shipped `seam-t1`/`seam-t2` saved workflows at any seams commit,
and collect one quality/speed/cost row per drive from **truth artifacts only**
(breadcrumbs, run artifact, ledger, usage). Results accumulate in
`results/results.jsonl` keyed by seams SHA + fixture version, so regressions
bisect and trends survive.

Provenance: harvested from the GH-75 exit-criteria drive that validated
PRs #77–#79 — whose *first run* caught a real behavior gap (a hollow
implement/verify pass rejected by the evidence-required review). This
harness exists to keep catching those.

This is a **different instrument** from its siblings:

| Instrument | Compares |
|---|---|
| `tools/bakeoff/` | models/prompts against frozen tasks |
| reviewer-calibration corpus (#75 §4) | reviewers against seeded defects |
| **`tools/fixture-drive/`** | **seams itself across commits** |

## The fixture (v1 — FROZEN)

`fixture-src/`: a ~20-line `greet.py` + `test.sh` + pre-approved master plan.
Two seams sized to tiers:

- **0001 (t2)**: add a `--shout` flag + test → driven by `seam-t2`
  (implement, verify, evidence-required blockers-only review, report, handoff).
- **0002 (t1)**: fix the deliberate `verison` typo → driven by `seam-t1`
  (bounded fix ceremony + advisory micro-audit).

**Freezing rule:** any change to `fixture-src/`, `prep-ledger.sh`, or the
launch args changes what every historical row measured. Bump
`FIXTURE_VERSION` in `make-fixture.sh` and start a new results series;
never edit v1 in place.

## Running a drive

Requires: a seams checkout at the commit under test (must include the #75
stack for the saved workflows), `pi` with pi-dynamic-workflows, `python3`.
Everything lands in a scratch root; nothing touches `~/.seams` or any real
remote (a local bare repo is `origin`; `gh` is a logging stub).

```sh
cd tools/fixture-drive
ROOT=$(./make-fixture.sh)                 # or --root <dir> --seams <checkout>
./prep-ledger.sh --root "$ROOT"           # real CLI calls to the launch states
./drive.sh --root "$ROOT" t2              # Drive A: t2 end-to-end
./drive.sh --root "$ROOT" t2 --label relaunch   # Drive C: R14 fast-forward probe
./drive.sh --root "$ROOT" t1              # Drive B: t1 + advisory micro-audit
./collect.sh --root "$ROOT" --label <label> --append
```

Reading a row: `status` is the workflow's returned gate payload
(`gate-ready` | `escalation` | `budget-blown`); `phases_skipped` non-empty on
a relaunch is the R14 fast-forward proof; `review_rounds` counts
`changes_requested` ledger records; `tokens`/`cost` come from the pi workflow
run record; `advisory_count` is the t1 micro-audit's finding count (advisory
only — a drive where it *opens* a round is a defect).

## Cadence and honesty

- **Not per-commit CI** — each t2 drive spends real LLM dollars. Run
  per-release and pre-merge on PRs touching workflows, prompts, or the stage
  machine.
- **Variance**: rows carry model config implicitly via the run record; prefer
  N≥2 drives per data point before reading a trend.
- Scaffold status (issue #80 v1): the drive/collect scripts are harvested
  working prototypes, not yet scenario-tested; the runbook and first
  committed rows land with #80's remaining checklist items.
