# bin/seams.sh: Ledger-path helpers and exceptions

## Question 1: Helper functions following the ledger-path pattern

1. **records_ledger** — bin/seams.sh:1112 — maps to `records/ledger.jsonl`
2. **routes_ledger** — bin/seams.sh:3185 — maps to `records/routes.jsonl`
3. **usage_ledger** — bin/seams.sh:3412 — maps to `records/usage.jsonl`

All three are one-line functions that resolve `artifact_dir` and print a path to a `records/*.jsonl` file.

**Completeness claim:** Searched for all function definitions matching `_ledger()` via grep; confirmed each is one-line and follows the pattern by inspecting their definitions.

## Question 2: Is load_ledger() an instance of this pattern?

No. `load_ledger()` at bin/seams.sh:1150 is a multi-line function (10+ lines) that reads and caches a ledger rather than simply printing a path to a `records/*.jsonl` file.

## Question 3: JSONL files written by bin/seams.sh whose paths are NOT produced by a ledger-path helper

1. **commands.jsonl** — path set at bin/seams.sh:248 (`LOG_FILE="${SEAMS_CMD_LOG:-$root/.seams/commands.jsonl}"`), written at bin/seams.sh:266
2. **ask.jsonl** — path set at bin/seams.sh:3644 (`logfile="${SEAMS_ASK_LOG:-$root/.seams/ask.jsonl}"`), written at bin/seams.sh:3651

Both files live in `.seams/` at the checkout root, outside `records/`.

**Completeness claim:** Searched for all `.jsonl` references in bin/seams.sh; identified all variable assignments producing jsonl paths (`LOG_FILE`, `logfile`) and located their write sites via grep for `>>` operators combined with variable names. Confirmed no ledger-path helper produces either path.
