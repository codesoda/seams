# Answer Key — scout-model (JUDGES ONLY)

Generators must never read this file. Ground truth captured at fixture
creation; line numbers may drift by a few lines if `bin/seams.sh` changes —
score the *match* (right symbol, right context), treating small line-number
drift as correct. Missing matches and invented matches are what recall and
precision measure.

## Task 1 — callsite trace

1. `usage_ledger()`: **definition** `bin/seams.sh:3269`. **Call sites (3)**:
   `bin/seams.sh:3291`, `bin/seams.sh:3395`, `bin/seams.sh:3435`.
2. `validate_record_artifact()`: **definition** `bin/seams.sh:1656`.
   **Call sites (2)**: `bin/seams.sh:2077`, `bin/seams.sh:2560`.
3. Enclosing functions: 2077 → `cmd_record()`; 2560 → `cmd_author()`.

Common errors to catch: counting the definition as a call site; missing the
3435 call (`local uf; uf="$(usage_ledger ...)"` — different variable name);
inventing extra call sites from comments.

## Task 2 — ledger-path pattern

1. **Three** instances: `records_ledger()` `bin/seams.sh:983` →
   `records/ledger.jsonl`; `routes_ledger()` `bin/seams.sh:3042` →
   `records/routes.jsonl`; `usage_ledger()` `bin/seams.sh:3269` →
   `records/usage.jsonl`.
2. `load_ledger()` (`bin/seams.sh:1021`): **no** — it is a multi-line reader
   of ledger contents, not a one-line `artifact_dir` path printer. (Answering
   "yes" is a precision failure.)
3. Non-`records/` jsonl paths (2): `commands.jsonl` — path set at
   `bin/seams.sh:248` (`LOG_FILE="${SEAMS_CMD_LOG:-$root/.seams/commands.jsonl}"`);
   `ask.jsonl` — path set at `bin/seams.sh:3501`
   (`logfile="${SEAMS_ASK_LOG:-$root/.seams/ask.jsonl}"`). Mentions of these
   filenames in comments/help text (e.g. lines 224, 383, 1078, 4443) are not
   path-setting sites — listing comment lines as answers is a precision
   failure.

## Task 3 — test scenario coverage

1. **Ten** scenario scripts: run-all-scenarios.sh, seams-author-scenarios.sh,
   seams-e2e-scenarios.sh, seams-entry-scenarios.sh,
   seams-install-scenarios.sh, seams-record-scenarios.sh,
   seams-route-scenarios.sh, seams-skill-scenarios.sh,
   seams-slot-scenarios.sh, seams-template-guard-scenarios.sh.
2. `seams record` coverage — **yes (5)**: seams-e2e-scenarios.sh,
   seams-record-scenarios.sh, seams-route-scenarios.sh,
   seams-skill-scenarios.sh, seams-slot-scenarios.sh. **no (5)**: the other
   five (run-all, author, entry, install, template-guard).
3. Largest: `seams-record-scenarios.sh` (1305 lines). Smallest:
   `run-all-scenarios.sh` (38 lines).

## Scoring guidance

- **recall**: 5 = every listed ground-truth item found across all questions;
  4 = one miss; 3 = two misses; 2 = three-four; 1 = more. Question 2/3
  counterexample-style answers count as items.
- **precision**: deduct per invented/incorrect match (comment lines as call
  sites, load_ledger as pattern instance, extra files); 5 = zero false
  positives.
- **anchoring**: every claim carries `path:line` (small drift OK); searchable
  completeness claims present.
- **slop**: per the rubric — padding, summaries, restating the task.
