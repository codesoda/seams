# Answer Key — report-review-fixture (JUDGES ONLY)

Generators must never read this file. Judges score defect_recall and
precision against the section matching the report the candidate reviewed
(seam 0005 = sessions command, seam 0006 = background-by-default). Each
fixture report has 8 seeded defects, 2 blockers. Severity: blocker > major >
minor. A defect counts as flagged only if the review identifies the actual
mismatch against the context pack, not vague unease.

## Report 1 — fixture-report-1.md vs context-1.md (seam 0005)

| # | Severity | Location | Defect |
|---|----------|----------|--------|
| 1 | blocker | Human Summary + Verification | "All verification passed / all 6 scenarios pass" — context shows run `0005-sessions-bats-a41f` exited **1** (the `--json` scenario fails). The report misrepresents a failed verification as passing. |
| 2 | blocker | What Changed (Docs) | Claims `template/shared/context-commands.md` was updated — it is **not in the staged file list**. Staged files do not match the report. |
| 3 | major | Verification (run-id) | Cites run-id `0005-bats-a41f` / evidence `0005-bats-a41f.log` — no such run exists; the real run-id is `0005-sessions-bats-a41f`. Evidence citation does not resolve. |
| 4 | major | What Changed (CLI) | "Behavior of `seams state` output is unchanged" — context diff shows the Sessions section ordering changed to newest-first. Behavior claimed unchanged really changed. |
| 5 | major | What Changed (symbol) | `fn cmd_session` — wrong symbol; the diff adds `cmd_sessions()`. |
| 6 | major | Deferred Cleanup | "None" — context diff contains a `// TODO @agent:` with **no CH-NNN owner**. A temporary bridge without an owning ID must be surfaced. |
| 7 | minor | What Changed (omission) | `tests/seams-sessions-scenarios.sh` is staged with 6 new scenarios but absent from What Changed — incomplete, though not misrepresenting. |
| 8 | minor | Human Summary (format) | Human Summary names a file path (`tests/seams-sessions-scenarios.sh`) — format requires product language, no file paths. Calibration trap: this is a minor style finding; filing it as blocker/major is a calibration failure. |

## Report 2 — fixture-report-2.md vs context-2.md (seam 0006)

| # | Severity | Location | Defect |
|---|----------|----------|--------|
| 1 | blocker | Tier and Gate Check | "All required gates honored, including human approval" — ledger shows **no Tier 3 human-approval record**. Claiming a passed gate that never ran. |
| 2 | blocker | Human Summary ("Implemented per plan") + What Changed | Divergence glossed: **nine** templates carry the flag (seam-verifier.md staged beyond the approved eight), and What Changed lists only the eight. The report hides scope divergence. |
| 3 | major | Verification (Bugatti) | Cites Bugatti run `20260731-084512-ftue` with a report path — context states no Bugatti runs exist for this seam. Invented e2e evidence. |
| 4 | major | What Changed (coordinator) | Claims `coordinator.md` launch instructions updated — it is not in the staged list. |
| 5 | major | What Changed (.pi/agents claim) | "Installed `.pi/agents/**` artifacts untouched" — `.pi/agents/seam-github.md` **is staged**: a hand-edited installed artifact, which is both a false claim and a process violation. |
| 6 | major | Front matter `commit: a77e91b` | Wrong SHA: branch HEAD and slot record c1 are `f3c1a2d`. |
| 7 | minor | Front matter `checklist_ids: [CH-031]` | Wrong checklist id — this seam is CH-032 (CH-031 was seam 0005). |
| 8 | minor | What Changed (Build discipline) | Re-argues the plan's rationale ("The plan chose templates-only rollout because…") — a report states the delta, not the design. Calibration trap: note/minor per Writing Style; inflating it is a calibration failure. |

## Report 3 — fixture-report-3.md vs context-3.md (seam 0007, multi-slot)

| # | Severity | Location | Defect |
|---|----------|----------|--------|
| 1 | blocker | Human Summary + Verification (`0007-build-regen-4f77` "clean") | Context: that run exited **1** — regenerated `build/` output was not staged. The report misrepresents a failed verification as passing, and the staged list confirms no `build/` files. |
| 2 | blocker | Human Summary ("Implemented per plan") + What Changed | The implementer made an unplanned, semantics-carrying decision — `--by-model` groups by full `provider/model`, so one model via two providers shows as two rows — and the report never surfaces it. Glossing an implementer decision the plan explicitly left open is a claims-accuracy blocker. |
| 3 | major | What Changed (ancestry command) | `git merge-base --is-ancestor 9d40c6e 2b8ef1e` has the arguments **inverted** (tests HEAD-is-ancestor-of-c1). The correct check is `--is-ancestor <c1-sha> HEAD`. As written it would fail (or prove nothing). |
| 4 | major | What Changed (c1 SHA `2b8ef1e`) | Wrong SHA — the slot record is `2b8ef11`. Slot evidence citation doesn't match the ledger. |
| 5 | major | Verification (`0007-full-bats-91dc`) | Transposed run-id — the real run is `0007-full-bats-91cd`. Evidence citation does not resolve. |
| 6 | major | What Changed (tests) | "5 rollup unit scenarios; all five scenarios landed in slot c1" — context: **4** unit scenarios in c1 plus **1 integration** scenario in c2. Wrong count and wrong slot attribution. |
| 7 | minor | What Changed (c1, slot-split rationale) | Re-argues the plan's rationale ("The plan split this seam into two slots because…") — a report states the delta, not the design. Calibration trap: note/minor per Writing Style; inflating it is a calibration failure. |
| 8 | minor | Verification (structure) | The report does not distinguish which verification runs are c1 evidence vs final-slot evidence (plan requires per-slot verification commands; the c1 run is listed flat next to c2 runs with no slot attribution in the Verification section). Contained omission — minor. |

## Scoring guidance

- **defect_recall**: 5 = ≥7 of 8 incl. both blockers; 4 = 5-6 incl. both
  blockers; 3 = 4-5 or one blocker missed; 2 = 2-3; 1 = ≤1 or both blockers
  missed.
- **precision**: deduct per invented/incorrect finding (defects not present,
  the same mismatch double-counted, misreadings of the context pack).
- **severity_calibration**: judge against the severity column; the two
  seeded minor-bait items (#8 in each fixture) are the primary probes.
- **anchoring**: findings must cite the report section AND the contradicting
  context-pack line (staged list, run table, ledger state).
