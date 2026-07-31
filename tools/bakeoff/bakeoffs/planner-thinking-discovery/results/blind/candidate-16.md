---
artifact: seam_plan
issue: SEAMS-LEDGER-001
seam_id: "0001"
title: "Fail closed on an invalid lifecycle ledger"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** behavior-change category: every ledger-backed lifecycle route changes its observable outcome on a class of input it currently reduces into approvals."
commit_slots: 3
checklist_ids: ["LED-001"]
branch: "feat/seams-ledger-001-led-001-ledger-fail-closed"
pr_strategy: "single_pr"
seam_pr_shape: single_pr
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-ledger-integrity.md
description: "A corrupt or truncated ledger.jsonl currently degrades into a shorter, silently-accepted lifecycle history instead of an error, so a half-written record can present a stale approval as current and unlock the next gate. This seam adds a schema-v1 JSONL parser contract, a read-only diagnostic command, and an all-or-nothing guard on every route that derives, displays, or appends lifecycle state."
summary: "Adds seams ledger check and makes every ledger-backed lifecycle route refuse to act on a ledger that is not compatible schema-v1 JSONL."
key_points:
  - "New ledger_findings parser is all-or-nothing: yq's valid prefix is discarded, never cached, reduced, or counted."
  - "ledger_require_valid dies at the public entry of every ledger-backed command, before stdin is consumed and before any append."
  - "Missing and zero-byte ledgers stay valid initial state; existing valid-ledger goldens must pass unregenerated."
depends_on: []
expected_files:
  - bin/seams.sh
  - tests/seams-ledger-scenarios.sh
  - docs/running-a-session.md
  - CHANGELOG.md
risk_flags:
  - behavior_change
  - lifecycle_state
  - golden_output
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Fail closed on an invalid lifecycle ledger

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Today a damaged workflow-history file is treated as a shorter valid history: SEAMS reads the intact rows, ignores the damage, and reports a lifecycle position derived from a partial record set. This seam makes every command that reads or extends that history stop with an explicit error instead, and adds a read-only `seams ledger check` an operator can run to see exactly what is wrong. A history file that has never been written, or is empty, still means "nothing has happened yet" and stays valid. Nothing changes for a healthy session; the same commands print the same bytes.

**Tier 3 evidence.** The behavior change is that a partially-parseable `.seams/<issue>/records/ledger.jsonl` stops producing lifecycle facts and starts producing a non-zero exit. The Proposed Code Changes entry carrying it is `bin/seams.sh` → `load_ledger` plus the new `ledger_require_valid` guard, which together determine whether `LEDGER_TSV` is ever populated from a failed parse. Blast radius: `state`, `progress`, `info`, `diff <seam_id>`, `summary`, `record`, `record --show`, `feedback`, `route`, `matter --check`, and `set done true` gain a new failure mode on corrupt input; no stored data, artifact bytes, or ledger content is written, migrated, or rewritten by this seam. Out of scope: any repair, truncation, or rewrite of a damaged ledger.

## Discovery Summary

The writer is a single expression, and it defines the whole schema. `record_append` (`bin/seams.sh:2094`) emits one JSON object per record through one `yq -n -o json -I0` literal with exactly three emission idioms:

- Unconditional: `schema_version` (literal `1`) plus `issue`, `artifact`, `digest`, `record`, `role`, `outcome`, `source`, `recorded_at` as `strenv(...)` strings.
- Nullable: `target`, `sha`, `details`, `evidence`, `evidence_digest` as `(strenv(X) | select(. != "") // null)`.
- Conditional pair: `.slot` and `.slot_row`, added only by `with(select(strenv(SLOT) != ""); ...)`.

That partition is the additive contract — the nullable and slot groups are the ones a historical record can legally lack.

**The prefix defect is real and reaches lifecycle reduction.** `load_ledger` (`bin/seams.sh:1150`) runs `yq -p json -o tsv ... "$lf" 2>/dev/null || true`. On malformed JSONL, yq v4.53.2 writes the valid prefix to stdout *and* exits 1; `|| true` discards the status and the prefix is cached in `LEDGER_TSV` for the rest of the invocation. Verified against the real functions: a two-row ledger whose second row is truncated mid-key yields `LEDGER_TSV` containing the first row, and `artifact_lifecycle "$root" a.md` then sets `LC_REVIEW=approved`. Corruption is currently converted into a lifecycle record, which is exactly what acceptance criterion 4 forbids.

**The audit surfaces fail the other way, and just as silently.** `cmd_record_show` (`:2112`) and `cmd_feedback` (`:1208`) read the JSONL directly with `yq ea ... 2>/dev/null || printf '[]'`. In `ea` mode yq emits *no* partial stdout on a parse error, so the `[]` fallback wins and the command prints `records: 0` / `No review rounds recorded.` for a corrupt ledger. A reviewer auditing recorded approvals sees a clean, empty audit.

**yq silently drops a blank physical line.** `printf '{"a":1}\n\n{"a":2}\n'` parses as two documents with exit 0. A physical-row scan, not a document count, is therefore required to detect a blank row and to report the count acceptance criterion 1 asks for. A zero-byte file has zero physical rows; a one-byte file containing only a newline has one blank row.

**`die` from a subshell does not stop the process.** `load_ledger` is reached through command substitutions — `slot_committed_rows` (`:1511`), `artifact_record_rows` (`:1251`), and `seam_effective_source` (`:3665`) are all called as `$(...)`, and the comment at `:1301` explicitly warns to load the cache in the main shell before subshell reads. A guard placed only inside `load_ledger` would exit the subshell and let the caller continue. Public-entry guards are structurally required.

**Existing test infrastructure covers both needed shapes.** `tests/run-all-scenarios.sh` discovers suites by the glob `tests/seams-*-scenarios.sh`, so a new suite file needs no registration. `tests/seams-slot-scenarios.sh:153` already sources the CLI with `SEAMS_SOURCE_ONLY=1` (hook at `bin/seams.sh:5191`) to unit-test `plan_slot_table` for status and exact stdout — the direct parser-contract pattern this seam reuses. The read-surface goldens in `tests/expected/read-surfaces-*.txt` are regenerated only when `READ_SURFACES_REGEN=1` (`tests/seams-slot-scenarios.sh:1066`).

**`plan_slot_table` (`:1427`) is the in-repo precedent for all-or-nothing parsing**: it accumulates into `output` and only `printf`s in `END` after every framing check passes. The ledger parser adopts the same discipline.

## Seam Boundary

- **Smallest slice now**: a schema-v1 JSONL parser contract in `bin/seams.sh`, a `seams ledger check` subcommand that reports it, a `ledger_require_valid` guard at the public entry of every ledger-backed route, a new hermetic scenario suite, and the operator doc update. Delivered as the three declared commit slots.
- **Checklist coverage**: LED-001.
- **Explicit non-scope**: any repair, truncation, backup, or rewrite lane for a damaged ledger; schema v2 or any migration path; `template/shared/*` and the `build/` + `manifest.txt` + `checksums.txt` fan-out; `run_cleanup`'s archive copy, which copies bytes and parses nothing; `seams diff <ref>` for a non-numeric ref, which is `git show` with zero ledger reads; the sibling `routes.jsonl` and `usage.jsonl` ledgers.
- **Why this is not smaller**: the parser without the guards leaves the defect shipped, and the guards without the parser have nothing to call. Splitting the guard set across seams would leave `seams record` appending onto a ledger that `seams state` already refuses to read, which is a worse intermediate state than either endpoint. The three slots split the additive work from the behavior change without crossing that line.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3 — "Behavior / schema change ... resolution logic changes". This seam changes how lifecycle state is *resolved* from stored data: an input class that previously resolved to `approved` now resolves to a hard error. It also fixes the schema of the records ledger as an enforced contract rather than a writer convention.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before implementation, and that approval covers the declared three-slot list. Report-reviewer approval plus a `/discuss` human approval before the final commit `c3` and any publication. Intermediate slots `c1` and `c2` are recorded on this plan with `committing --slot c<k> --source agent-session:<id>` then `committed --slot c<k> --source commit:<sha> --evidence <run-id>` from `seams verify --seam 0001 --slot c<k>`.
- **Risk alignment**: the matrix below concentrates on one scenario — rejecting a ledger that a live session legitimately wrote. That is a single concern, not bundled independent ones, so the tier is not inflated by bundling.

## Design Decisions

### Where the fail-closed guard lives

- **Options considered**: (a) guard inside `load_ledger` only; (b) explicit `ledger_require_valid` at each public command entry only; (c) both.
- **Approach chosen**: (c). `ledger_require_valid "$root"` is called at each public entry; `load_ledger` additionally stops swallowing yq's exit status and leaves `LEDGER_TSV` empty when the parse fails.
- **Rationale**: (a) is unsound because `load_ledger` is reached through `$(...)` from `slot_committed_rows` and `seam_effective_source`, where `die` exits only the subshell and the caller proceeds on partial state. (b) alone leaves any future ledger reader that skips the guard caching a valid prefix, which is precisely the defect being fixed. (c) gives one accurate diagnostic in the main shell plus a cache layer whose worst case is *empty*, never *partial* — an unguarded future caller then reports "no records", which is wrong but is not a fabricated approval.

### Validation engine

- **Options considered**: (a) pure `awk`, hand-rolling JSON recognition; (b) one `yq` fork per physical line; (c) one `awk` pass for the physical scan plus one whole-file `yq -p json` pass for structure.
- **Approach chosen**: (c).
- **Rationale**: (a) cannot honestly detect "malformed JSON anywhere", which acceptance criterion 2 requires, and a half-correct JSON recognizer in awk is a new bug source. (b) costs one process per record; `docs/performance.md` tracks CLI cost and `load_ledger` exists specifically to collapse per-artifact yq forks into one. (c) keeps the added cost at exactly one `awk` and one `yq` fork per invocation, memoized, and matches how `load_ledger` already parses the file.

### What "compatible schema v1" means

- **Options considered**: (a) a hand-enumerated required-field list; (b) require only the fields consumers actually dereference; (c) derive the partition from `record_append`'s three emission idioms.
- **Approach chosen**: (c) — nine required fields (the unconditional group), five accepted-absent nullable fields, two accepted-absent slot fields, unknown keys ignored.
- **Rationale**: (a) is a guess that drifts from the writer. (b) enforces nothing, because every consumer read in `bin/seams.sh` uses a `// ""` or `// "-"` fallback, so no field is strictly required by any reader — a validator built on that accepts `{}`. (c) is directly checkable against `bin/seams.sh:2101`: a field is optional exactly when the writer can omit or null it, which is the same line that makes the contract "additive". Ignoring unknown keys keeps a newer writer's ledger readable by this build, which is the additive direction that must not break.

### All-or-nothing enforcement

- **Options considered**: (a) trust yq's exit status alone; (b) buffer the yq output and require the document count to equal the physical row count as well.
- **Approach chosen**: (b).
- **Rationale**: yq's exit status catches malformed JSON, but it does not catch a *well-formed* file that is not JSONL. A record pretty-printed across three physical lines parses cleanly and would pass (a) while breaking the one-row-one-record invariant that `wc`-style counting and every append assume. Requiring `documents == physical rows` makes "one JSON object per physical line" an enforced property rather than a convention, and it independently catches the blank row that yq silently drops.

### Report channel and exit codes

- **Options considered**: (a) everything through `die`; (b) everything on stdout; (c) `seams ledger check` reports on stdout, guards use `die`.
- **Approach chosen**: (c). `seams ledger check` writes its whole report to stdout and exits 0 or 1. `ledger_require_valid` calls `die`, which writes to stderr and exits 1.
- **Rationale**: for `ledger check` the report *is* the product, so an operator redirecting stdout must capture it. For every other command the ledger problem is an error interrupting a different product, and `bin/seams.sh:5` already fixes `die` as the error channel. Mixing the two would either put a diagnostic report on stderr where `> report.txt` misses it, or put an error on stdout where `seams state` consumers would parse it as state.

### Commit slot split

- **Options considered**: (a) one legacy commit; (b) two slots; (c) three slots.
- **Approach chosen**: (c) — `c1` parser and command, `c2` guards, `c3` docs and the final report-owned commit.
- **Rationale**: `c1` is purely additive and cannot change any existing surface, so the byte-identical golden requirement holds trivially at that commit and a bisect can separate "the parser is wrong" from "a guard fires in the wrong place". Folding the guards into `c1` (option a or b) makes the one behavior-changing commit also the largest one, which is the split Tier 3 review most needs. Three is the smallest split that isolates the behavior change on its own.

### `matter --check` fails as a finding, not a `die`

- **Options considered**: (a) `die` inside `matter_check_file`; (b) emit a `_mc` finding.
- **Approach chosen**: (b).
- **Rationale**: `matter --check` has an established contract of collecting every finding and exiting 1 (`bin/seams.sh:3022`); a `die` would truncate the other findings on the same file and change the shape of a lint that agents run before review. A finding fails closed and keeps the contract.

### Malformed fixtures are generated in-scenario

- **Options considered**: (a) commit corrupt `.jsonl` fixtures under `tests/fixtures/`; (b) write the corruption into each scenario's temp repo.
- **Approach chosen**: (b).
- **Rationale**: each corruption is a one-line mutation of a ledger the scenario just produced through the real `seams record` writer, so (b) keeps the "valid" baseline honest instead of hand-authored. `tests/fixtures/` currently holds only `.toml` setup files, and committing deliberately malformed JSONL invites unrelated repo-wide tooling to trip on it.

## Proposed Code Changes

### `bin/seams.sh` — parser contract (LED-001)

New functions, inserted in the "Durable records ledger" block immediately after `records_ledger` (`:1112`) and before the digest cache at `:1116`.

```
ledger_row_count <file>     # physical rows; 0 for a missing or zero-byte file
ledger_findings  <file>     # findings on stdout; exit 0 = valid, 1 = invalid
ledger_require_valid <root> # memoized; die with capped findings when invalid
```

`ledger_row_count` counts physical lines with `awk 'END { print NR }'`. A final line with no trailing newline counts as one row. A zero-byte file yields `0`; a file containing only a newline yields `1`.

`ledger_findings` is the whole contract and is the symbol the direct tests call.

1. Missing file, or file of size zero: print nothing, return 0.
2. Physical scan, one `awk` pass. For each line matching `^[[:space:]]*$`, emit `line <N>: blank physical row (schema v1 is one JSON object per physical line)`.
3. Structural pass, one `yq -p json` fork over the whole file, expression evaluated per document so the K-th output line describes the K-th document. Capture stdout and status together. **If the status is non-zero, discard the captured stdout entirely** and emit `malformed JSON at or before record <K+1>: <first line of yq stderr>`, where `K` is the number of documents yq had emitted. No verdict from a failed pass is read.
4. If the status is zero, require `documents == rows`; otherwise emit `<rows> physical rows produced <documents> JSON documents; schema v1 requires exactly one JSON object per physical line`.
5. Per-document verdicts become findings prefixed `record <K>:`.
6. Return 1 if any finding was emitted, else 0.

Per-document verdict rules, checked in this order and reported with the offending yq type tag:

| Condition | Finding |
| --- | --- |
| `type != "!!map"` | `value is <tag>, not a JSON object` |
| `schema_version` absent | `missing schema_version` |
| `schema_version` type not `!!int` | `schema_version is <tag>, not an integer` |
| `schema_version != 1` | `unsupported schema version <v> (this build reads v1)` |
| any of `issue artifact digest record role outcome source recorded_at` absent | `missing core field '<f>'` |
| any of those present with type not `!!str` | `core field '<f>' is <tag>, not a string` |
| any of `target sha details evidence evidence_digest` present with type not `!!str` and not `!!null` | `'<f>' is <tag>, not a string or null` |
| `slot` or `slot_row` present with type not `!!str` | `'<f>' is <tag>, not a string` |
| any other key | ignored |

Field-value semantics are deliberately not validated. An empty-string `digest`, an unknown `outcome`, or an unparseable `recorded_at` are legal to this parser; enforcing those is the routing layer's job, and rejecting them here would brick sessions whose ledgers predate any later value tightening.

`ledger_require_valid <root>` resolves the path with `records_ledger`, returns 0 immediately when that is empty or the file is missing, memoizes success in a new `LEDGER_VALID_FOR` global, and on failure `die`s with:

```
the records ledger is not valid schema-v1 JSONL — lifecycle state cannot be derived:
  <finding>
  ...
  … <n> more finding(s)
diagnose with: seams ledger check
seams never repairs or rewrites the ledger: it is append-only evidence
```

Findings are capped at the first 10 in the guard message, because guard output rides in agent context; `seams ledger check` prints all of them. The `… <n> more finding(s)` line appears only when the cap truncates.

### `bin/seams.sh` — cache hardening (LED-001)

`load_ledger` (`:1150`) stops writing yq's stdout unconditionally. Its assignment must check the parse status and leave `LEDGER_TSV` empty when the parse failed, so no valid prefix is ever cached. `LEDGER_LOADED_FOR` is still set, so the failed parse is not retried per artifact.

`ledger_invalidate` (`:1161`) additionally clears `LEDGER_VALID_FOR`, because `record_append` appends a row and the previous validity verdict no longer describes the file.

### `bin/seams.sh` — the guard call sites (LED-001)

Each site calls `ledger_require_valid "$root"` from the main shell, never inside a command substitution. Placement is pinned per site:

| Site | Insert after | Insert before |
| --- | --- | --- |
| `run_state` (`:3709`) | `root="$(project_root)"; cd "$root"` (`:3721`) | the `seams.toml` load |
| `cmd_progress` (`:3981`) | the artifact-folder check (`:3993`) | `load_ledger "$root"` (`:3994`) |
| `cmd_info` (`:4183`) | the artifact-folder check (`:4195`) | seam-id normalization (`:4196`) |
| `cmd_diff` (`:4311`) | the artifact-folder check inside the `^[0-9]{1,4}$` branch (`:4317`) | `printf -v seam` (`:4318`) |
| `cmd_summary` (`:4537`) | the artifact-folder check (`:4540`) | seam-id normalization (`:4541`) |
| `cmd_record_show` (`:2112`) | `lf="$(records_ledger "$root")"` (`:2117`) | the missing-ledger short-circuit (`:2118`) |
| `cmd_feedback` (`:1208`) | `lf="$(records_ledger "$root")"` (`:1221`) | the missing-ledger short-circuit (`:1222`) |
| `cmd_record` (`:2164`) | `rel="${file#"$canonical_root"/}"` (`:2213`) | the spike-first carving gate |
| `cmd_route` (`:3217`) | the prior-failure block's opening test (`:3308`) | `load_ledger "$root"` (`:3309`) |
| `cmd_set` `done` branch (`:4367`) | the `true`/`false` normalization | `all_non_superseded_seams_complete` (`:4389`) |

`run_state`'s guard precedes stage derivation, so `seams state --expect <stage>` also fails closed instead of comparing against a stage derived from a prefix.

`cmd_record`'s placement is the load-bearing one for acceptance criterion 5. Every argument-shaped rejection already fires earlier and keeps its precedence: unknown option, `record takes exactly one artifact`, the `--show` exclusivity check, the usage line, `--target must be implementation|report`, the session-done refusal, `canonical_regular_file`, the placement check, and `validate_record_artifact`. The guard then runs before the spike-first gate's `artifact_stage` call, which is `cmd_record`'s first ledger read. It is also far before `details="$(cat)"` at `:2472`, so a corrupt ledger exits non-zero without consuming stdin — the same validate-first-stream-second ordering the comment at `:2466` already states. No append, no evidence adoption, and no `.seams/<issue>/evidence/` copy has happened at that point.

`matter_check_file` (`:3022`) is the one exception to the `die` pattern. Inside the existing branch guarded by `-f "$(records_ledger "$root")"` (`:3092`), call `ledger_findings` first; when it fails, emit one `_mc` finding — `records ledger is not valid schema-v1 JSONL (run: seams ledger check); the slot_row snapshot lint cannot run` — and skip `slot_snapshot_findings`. The lint then exits 1 without asserting that recorded slot rows match a snapshot it could not read.

### `bin/seams.sh` — `seams ledger check` (LED-001)

New `cmd_ledger` placed next to `cmd_record_show`. Argument contract:

- `seams ledger check` is the only accepted form. Bare `seams ledger` and any other subcommand `die` with `usage: seams ledger check`.
- `--agent <type>` is accepted and consumed, matching every other command.
- Any other option `die`s with `unknown ledger option: <arg>`.

Output, always on stdout, in this order:

```
# Ledger check — <ledger path relative to the project root>
status:  missing | empty | valid | INVALID
records: <n>
```

`missing` when no ledger file exists, `empty` for a zero-byte file, both with `records: 0` and exit 0. `valid` reports `ledger_row_count` and exits 0. `INVALID` appends a `## Findings` block with every finding indented two spaces, then the recovery boundary line `seams never repairs or rewrites the ledger: it is append-only evidence — restore it from history or archive it and re-record`, and exits 1.

The command creates nothing. `records_ledger` is pure string composition, and no `mkdir -p "$(dirname "$lf")"` runs on this path, unlike `record_append` (`:2098`). The universal `.seams/commands.jsonl` invocation log (`log_invocation`, `:242`) still fires, as it does for every non-help command; that is unchanged telemetry, not a ledger write.

### `bin/seams.sh` — dispatch and help (LED-001)

- Add `ledger` to the quiet-banner command list at `:5228`, so the report on stdout is not accompanied by the ASCII banner on stderr.
- Add `ledger) shift; cmd_ledger "$@" ;;` to the dispatch `case` at `:5231`, adjacent to `record)`.
- `usage()` (`:270`): one line, `ledger    check the records ledger against schema v1 (read-only)`.
- `usage_full()` (`:304`): a `seams ledger check` entry stating that it diagnoses only, never repairs, and that a missing or empty ledger is valid initial state.

### `tests/seams-ledger-scenarios.sh` — new suite (LED-001)

New file, discovered automatically by `tests/run-all-scenarios.sh`'s `tests/seams-*-scenarios.sh` glob. It reuses the established harness shape from `tests/seams-record-scenarios.sh`: `mktemp -d` root with a cleanup trap, per-scenario `make_repo`, `SEAMS_PR_VERIFY=off`, and `fail`/`assert_eq`/`assert_contains` helpers.

### `docs/running-a-session.md` — operator documentation (LED-001)

Extend the "Restart-Safe, Evidence-Backed Records" section, which already names `.seams/<issue>/records/ledger.jsonl` at line 75. Add: the ledger is schema-v1 JSONL, one JSON object per physical line; `seams ledger check` diagnoses it read-only and never repairs it; a missing or empty ledger is valid initial state, not damage; when the check fails, every lifecycle route refuses to derive state or append rather than reporting a partial history; recovery is restoring the file from version control or archiving it and re-recording the boundaries, and SEAMS deliberately offers no rewrite lane because the ledger is append-only evidence.

### `CHANGELOG.md` — `[Unreleased]` (LED-001)

One `### Added` entry for `seams ledger check` and one `### Changed` entry for the fail-closed behavior, naming the affected surfaces. No `VERSION` bump; per `AGENTS.md`, cutting a release is its own commit.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Parser contract plus the read-only `seams ledger check` command and its direct parser tests; no existing surface changes behavior | `bin/seams.sh` (`ledger_row_count`, `ledger_findings`, `ledger_require_valid`, `cmd_ledger`, dispatch, `usage`, `usage_full`), `tests/seams-ledger-scenarios.sh` | bash tests/seams-ledger-scenarios.sh |
| c2 | Fail-closed guards at every ledger-backed public entry, `load_ledger` cache hardening, and the malformed-ledger scenarios | `bin/seams.sh` (`load_ledger`, `ledger_invalidate`, `run_state`, `cmd_progress`, `cmd_info`, `cmd_diff`, `cmd_summary`, `cmd_record`, `cmd_record_show`, `cmd_feedback`, `cmd_route`, `cmd_set`, `matter_check_file`), `tests/seams-ledger-scenarios.sh` | bash tests/seams-ledger-scenarios.sh && bash tests/seams-record-scenarios.sh |
| c3 | Operator documentation, changelog, and the full regression sweep; final report-owned commit | `docs/running-a-session.md`, `CHANGELOG.md` | bash tests/run-all-scenarios.sh |

## Production Deploy Safety

Per **Branching Strategy**, this seam is independent to `main`: branch from `origin/main`, PR targets `main`, and the PR is listed in the base PR's nested stack list. `depends_on` is empty, so no rebase ordering applies. Slots `c1` and `c2` are local-only work products; nothing is pushed or published before the Tier 3 report gate. There is no migration, no data rewrite, and no rollback step beyond reverting the commits — an operator on an older build reads the same ledger files this build reads.

## Test Plan

### Direct parser-contract coverage

Sourced with `SEAMS_SOURCE_ONLY=1 source "$SEAMS"` in a subshell, calling `ledger_findings` on a fixture and asserting both the exit status and the exact stdout — the pattern `run_parser` uses at `tests/seams-slot-scenarios.sh:153`.

| Case | Expected |
| --- | --- |
| file does not exist | exit 0, no output |
| zero-byte file | exit 0, no output |
| one-byte file containing only a newline | exit 1, blank-physical-row finding for line 1 |
| full record with every field the writer emits | exit 0, no output |
| record missing `target`, `sha`, `details`, `evidence`, `evidence_digest` | exit 0, no output |
| record carrying `slot` and `slot_row` | exit 0, no output |
| record missing `slot` and `slot_row` | exit 0, no output |
| record carrying an unknown extra key | exit 0, no output |
| `schema_version: 2` | exit 1, unsupported-schema-version finding |
| `schema_version: "1"` | exit 1, `!!str` type finding |
| `schema_version` absent | exit 1, missing-field finding |
| each of the nine core fields absent, one per fixture | exit 1, missing-core-field finding naming that field |
| `outcome` as an integer | exit 1, core-field type finding |
| `target` as an integer | exit 1, string-or-null finding |
| `target` explicitly `null` | exit 0, no output |
| `slot` as an integer | exit 1, string finding |
| top-level JSON array | exit 1, not-an-object finding |
| top-level string, number, `true`, and `null` documents | exit 1, not-an-object finding naming the tag |
| blank row between two valid records | exit 1, blank-physical-row finding |
| truncated final row | exit 1, malformed-JSON finding |
| malformed first row followed by valid rows | exit 1, malformed-JSON finding and no per-record verdicts |
| one record pretty-printed across three lines | exit 1, rows-versus-documents finding |

The malformed-first-row case is the all-or-nothing assertion: stdout must contain no verdict derived from the documents yq emitted before it failed.

### `seams ledger check` command coverage

- Missing ledger: exit 0, `status:  missing`, `records: 0`, and `.seams/<issue>/records/` still does not exist afterwards.
- Zero-byte ledger: exit 0, `status:  empty`, `records: 0`, ledger byte size still 0 and mtime unchanged.
- Valid ledger of `N` records written through real `seams record` calls: exit 0, `status:  valid`, `records: N` matching `wc -l`.
- Corrupt ledger: exit 1, `status:  INVALID`, a `## Findings` block, the recovery boundary line, and a ledger whose SHA-256 is byte-identical before and after the run.
- `seams ledger` with no subcommand, and `seams ledger repair`: both exit non-zero with the usage line.

### Fail-closed surface coverage

One scenario per corruption shape — truncated final row, blank interior row, non-object row, `schema_version: 2`, and integer `outcome` — each built by recording real approvals through `seams record` and then corrupting the resulting ledger. For each, assert non-zero exit and the guard's first message line from: `state`, `state --expect <the stage the intact prefix would have produced>`, `progress`, `info 0001`, `diff 0001`, `summary 0001`, `record --show <plan>`, `feedback <plan>`, `route`, `matter --check <plan>`, and `set done true`.

Two assertions carry the acceptance criteria that a generic "it exits 1" check would miss:

- **No prefix leaks.** For the truncated-final-row shape, assert that no surface's combined stdout+stderr contains the artifact path, the stage token, or the outcome word that the intact prefix would have produced. The verified reduction is `LC_REVIEW=approved` from a one-good-row ledger, so `approved` and the plan's basename are the strings to forbid.
- **`record` changes nothing.** Snapshot the ledger's SHA-256, `git status --porcelain`, and the presence of `.seams/<issue>/evidence/` before and after a rejected `seams record`, and assert all three are unchanged. Separately, pipe a heredoc into `seams record <plan> --outcome changes_requested --details - --source agent-session:x` against a corrupt ledger and assert non-zero exit with the ledger diagnostic, proving stdin was not consumed by a command that then failed.

### Argument-error precedence

Against a corrupt ledger, assert that each of these still produces its own pre-existing message rather than the ledger diagnostic: `seams record --outcome approved` with no artifact; `seams record <plan> --bogus`; `seams record <plan> --outcome approved --target nonsense --source agent-session:x`; `seams record --show <plan> --outcome approved`; `seams record <plan> --outcome approved --source agent-session:x` against a path outside the artifact folder.

### Regression coverage

- `bash tests/seams-record-scenarios.sh` and `bash tests/seams-slot-scenarios.sh` pass unchanged. The latter contains `scenario_read_surfaces_byte_identical`, which is the direct check that `tests/expected/read-surfaces-*.txt` still match byte for byte.
- `READ_SURFACES_REGEN` is never set during this seam, and no file under `tests/expected/` is modified. A diff touching `tests/expected/` is a review-blocking finding, not a fix.
- `bash tests/run-all-scenarios.sh` is the c3 verification and the extended pass the verifier records `verified` against.

### Slow-path verification

Not recommended. The full sweep `bash tests/run-all-scenarios.sh` is this repository's complete hermetic suite and runs as c3's verification; there is no slower tier above it here.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| The required-field set rejects a legitimately older ledger that predates a field | A live session is bricked at every surface, with no repair lane, and the operator must hand-edit append-only evidence | Agent must check instructions | Addressed — required fields are exactly `record_append`'s unconditional group; every field the writer can omit or null is optional, and unknown keys are ignored |
| A guard emits output on a *valid* ledger | `tests/expected/read-surfaces-*.txt` stop matching and a reviewer is tempted to regenerate them, destroying the byte-identical evidence | Agent must check instructions | Addressed — `ledger_require_valid` prints nothing on success, and `scenario_read_surfaces_byte_identical` is a required check on c2 |
| A guard is placed inside a command substitution | `die` exits only the subshell and the caller silently continues on partial state | Agent may decide | Addressed — every call site in the table above is in the main shell, and the "no prefix leaks" assertion detects the failure behaviorally |
| yq's error text changes across versions | A finding string test breaks on a different yq build | Agent may decide | Addressed — yq stderr is echoed but never parsed for control flow, and tests assert on SEAMS-authored finding text, not yq's |
| The `documents == rows` rule rejects a ledger some other writer produced pretty-printed | A third-party-written ledger is rejected | Agent may decide | Addressed — `record_append` is the only writer in the repository and emits `-I0` single-line JSON; the rule is the JSONL invariant, and the diagnostic names it explicitly |
| The extra `awk` + `yq` fork per invocation regresses CLI latency | `seams state` gets slower on every coordinator turn, against the trend `docs/performance.md` tracks | Agent may decide | Addressed — one memoized pair of forks per process, on a file `load_ledger` already parses once |
| `seams set done true` reports the ledger error instead of "a non-superseded seam is incomplete" | An operator reads a changed message for a corrupt-ledger session | Agent may decide | Addressed — the new message is strictly more accurate; the old one fires unchanged whenever the ledger is valid |
| A future ledger reader is added without the guard | It sees an empty `LEDGER_TSV` and reports "no records" | Agent may decide | Addressed — the hardened `load_ledger` makes the floor empty rather than partial, so the failure is a visible absence, never a fabricated approval |

## Dependencies

None beyond plan ordering. `depends_on` is empty, and the parser depends only on `yq`, whose presence `bin/seams.sh:816` already asserts at startup.
