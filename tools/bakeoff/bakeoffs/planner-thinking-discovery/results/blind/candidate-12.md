---
artifact: seam_plan
issue: SEAMS-LEDGER-001
seam_id: "0001"
title: "Fail closed on an invalid lifecycle ledger"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers** because it changes runtime behavior of every lifecycle read and adds a new hard-failure path in front of recorded workflow state."
commit_slots: 3
checklist_ids: ["LED-001"]
branch: "feat/seams-ledger-001-led-001-ledger-fail-closed"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-ledger-integrity.md
description: "The CLI currently derives lifecycle state from whatever prefix of .seams/<issue>/records/ledger.jsonl yq manages to parse before it errors, so a truncated or corrupted ledger silently under-reports approvals, commits, and handoffs instead of stopping. This seam adds one all-or-nothing schema-v1 parser, routes every ledger-backed read and the record command through it, and exposes the same diagnosis as a read-only seams ledger check."
summary: "Add a read-only schema-v1 ledger validator, expose it as seams ledger check, and make every ledger-backed command refuse to derive, display, or append state when the ledger does not parse."
key_points:
  - "One validator function is the single authority; every guarded command calls it in the main shell before reading, printing, or mutating anything."
  - "Missing and zero-byte ledgers stay valid initial state with zero records; blank rows, non-objects, wrong schema versions, wrong core-field types, and malformed JSON are rejected whole-file."
  - "Byte-compatibility for valid ledgers is verified by re-running the existing record and slot suites, including the read-surface goldens, without regeneration."
depends_on: []
expected_files:
  - bin/seams.sh
  - tests/seams-ledger-scenarios.sh
  - docs/running-a-session.md
  - CHANGELOG.md
  - checksums.txt
risk_flags:
  - behavior_change
  - new_failure_path_on_lifecycle_reads
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Fail closed on an invalid lifecycle ledger

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

SEAMS keeps every workflow decision in one append-only records file per session, and today the CLI quietly tolerates that file being damaged: it reports whatever it could read and carries on. This seam makes damage stop the session instead of silently rewriting its history, and adds a read-only `seams ledger check` so an operator can see exactly which line is wrong.

Why now: LED-001 is the integrity floor for every other item in the ledger-integrity plan, because approvals, commits, and handoffs are only trustworthy if a partial read can never be mistaken for the whole truth.

What changes observably: with an intact ledger nothing changes at all; with a damaged one, `state`, `progress`, `info`, `diff`, `summary`, `record`, `record --show`, and `feedback` stop with one diagnostic naming the offending line, and no lifecycle conclusion is printed.

Tier 3 detail. The risky change is the new hard-failure path on reads that previously always succeeded: a session whose ledger is damaged can no longer advance until the file is restored by hand. The Proposed Code Changes entry carrying it is `bin/seams.sh` / `ledger_require_valid`. Blast radius: the exit status and stderr of the guarded commands on a damaged ledger, plus refusal to append a new record; no stored data is written, migrated, or repaired by this seam, and behavior on valid, missing, and zero-byte ledgers is unchanged.

## Discovery Summary

There are two ledger read paths, not one, and the plan must guard both. The cached path is `load_ledger`, which projects the whole file to TSV with a single `yq -p json -o tsv` pass into `LEDGER_TSV`; `artifact_lifecycle`, `artifact_record_rows`, `artifact_commit_sha`, `artifact_superseded_rel`, and `slot_committed_rows` all read that cache. The direct path re-reads the JSONL with `yq ea` to preserve multiline text and per-record fields: `latest_record_details`, `latest_record_evidence`, `slot_row_snapshot`, `slot_evidence_ref`, plus inline reads inside `cmd_feedback` and `cmd_record_show`.

The fail-open is concrete and measured. `load_ledger` ends its pass with `2>/dev/null || true`, and yq streams rows for every document preceding a malformed one before it errors: against a file whose third line is `{oops`, `yq -p json -o tsv` printed two rows and then exited 1. So a truncated ledger today yields a truncated `LEDGER_TSV` that every reducer treats as complete.

yq v4.53.2 silently skips blank documents. A blank physical row is therefore invisible to any yq-based check and needs a bash line scan. It also breaks index arithmetic: once a blank row exists, yq's document indices no longer map to physical line numbers.

yq's `!=` is type-loose. A row with `"schema_version":"1"` passed a `.schema_version != 1` filter and was only caught by adding `(.schema_version | type) != "!!int"`. Separately, absent keys vanish from constructed arrays, so a batch check of the form `[.a,.b,.c] | map(select(type != "!!str"))` silently shrinks and reports nothing; core fields must be type-checked one by one.

A zero-byte ledger is not currently treated as empty. `load_ledger` guards only on `-f`, and yq turns a zero-byte file into one null document, so `LEDGER_TSV` holds a single phantom row whose fields are all `-`. It is harmless only by accident, because no artifact path equals `-`.

The writer contract is additive. `record_append` emits `schema_version`, `issue`, `artifact`, `digest`, `record`, `role`, `outcome`, `source`, and `recorded_at` on every row; it emits `target`, `sha`, `details`, `evidence`, and `evidence_digest` as JSON `null` when empty; it adds `slot` and `slot_row` only under `with(select(strenv(SLOT) != ""))`. Validation must accept rows that predate the newer nullable fields and rows that carry unknown newer keys.

`seams record` reads stdin only at `--details -`, and that read happens after `artifact_stage`. A guard placed at root resolution therefore precedes both stdin consumption and every filesystem or `gh` side effect, while leaving the pre-root argument checks untouched.

An unknown first argument falls through the dispatch `case` to `route_entry`, which starts a spike intake session. `ledger` must be added to the dispatcher explicitly, and to the quiet list that suppresses the stderr banner for machine-facing commands.

Recovery advice cannot mention git. `git_local_ignore "/.seams/"` excludes the whole session directory from the checkout, so the ledger is never committed. The one durable copy the tooling makes is `seams cleanup`, which archives all of `.seams/` including the records ledger into `~/.seams/archive/<repo>/<issue>-<timestamp>/`.

`bin/seams.sh` is manifest entry 1 and carries a committed SHA-256 in `checksums.txt`; `install.sh` dies on a mismatch during a remote install. Nothing under `tests/` or `docs/` is in `manifest.txt`. No existing scenario checks that the committed checksum matches the working `bin/seams.sh`.

`seams verify --slot` does not read the ledger: it resolves the row through `plan_slot_table` and `slot_row_from` against the plan file.

The plan document named in front matter, `docs/plans/2026-08-01-ledger-integrity.md`, does not exist in this checkout; `docs/plans/` currently ends at `2026-07-21-hybrid-seams-commit-slots.md`. See Dependencies.

## Seam Boundary

- **Smallest slice now**: one schema-v1 all-or-nothing validator in `bin/seams.sh`, the `seams ledger check` command that reports it, guard calls at every ledger-backed public entry point, a new hermetic scenario suite, and the operator recovery documentation — sequenced as the three commits declared in Planned Commits.
- **Checklist coverage**: LED-001 in full, including all seven acceptance criteria.
- **Explicit non-scope**: any repair, rewrite, truncation, or quarantine of a damaged ledger; validation of the sibling `records/routes.jsonl` and `records/usage.jsonl` streams; guards on `seams route`, `seams usage`, `seams ask`, `seams verify`, and `seams status`; the agent-facing partial `template/shared/context-commands.md` and its `build/` fan-out.
- **Why this is not smaller**: the validator without the guards leaves the fail-open bug in place, and the guards without the validator have nothing to call. Splitting the guard rollout by command would leave the CLI in a state where `seams state` refuses a ledger that `seams progress` still reduces, which is a worse contract than either end state. The three commit slots are the smallest split that keeps every intermediate tree green and reviewable.

## Tier Rationale and Gates

- **Tier evidence**: Tier 3 under **Approval Tiers**, category "behavior change". Commands that previously always exited 0 on a readable session can now exit 1, and the mutating `seams record` gains a refusal that blocks recording real work. This is not a mechanical no-behavior-change move, so Tier 2 does not apply.
- **Gate impact**: plan reviewer approval plus a `/discuss` human plan approval before implementation, and that approval covers the declared three-slot list. After implementation, report-reviewer approval plus a `/discuss` human approval before the final commit and any publication. Intermediate slots c1 and c2 are recorded on this plan with the two-phase pair and require `--evidence` from `seams verify --seam 0001 --slot c<k>`.
- **Risk alignment**: the risk matrix is dominated by one scenario — an over-strict validator rejecting a legitimate historical row and bricking a live session. That is a single concern, not a bundle, so the seam is not split further. The mitigation is the acceptance half of the parser matrix in the Test Plan.

## Design Decisions

### D1 — Where the guard fires

**Options considered.** (a) Inside `load_ledger`, the one cache-loading choke point. (b) In the top-level dispatch `case`, before the subcommand function is called. (c) At each ledger-backed public command entry, in the main shell.

**Approach chosen.** (c), with one guard function called explicitly at each entry point after that command's own argument validation.

**Rationale.** (a) cannot fail closed reliably, because `die` inside a subshell is discarded by two existing call shapes: `slot_snapshot_findings` reads `< <(slot_committed_rows ...)` in a process substitution, and `matter_check_file` tests `[[ -n "$(slot_committed_rows ...)" ]]`, which throws away the exit status. (a) also misses the four direct-JSONL readers and the inline reads in `cmd_feedback` and `cmd_record_show`, which never touch `load_ledger`. (b) is a single insertion point but breaks acceptance criterion 5, because it would fire before `seams record` parses its arguments and would invert the existing argument-error precedence; it would also break `seams diff <sha>`, which is pure git and must keep working during recovery. (c) costs one line per entry point and puts every call in the main shell, where `die` terminates the process.

### D2 — How a ledger is validated

**Options considered.** (a) One `yq ea` pass over all documents plus a bash blank-row prescan. (b) One `yq -p json` fork per physical line. (c) Trust yq's exit status from the existing `load_ledger` pass and reject on non-zero.

**Approach chosen.** (a): a bash scan for blank rows and the physical record count, then a single `yq ea -p json` expression that reports the first structurally invalid document index.

**Rationale.** (b) is O(rows) process forks against a file the CLI already reads once per invocation and would regress every `seams state` in a long session. (c) cannot see a blank row at all, cannot distinguish an absent nullable field from a wrongly typed one through the TSV projection, and cannot detect an unsupported `schema_version`; it also cannot produce a line number. (a) adds exactly one `yq` fork per process, memoized, and is the only option that satisfies all of acceptance criterion 2.

### D3 — Attributing a malformed line

**Options considered.** (a) Report the file without a line number, quoting yq's message. (b) Binary-search the file with repeated yq runs. (c) Count the documents yq streams before it fails.

**Approach chosen.** (c). On the failure path only, re-run the streaming form `yq -p json -o tsv '"."'` and count emitted lines; the first malformed physical line is that count plus one.

**Rationale.** Measured against a four-row file whose third row is `{oops`: the streaming pass emitted two lines and then errored, giving line 3 exactly. (a) leaves the operator scanning the file by hand, which is the whole point of the command. (b) costs log(n) forks for the same answer. The extra fork in (c) never runs on a valid ledger.

**Consequence, pinned.** Because yq skips blank documents, document indices only map to physical lines when no blank row exists. When the blank scan finds a blank row, that row is reported and the yq attribution is not run. Otherwise the reported line is the lower of the blank-scan result and the yq-derived index, and since blanks are reported first, the reported line is simply the yq-derived one.

### D4 — What schema v1 requires

**Options considered.** (a) Require every field the current `record_append` writes. (b) Require only the fields a reader dereferences for routing, type-check the rest when present, and accept unknown keys. (c) Require a closed key allowlist.

**Approach chosen.** (b). Core required fields, each of which must be a JSON string: `artifact`, `digest`, `record`, `outcome`, `source`, `recorded_at`. `schema_version` must be the JSON integer `1`. Optional fields, which may be absent or `null` and must be strings when present and non-null: `issue`, `role`, `target`, `sha`, `details`, `evidence`, `evidence_digest`, `slot`, `slot_row`. Unknown keys are accepted.

**Rationale.** (a) and (c) both fail closed on the additive writer contract that acceptance criterion 2 requires us to accept: `record_append` adds `slot` and `slot_row` conditionally, and emits five fields as `null`, so a ledger written by an older or newer build legitimately differs in key set. (b) rejects exactly the shapes a reader would silently mis-derive from — an absent `outcome` changes routing, whereas an absent `role` only degrades a display line in `cmd_record_show`.

### D5 — All-or-nothing caching

**Options considered.** (a) Rely on the entry-point guards alone. (b) Also make `load_ledger` refuse to populate `LEDGER_TSV` from a failed pass.

**Approach chosen.** (b). `load_ledger` captures the yq output into a local, and assigns `LEDGER_TSV` only when yq exits 0; on failure the cache stays empty and the function still returns 0.

**Rationale.** The guards make this unreachable in practice, but acceptance criterion 3 is a property of the cache, not of the callers, and encoding it structurally means a future reader added without a guard degrades to "no records" rather than to "a plausible-looking prefix". Returning non-zero is rejected because callers run under `set -euo pipefail` in contexts where a non-zero return would abort with no diagnostic.

### D6 — `seams ledger check` surface and exit codes

**Options considered.** (a) Exit 1 on an invalid ledger, matching `die`. (b) A distinct exit code, in the style of `seams ci-watch`.

**Approach chosen.** (a), exit 1, with the diagnostic on stderr and nothing on stdout.

**Rationale.** Every fatal path in `bin/seams.sh` exits 1 through `die`; `ci-watch` is the deliberate exception because it reports a remote CI verdict rather than a local failure. Adding a bespoke code here would invite callers to branch on a number no other guard emits, and the guarded commands would still exit 1 for the same condition, so the contract would be inconsistent within one seam.

**Also pinned.** The command diagnoses only. There is no `--fix`, `--repair`, or `--truncate` flag, and no flag is reserved for one, so the read-only contract is not softened by an obvious extension point.

### D7 — Which surfaces stay unguarded

**Approach chosen.** `seams diff <sha>` with a non-seam-id ref, `seams verify`, `seams route`, `seams usage`, `seams ask`, and `seams status` are not guarded.

**Rationale.** `seams diff <sha>` runs `git show` and derives nothing from the ledger; an operator recovering a session needs it. `seams verify` resolves its slot row from the plan's Planned Commits table, not the ledger, and writes evidence rather than concluding anything about lifecycle. `route` and `usage` write shadow telemetry: `cmd_route` returns a byte-identical no-op unless the routing config is `shadow` or `enforce`, and a wrong attempt count trains a model rather than gating work. `status` reads no ledger at all.

**Counterweight, pinned as in scope.** `seams matter --check` and `seams set done true` *are* guarded, because both convert a leaked prefix into a false pass: `matter_check_file` skips the recorded-slot snapshot lint when `slot_committed_rows` comes back empty, and `all_non_superseded_seams_complete` would mark a session finished while an incomplete seam's records sit past the corruption.

### D8 — Which documentation changes

**Options considered.** (a) `docs/running-a-session.md` plus the CLI's own `usage`/`usage_full`. (b) Also `template/shared/context-commands.md`, the agent-facing command list.

**Approach chosen.** (a).

**Rationale.** Per AGENTS.md, editing any `template/shared/` partial requires running `./install.sh` and committing the regenerated `build/` fan-out, `manifest.txt`, and `checksums.txt` in the same commit. `seams ledger check` is an operator diagnostic for a broken session, not a step in any agent's workflow, so bundling a distribution-artifact regeneration into a fail-closed behavior seam buys nothing. The agent-facing partial is left to a later seam in the same plan document.

## Proposed Code Changes

### `bin/seams.sh` — parser (LED-001)

New functions in the "Durable records ledger" block, beside `records_ledger` and above `load_ledger`.

```
ledger_check_file <path>
  stdout : nothing when valid; exactly one line "line <N>: <reason>" when invalid
  sets   : LEDGER_ROWS  = physical record count (0 for a zero-byte file)
  returns: 0 valid, 1 invalid
  writes : nothing, ever

ledger_require_valid <root>
  returns 0 when: records_ledger "$root" is empty, its file is absent, or it is zero bytes
  memoizes success in LEDGER_VALID_FOR="$root"
  on failure: die with the diagnostic, then one log line with the recovery boundary
  MUST be called from the main shell, never inside $( ) or < ( )
```

`reason` is a closed set: `blank physical row`, `not a JSON object`, `malformed JSON`, `unsupported schema_version (expected 1)`, and `core field <name> must be a string` where `<name>` is one of `artifact`, `digest`, `record`, `outcome`, `source`, `recorded_at`.

Detection order inside `ledger_check_file`: zero-byte short-circuit returning 0 records; bash line scan for a blank or whitespace-only physical row, which reports and stops; single `yq ea -p json` structural pass; on its failure, the streaming count pass of D3 to attribute the line. The structural expression must type-check `schema_version` with `type` as well as value, and must test each core field separately, per the two yq behaviors recorded in Discovery.

Guard message, emitted identically by every guarded command and by `seams ledger check`:

```
[seams] ERROR: invalid records ledger .seams/<issue>/records/ledger.jsonl: line 7: malformed JSON
[seams] lifecycle reads are all-or-nothing and seams never repairs the ledger. Re-run the same
        diagnosis with 'seams ledger check'. Records are append-only, so a partial trailing line
        can be deleted; otherwise recover the file from ~/.seams/archive/<repo>/<issue>-<ts>/.
```

`load_ledger` gains a zero-byte short-circuit before the yq pass, and the conditional assignment of D5. `ledger_invalidate` additionally clears `LEDGER_VALID_FOR` and `LEDGER_ROWS`, so the memo cannot survive the append in `record_append`.

### `bin/seams.sh` — command (LED-001)

New `cmd_ledger`, placed beside `cmd_record_show`. It accepts the single subcommand `check`; any other or missing subcommand dies with `usage: seams ledger check`. `--agent` needs no local handling because the top-level flag loop strips it before dispatch. With no issue configured it dies with `no issue configured; run 'seams setup' first`, matching `record_append`.

Valid output, exactly two lines on stdout, exit 0:

```
ledger: .seams/<issue>/records/ledger.jsonl
records: 12
```

Missing and zero-byte ledgers print the same two lines with `(absent)` or `(empty)` appended to the first, and `records: 0`. An invalid ledger prints nothing on stdout, emits the guard message on stderr, and exits 1, by calling `ledger_require_valid` so there is one message with one code path.

Dispatch changes at the tail of the file: add `ledger) shift; cmd_ledger "$@" ;;` to the command `case`, and add `ledger` to the quiet list that suppresses the banner for machine-facing commands. Without the first change `seams ledger check` falls through to `route_entry` and starts a spike session.

Help text: one index line in `usage`, and a four-line entry in `usage_full` stating exit 0 with the count, exit 1 with the first offending line and reason, and that it never repairs.

### `bin/seams.sh` — guard call sites (LED-001)

One `ledger_require_valid "$root"` call each, all in the main shell, all before any ledger read, any stdout, and any mutation:

| Function | Anchor | Note |
| --- | --- | --- |
| `run_state` | after `root="$(project_root)"; cd "$root"`, before `load_toml` | also covers `--expect` and the `rebuild` re-bake side effect |
| `cmd_progress` | after the artifact-folder `die`, before `load_ledger` | |
| `cmd_info` | after the artifact-folder `die`, before `seam_effective_source` | |
| `cmd_diff` | inside the `^[0-9]{1,4}$` branch only, before `artifact_commit_sha` | the `git show <ref>` branch stays unguarded per D7 |
| `cmd_summary` | after the artifact-folder `die` | |
| `cmd_record_show` | after `rel` is resolved, before the `yq ea` read | |
| `cmd_feedback` | after `rel` is resolved, before the `yq ea` read | |
| `cmd_record` | after `root="$(project_root)"`, before `load_toml` | preserves all pre-root argument errors; precedes the `--details -` stdin read |
| `matter_check_file` | inside the existing `seam_plan` branch that already tests for the ledger file | |
| `cmd_set` | in the `done)` branch, only when the parsed value is `true` | leaves `seams set plan` usable during recovery |

Invariant: no guarded command produces stdout before its guard runs, so acceptance criterion 3's "displayed" clause holds by construction rather than by inspection of each printer.

### `tests/seams-ledger-scenarios.sh` — new suite (LED-001)

New file, picked up automatically by the `tests/seams-*-scenarios.sh` glob in `tests/run-all-scenarios.sh`. It follows the existing suite conventions: `mktemp -d` root with an `EXIT` trap, per-scenario git repositories, `SEAMS_PR_VERIFY=off`, and `fail`/`assert_eq`/`assert_contains` helpers. Direct parser coverage uses the `SEAMS_SOURCE_ONLY=1 source "$SEAMS"` hook already used by `tests/seams-slot-scenarios.sh`.

### `docs/running-a-session.md` — operator documentation (LED-001)

Extend "Restart-Safe, Evidence-Backed Records" with a short recovery subsection stating: the ledger is read all-or-nothing; `seams ledger check` is the read-only diagnosis and reports the first offending line; SEAMS never repairs or rewrites the file; `.seams/` is excluded from the checkout so there is no git copy; the append-only shape means a partial trailing line can be deleted by hand; `seams cleanup` archives to `~/.seams/archive/<repo>/<issue>-<timestamp>/`. It must not suggest `git checkout` for the ledger.

### `CHANGELOG.md` — `[Unreleased]` (LED-001)

One `### Added` entry for `seams ledger check` and one `### Changed` entry for the fail-closed reads. No `VERSION` bump; releases are their own commit per AGENTS.md.

### `checksums.txt` — shipped-artifact sync (LED-001)

`bin/seams.sh` is manifest entry 1 with a committed SHA-256, and `install.sh` dies on a mismatch. Every commit in this seam that touches `bin/seams.sh` must be preceded by `./install.sh` and must include the regenerated `checksums.txt`. Expected diff from that run: `checksums.txt` only. `manifest.txt` must not change, because no file is added under a manifest path, and `build/` must not change, because no `template/` source is touched — both are checked as part of the slot verification.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Validator plus the read-only `seams ledger check` command and dispatch wiring; no guards yet | `bin/seams.sh` (`ledger_check_file`, `ledger_require_valid`, `cmd_ledger`, `load_ledger`, `ledger_invalidate`, `usage`, `usage_full`, dispatch case), `tests/seams-ledger-scenarios.sh`, `checksums.txt` | bash tests/seams-ledger-scenarios.sh |
| c2 | Guard rollout across the ten call sites; malformed-ledger and precedence scenarios | `bin/seams.sh` (`run_state`, `cmd_progress`, `cmd_info`, `cmd_diff`, `cmd_summary`, `cmd_record`, `cmd_record_show`, `cmd_feedback`, `matter_check_file`, `cmd_set`), `tests/seams-ledger-scenarios.sh`, `checksums.txt` | bash tests/seams-ledger-scenarios.sh && bash tests/seams-record-scenarios.sh && bash tests/seams-slot-scenarios.sh |
| c3 | Operator recovery documentation and changelog | `docs/running-a-session.md`, `CHANGELOG.md` | bash tests/run-all-scenarios.sh |

Ordering is load-bearing: c1 leaves the tree green with a new command and no behavior change, so the reviewable behavior change in c2 is one isolated diff that can be audited against the reader inventory in Discovery.

## Production Deploy Safety

No service deploy. The shipped artifact is the install payload, and its only safety requirement is the `checksums.txt` regeneration pinned above, verified by `scenario_shipped_checksum_in_sync` rather than by memory. Branch is cut fresh from `origin/main` and the PR targets `main` per **Branching Strategy**; the seam does not stack.

## Test Plan

New scenarios in `tests/seams-ledger-scenarios.sh`:

- `scenario_check_missing_and_empty` — `seams ledger check` with no `records/` directory exits 0 and prints `(absent)` with `records: 0`; with a zero-byte ledger it exits 0 and prints `(empty)` with `records: 0`. Asserts the ledger file is not created and its byte count is unchanged.
- `scenario_check_valid_reports_physical_count` — after a real approve-and-start sequence, `records:` equals `wc -l` of the ledger, and the command exits 0.
- `scenario_parser_contract_matrix` — direct `ledger_check_file` calls over a fixture matrix. Accepted: a current writer row; a historical row lacking `evidence`, `evidence_digest`, and `details`; a slot row carrying `slot` and `slot_row`; a row with `target` and `sha` set to `null`; a row carrying an unknown future key. Rejected, each asserting the exact `line <N>: <reason>`: a blank row, `[1,2]`, `"str"`, `42`, `schema_version: 2`, `schema_version: "1"`, `artifact: 123`, a truncated final row, and a malformed row following two valid rows.
- `scenario_all_or_nothing_no_prefix` — with a valid prefix and a malformed tail, each of `state`, `state --expect fresh_seam`, `progress`, `info 0001`, `summary 0001`, `diff 0001`, `record --show <plan>`, `feedback <plan>`, `matter --check <plan>`, and `set done true` exits 1, prints nothing on stdout, and never prints the prefix's artifact path, digest, or `stage:` line.
- `scenario_record_precedence_and_no_side_effects` — with a malformed ledger, a missing `--outcome` still dies with the usage message and `--target bogus` still dies with the target message, proving argument-error precedence; a fully valid record invocation dies with the ledger diagnostic, leaves the ledger's SHA-256 unchanged, and creates no `evidence/` directory. Stdin non-consumption is asserted by binding stdin to a process substitution that emits only after 30 seconds and requiring the command to return in under 5 seconds by `SECONDS` arithmetic.
- `scenario_recovery_restores_reads` — deleting the malformed trailing line returns every command in `scenario_all_or_nothing_no_prefix` to exit 0, proving nothing was cached or persisted from the failed run.
- `scenario_unguarded_surfaces_still_work` — with a malformed ledger, `seams diff <sha>` against a real commit and `seams verify -- true` both exit 0, pinning the D7 boundary as a test rather than a comment.
- `scenario_shipped_checksum_in_sync` — the `bin/seams.sh` entry in `checksums.txt` matches the working file.

Regression verification, run without `READ_SURFACES_REGEN` so the goldens in `tests/expected/read-surfaces-*.txt` are compared, never rewritten:

```bash
bash tests/seams-ledger-scenarios.sh
bash tests/seams-record-scenarios.sh
bash tests/seams-slot-scenarios.sh
bash tests/run-all-scenarios.sh
bash -n bin/seams.sh
shellcheck -S error bin/seams.sh
```

`shellcheck` is pinned at `-S error` because the file has pre-existing informational findings, and that severity currently exits 0.

Slow path recommended: yes, the full `bash tests/run-all-scenarios.sh` before the final commit. The guard touches shared readers that the entry, e2e, route, and author suites exercise indirectly, so a targeted run would not cover the blast radius.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| Validation is stricter than the historical writer contract | A live session with a legitimate older ledger is bricked on every command, including the ones needed to diagnose it | Agent must confirm with user | Addressed — D4 pins the required set to reader-dereferenced fields, and the acceptance half of `scenario_parser_contract_matrix` fixes it as a test |
| A guard is placed inside a subshell | The failure is discarded and the command silently continues on a partial read | Agent must check instructions | Addressed — D1 fixes main-shell placement, and `scenario_all_or_nothing_no_prefix` asserts exit 1 with empty stdout for every guarded command |
| Guard changes byte output for a valid ledger | Read-surface goldens regress, or an agent parsing `seams state` breaks | Agent must check instructions | Addressed — guards run before any stdout, and the c2 verification re-runs both golden checkpoints without regeneration |
| A ledger-backed reader is added later without a guard | The fail-open returns quietly | Agent may decide | Addressed — D5 makes `load_ledger` degrade to an empty cache instead of a prefix |
| Operator follows recovery advice that does not apply | Time lost chasing a git copy of a git-excluded file | Agent may decide | Addressed — the docs change is pinned to state the append-only trailing-line fix and the `~/.seams/archive` copy, and to omit git |
| `checksums.txt` not regenerated with a `bin/seams.sh` commit | Remote curl installs die on checksum mismatch at `install.sh` | Agent must check instructions | Addressed — `scenario_shipped_checksum_in_sync` |
| Malformed-line attribution is wrong when yq's streaming behavior differs by version | The diagnostic names the wrong line, though the ledger is still correctly rejected | Agent may decide | Addressed — attribution is skipped when a blank row exists, and the line number is a diagnostic aid, never a gate |

## Dependencies

- `docs/plans/2026-08-01-ledger-integrity.md` must exist, be recorded with `seams set plan`, and carry both approval records before implementation seams may record. It is absent from this checkout, and `seams record` rejects a seam artifact whose configured master plan is not approved.
- `yq` v4 must be on PATH. The parser relies on two behaviors measured against v4.53.2: blank documents are skipped silently, and `!=` compares loosely across types. Both are already load-bearing for `load_ledger`; the plan does not add a new tool dependency.
