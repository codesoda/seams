---
artifact: seam_plan
issue: SEAMS-LEDGER-001
seam_id: "0001"
title: "Fail closed on an invalid lifecycle ledger"
tier: 3
tier_rationale: "Tier 3 because it changes runtime behavior of every lifecycle read and of `seams record` — a ledger that today derives a silent `fresh_seam` will instead refuse — which is the 'resolution logic changes' category in **Approval Tiers**."
commit_slots: 3
checklist_ids: ["LED-001"]
branch: "feat/seams-ledger-001-LED-001-fail-closed-ledger"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-ledger-integrity.md
description: "The records ledger is the only durable source of lifecycle truth, but every reader parses it with `yq ... 2>/dev/null || true`, so a corrupt or truncated `ledger.jsonl` currently degrades to 'no records' and the CLI presents an empty lifecycle as fact. This seam adds one validating parser, a read-only `seams ledger check` diagnosis command, and a fail-closed guard on every ledger-backed route."
summary: "Validate `.seams/<issue>/records/ledger.jsonl` as schema-v1 JSONL once per invocation and refuse every lifecycle derivation, audit display, and record append when it is not."
key_points:
  - "One `ledger_scan` parser is the single gate; `load_ledger` stops projecting a valid prefix from a malformed file."
  - "Guards sit in the main shell of each consumer, because `die` inside the existing command substitutions and process substitutions would exit only a subshell."
  - "AC6 is verified by running the untouched `tests/seams-slot-scenarios.sh` read-surface goldens without `READ_SURFACES_REGEN`."
depends_on: []
expected_files:
  - bin/seams.sh
  - tests/seams-ledger-scenarios.sh
  - docs/running-a-session.md
  - docs/seams-in-practice.md
  - CHANGELOG.md
  - checksums.txt
risk_flags:
  - behavior_change
  - lifecycle_state_derivation
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Fail closed on an invalid lifecycle ledger

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

SEAMS keeps every workflow decision — review verdicts, human approvals, commits, handoff — in one append-only records file per session. Today, if that file is damaged, the tool reads it as if it were simply empty and reports the session as brand new, which invites an agent to redo approved work or re-approve something already approved. This seam makes damage loud: any command that would state where the work stands, show an audit, or write a new decision stops with a diagnosis instead. A new read-only `seams ledger check` command tells the operator exactly which row is bad; it never edits the file. Sessions with a healthy ledger, and sessions that have not recorded anything yet, behave exactly as before.

Tier 3 driver: the derived lifecycle result for a damaged ledger changes from "no records recorded" to a hard refusal, and `seams record` gains a new pre-append rejection. The one entry carrying it is `load_ledger` in `bin/seams.sh` — it stops emitting a TSV projection unless the whole file validated first. Blast radius: `state`, `progress`, `info`, `diff <seam-id>`, `summary`, `record`, `record --show`, `feedback`, `route`, and `set done true` gain a fail-closed precondition. No stored data changes: nothing in this seam writes, truncates, or repairs a ledger. Out of scope: automated repair, ledger schema v2, and semantic validation of record ordering.

## Discovery Summary

The fail-open is structural, not incidental. `load_ledger` (`bin/seams.sh:1150`) builds `LEDGER_TSV` with `yq -p json -o tsv ... 2>/dev/null || true`, and mikefarah yq v4 **streams** per-document TSV output before it hits the bad document. I confirmed this against yq v4.53.2: parsing `{"a":1}\n{oops\n` prints the row for document 1, then errors. Under `$( ... || true )` the valid prefix is therefore captured and cached, so AC3's "no valid prefix may be cached" is currently violated by construction, not just by the missing error check.

`yq ea` behaves differently and is the lever: eval-all buffers every document before evaluating, so a malformed file produces a non-zero exit and **zero** stdout. `yq ea` cannot replace the projection, however — with `-o tsv` it flattens all documents into one physical row. Measured on a two-record fixture, the streaming form emits two TSV lines and `ea` emits one. So validation and projection must be two separate yq invocations, in that order.

Three more parser facts that the acceptance criteria depend on, all verified against yq v4.53.2:

- Blank lines are silently skipped. `{"a":1}\n\n{"a":2}\n` yields two documents from three physical rows, so a blank physical row is invisible to any document-level check.
- A zero-byte file yields exactly one `!!null` document. Document count is therefore not a usable record count.
- Two JSON objects on one physical line yield two documents from one row, so JSONL's one-record-per-row contract needs a row-versus-document comparison, not just a parse.
- `wc -l` misses an unterminated final row; `awk 'END{print NR}'` counts it. The physical record count in AC1 must come from awk.

The historical writer contract is documented, not guesswork. `record_append` (`bin/seams.sh:2094`) emits `schema_version`, `issue`, `artifact`, `digest`, `record`, `role`, `outcome`, `target`, `source`, `sha`, `details`, `evidence`, `evidence_digest`, `recorded_at`, plus `slot` and `slot_row` only for slot records. `docs/plans/2026-07-20-capability-routing-and-router-cli.md:927` records the earlier shape as `{schema_version, issue, artifact, digest, record, role, outcome, target, source, sha, recorded_at}`. The delta between them is exactly AC2's "absent newer nullable fields and optional slot fields": `details`, `evidence`, `evidence_digest`, `slot`, `slot_row`. `schema_version` is present in both generations, so requiring it is compatible.

The consumer census is complete and smaller than it looks. TSV consumers all funnel through `load_ledger`: `artifact_record_rows` (1251), `artifact_superseded_rel` (1261), `artifact_commit_sha` (1271), `artifact_lifecycle` (1288), `slot_committed_rows` (1511), and `cmd_route` (3308). Six readers bypass the cache and read the JSONL directly with `yq ea`: `latest_record_details` (1167), `latest_record_evidence` (1181), `slot_row_snapshot` (1503), `slot_evidence_ref` (1537), `cmd_feedback` (1208), and `cmd_record_show` (2112).

The trap is subshell context. `seam_effective_source` is called as `src="$(seam_effective_source ...)"` in `cmd_info` (4199) and `cmd_summary` (4543), and `slot_snapshot_findings` reads `< <(slot_committed_rows ...)`. A `die` inside `load_ledger` would exit only that subshell and the caller would proceed with an empty result — a second, quieter fail-open. Guards must run in each command's own shell.

Two surprises worth flagging. First, `bin/seams.sh:5191` already exposes `SEAMS_SOURCE_ONLY=1`, and `tests/seams-slot-scenarios.sh:154` (`run_parser`) already uses it to unit-test `plan_slot_table` directly, so AC7's "direct parser-contract coverage" has an established in-repo pattern. Second, `checksums.txt:1` pins the sha256 of `bin/seams.sh` and currently matches the working tree, so any edit to the CLI leaves the shipped checksum stale unless `./install.sh` is re-run per `AGENTS.md`.

## Seam Boundary

- **Smallest slice now**: three commits declared in Planned Commits — the validating parser plus the `seams ledger check` command, then the fail-closed guards on every ledger-backed route, then operator documentation and the regenerated `checksums.txt`.
- **Checklist coverage**: LED-001 in full — the read-only command, the fail-closed reads, the `record` precedence, the hermetic scenarios, and the operator docs.
- **Explicit non-scope**: any repair, truncation, rewrite, or backup of a ledger; a `--json` output mode for `ledger check`; schema v2 or any migration; semantic validation of record ordering, artifact existence, or digest currency, which stays `seams state`'s job; `.seams/<issue>/records/routes.jsonl` and `usage.jsonl`, which are separate files with separate readers; agent prompts under `template/pi/agents/`, which would force a `build/` re-render fan-out and are unnecessary because the guard's own error text names the diagnosis command.
- **Why this is not smaller**: c1 alone would ship a `ledger check` command whose verdict nothing enforces, which is a half-built gate. c2 alone would ship a refusal with no supported way to find the bad row, which is exactly the operator dead end LED-001 exists to prevent. The two commits are separately reviewable and separately verifiable but must land in one PR.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3 covers "resolution logic changes" and "anything that changes what the database looks like after a user action". The records ledger is this system's database, and the resolution logic that turns it into `STAGE` changes its behavior on an entire input class. A malformed ledger that today resolves to `fresh_seam` with `next_action: Carve the next narrow seam` will instead exit 1. That is a behavior change on the surface every coordinator restart consults first.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before implementation, and that approval covers the declared three-slot list. Then report-reviewer approval plus a `/discuss` human approval before the final commit and any publication. Intermediate slots c1 and c2 are local-only work products; nothing is pushed before the report gate.
- **Risk alignment**: the risk matrix concentrates on one failure mode — a false rejection of a legitimate ledger, which would hard-block a live session. That is a single concern, so the seam is not high only because independent work was bundled. Verification is weighted accordingly: the acceptance path for valid ledgers is asserted by byte-comparison against existing goldens, not by inspection.

## Design Decisions

### D1. Where the validation gate lives

- **Options considered**: (a) validate only inside `load_ledger`; (b) validate only inside `seams ledger check` and have each command call the command; (c) validate inside `load_ledger` for cache safety **and** add an explicit main-shell `ledger_require` guard at each public entry point.
- **Approach chosen**: (c).
- **Rationale**: (a) is unsound here. `load_ledger` is reached from command substitutions in `cmd_info:4199` and `cmd_summary:4543` and from a process substitution in `slot_snapshot_findings`, where `exit 1` terminates only the subshell and the caller continues with an empty result — the exact fail-open being fixed, relocated. (b) forks a second `seams` process per read and loses the memoized result. (c) makes the cache incapable of holding a prefix even if a future caller forgets the guard, while the main-shell guard produces the actual non-zero exit. The two layers protect different properties, so neither is redundant.

### D2. Two yq passes instead of one

- **Options considered**: (a) keep the single streaming `yq -p json -o tsv` and inspect its exit status; (b) replace it with one `yq ea` invocation that both validates and projects; (c) an atomic `yq ea` validation pass followed by the unchanged streaming projection pass.
- **Approach chosen**: (c).
- **Rationale**: (a) cannot work, because the streaming writer has already emitted the valid prefix to stdout by the time the exit status is known; discarding the capture after the fact would still leave the prefix reachable to any caller that reads stdout incrementally. (b) is not expressible: `yq ea -o tsv` joins all documents into a single physical row, which I confirmed produces one line where the current code produces one line per record, so it would silently destroy `LEDGER_TSV`'s row structure. (c) preserves the projection byte-for-byte and adds a bounded constant cost. The comment at `bin/seams.sh:1146` protects "one yq parse per invocation instead of one per artifact lookup"; going from one fork to three per invocation keeps that property, because the added cost is per invocation and not per artifact.

### D3. Physical rows are authoritative, documents are corroborating

- **Options considered**: (a) count and validate yq documents only; (b) count physical rows only and validate each row with its own yq call; (c) count physical rows with one awk pass, count documents with the atomic yq pass, and require the two to agree.
- **Approach chosen**: (c).
- **Rationale**: (a) fails AC1 and AC2 outright — a zero-byte ledger yields one `!!null` document, so the reported count would be 1 instead of 0, and blank rows are skipped, so a blank physical row would be invisible. (b) forks yq once per record, which is unacceptable on the happy path of a command the coordinator runs constantly. (c) detects blank rows and multi-object rows through the same count comparison it needs anyway, at one extra awk fork. The awk pass uses `END{print NR}`, not `wc -l`, because an unterminated final row — the signature of a killed process mid-append — is counted by the former and missed by the latter.

### D4. Row localization is a failure-path-only cost

- **Options considered**: (a) report malformed JSON without a row number, since yq's message carries none; (b) parse row-by-row always so every finding has a row number; (c) parse atomically first, and re-parse row-by-row only after the atomic pass has already failed.
- **Approach chosen**: (c).
- **Rationale**: yq's error text is `bad file '<path>': json: object of object unexpected end of JSON input` with no position, so (a) hands an operator a several-thousand-row file and no starting point, which fails the "diagnosis" half of LED-001. (b) pays per-row forks on every healthy invocation. (c) pays them only on a path that is already terminal, where latency does not matter. I verified per-row parsing localizes correctly: `{oops` fails a single-row parse while `{"a":1}` passes.

### D5. Which fields are required, nullable, and optional

- **Options considered**: (a) accept any JSON object, checking only well-formedness; (b) require every field the current writer emits; (c) require the fields both documented writer generations emit, tolerate absent-or-null for the additive nullable fields, tolerate absent for the slot pair, and ignore unknown keys.
- **Approach chosen**: (c), pinned as the field table in Proposed Code Changes.
- **Rationale**: (a) fails AC2, which requires rejecting an unsupported schema version and an incompatible core-field type. (b) rejects every ledger written before `details`, `evidence`, `evidence_digest`, `slot`, and `slot_row` existed — precisely the additive history recorded at `docs/plans/2026-07-20-capability-routing-and-router-cli.md:927` — and would brick live sessions on upgrade, converting a safety feature into an outage. (c) is symmetric: it tolerates older writers by treating additive fields as absent-legal, and tolerates newer writers by ignoring unknown keys, so a v1-compatible reader never rejects a v1-compatible file.
- **Unknowable resolved by rule, not guess**: I have no evidence of any writer that omitted `schema_version`, and both documented generations include it. The decision rule is therefore: `schema_version` absent is a rejection, reported as `row <n>: missing required field 'schema_version'`. If implementation encounters a real ledger row without it, that ledger predates schema v1 and is outside this compatibility contract; the implementer must not silently widen the predicate but must surface it as a finding for the plan reviewer.

### D6. `seams ledger check` exit codes and output stream

- **Options considered**: (a) exit 0 always and let the operator read the text; (b) exit 1 for invalid and reserve 2 for usage errors; (c) exit 1 for invalid, matching `die`.
- **Approach chosen**: (c), with findings on stdout.
- **Rationale**: (a) makes the command unusable in a hook or a script guard. (b) invents a second exit convention in a CLI where `die` at `bin/seams.sh:5` is uniformly exit 1 and no command distinguishes codes; `seams ci-watch` is the only multi-code command and its codes describe CI outcomes, not argument errors. (c) matches `seams matter --check` at `bin/seams.sh:3130-3140`, which prints findings on stdout and `exit 1` on any failing file — the closest existing analogue, since both are read-only pre-flight linters. Guards on other commands print to stderr instead, matching `slot_record_reject` at `bin/seams.sh:2237`, because those commands' stdout is a data surface an agent parses.

### D7. Test placement

- **Options considered**: (a) extend `tests/seams-record-scenarios.sh`; (b) a new `tests/seams-ledger-scenarios.sh`; (c) extract the parser into `lib/` and unit-test it by sourcing that file.
- **Approach chosen**: (b), with direct parser coverage via `SEAMS_SOURCE_ONLY=1`.
- **Rationale**: (a) risks touching the 1305-line suite AC6 requires to pass unchanged; a separate file makes "unchanged" a mechanical fact rather than a review judgement. `tests/run-all-scenarios.sh:6` globs `tests/seams-*-scenarios.sh`, so a new suite is discovered with no harness edit. (c) is disqualified by shipping, not taste: `bin/gen-manifest.sh` emits `bin/seams.sh`, `install.sh`, `build.sh`, `VERSION`, `router/**`, `template/**`, and `build/**` — `lib/**` is never emitted, so a sourced parser under `lib/` would be missing from every curl install and the installed CLI would fail at startup. The `SEAMS_SOURCE_ONLY` hook at `bin/seams.sh:5191`, already used by `run_parser` in `tests/seams-slot-scenarios.sh:154`, gives direct function-level coverage with no packaging change.

### D8. What stays fail-open

- **Options considered**: (a) guard every command that can reach the ledger; (b) guard only the surfaces named in the acceptance criteria; (c) guard every surface that derives a lifecycle or audit conclusion, and deliberately leave the rest working.
- **Approach chosen**: (c).
- **Rationale**: `seams diff <sha>` on the non-numeric branch at `bin/seams.sh:4348` is `git show` and touches no ledger; blocking it would remove a tool the operator needs while diagnosing. `seams cleanup` archives `.seams/` bytes before deleting and reads `done` from `seams.toml`, never the ledger, so guarding it would destroy the only recovery path for a corrupt ledger. `seams verify`, `seams evidence`, `seams ask`, `seams usage`, and `seams matter` were checked and read no records ledger. The kickoff preload in `run` already wraps `run_state` and `cmd_progress` in `$( ... || true )` and substitutes `(unavailable)`, so a guarded failure degrades to a visible placeholder rather than a fabricated stage; that is the correct behavior and needs no change.

## Proposed Code Changes

### `bin/seams.sh` — new ledger parser (advances LED-001)

Insert after `records_ledger` (`bin/seams.sh:1112`), inside the existing `── Durable records ledger ──` block.

```
ledger_scan <ledger_path>
  # sets LEDGER_COUNT   physical record count (awk END{print NR}; 0 when missing/zero-byte)
  # sets LEDGER_FINDINGS newline-joined diagnostics, empty when valid
  # returns 0 valid, 1 invalid. Never writes, never mkdir, never mutates the file.

ledger_status <root>
  # memoized on LEDGER_CHECKED_FOR; sets LEDGER_STATUS to ok|invalid plus the globals above

ledger_require <root> <surface>
  # main-shell guard: on invalid, prints the findings block to stderr and exits 1
```

Validation contract for schema v1. A ledger is valid when the file is absent, is zero bytes, or satisfies every rule below.

| Rule | Requirement | Diagnostic |
| --- | --- | --- |
| Row shape | No blank or whitespace-only physical row | `row <n>: blank physical row` |
| Row/document parity | Document count equals physical row count | `row <n>: row is not a single JSON object` |
| Well-formedness | The whole file parses as JSON documents | `row <n>: malformed JSON` |
| Document type | Every document's tag is `!!map` | `row <n>: record is not a JSON object` |
| Version | `schema_version` present, tag `!!int`, value `1` | `row <n>: unsupported schema_version <v> (this CLI reads schema v1)` |
| Core identity | `artifact`, `record`, `outcome`, `source` present, string, non-empty | `row <n>: missing required field '<name>'` |
| Core metadata | `issue`, `digest`, `role`, `recorded_at` present and string; empty string allowed | `row <n>: field '<name>' has incompatible type <tag>` |
| Additive nullable | `target`, `sha`, `details`, `evidence`, `evidence_digest` absent, null, or string | `row <n>: field '<name>' has incompatible type <tag>` |
| Optional slot | `slot`, `slot_row` absent or string | `row <n>: field '<name>' has incompatible type <tag>` |
| Unknown keys | Accepted, never a finding | — |

`digest`, `issue`, `role`, and `recorded_at` are type-checked but may be empty, because they are display and audit fields; `artifact`, `record`, `outcome`, and `source` must be non-empty because `artifact_lifecycle` (`bin/seams.sh:1288`) keys its reduction on them and an empty value there would produce a wrong stage rather than no stage. Findings are emitted in ascending row order and capped at 20, followed by `… <n> more finding(s)` — an uncapped list would flood an agent's context on a large damaged file.

### `bin/seams.sh` — cache hardening (advances LED-001, AC3)

- `load_ledger` (1150): call `ledger_status "$root"` before building `LEDGER_TSV`. When the status is `invalid`, leave `LEDGER_TSV` empty and return 1 without running the projection. The streaming `yq -p json -o tsv` line and its expression are otherwise untouched, so valid-ledger TSV bytes are unchanged by construction.
- `ledger_invalidate` (1161): also clear `LEDGER_CHECKED_FOR`, `LEDGER_STATUS`, `LEDGER_COUNT`, and `LEDGER_FINDINGS`. Without this, the post-append `artifact_stage` call at `bin/seams.sh:2508` would reuse a pre-append verdict.
- Zero-byte behavior change, deliberate and invisible: today a zero-byte ledger makes yq emit one all-`-` TSV row, which never matches any artifact. After this change `LEDGER_TSV` is empty in that case. No caller output changes, because every consumer guards on `[[ -n "$LEDGER_TSV" ]]` or on an artifact match.

### `bin/seams.sh` — `seams ledger check` command (advances LED-001, AC1)

New `cmd_ledger` placed next to `cmd_record_show` (2112). Argument contract: exactly one subcommand, `check`; `--agent <type>` accepted and ignored as everywhere else; `-h|--help` prints usage. Any other subcommand dies with `usage: seams ledger check`. No `--fix`, `--repair`, or `--truncate` flag is defined, so no repair verb can be reached by an agent guessing flags. When `records_ledger` returns empty, die with `no issue configured; run 'seams setup' first`, matching `record_append:2096`.

Output on a valid ledger, exit 0:

```
# Ledger check — .seams/<issue>/records/ledger.jsonl

records: <n>
status: ok
```

Output on an invalid ledger, exit 1: the same first three lines, then `status: invalid`, then the findings indented two spaces, then `Restore the ledger bytes; this command never rewrites them.`

A missing or zero-byte ledger prints `records: 0` and `status: ok`. The command must not create `.seams/<issue>/records/`; `records_ledger` only composes a path and `cmd_ledger` must not `mkdir`.

Dispatch and help wiring, all four sites required:

- `bin/seams.sh:5228` — add `ledger` to the quiet-banner case list, so stdout stays clean for scripted use.
- The dispatch `case` at 5230-5261 — add `ledger) shift; cmd_ledger "$@" ;;` before the `*) route_entry "$@"` arm. This arm is load-bearing: without it, `seams ledger check` falls through `route_entry:5168` to `intake_spike`, which provisions a session. A missing dispatch arm is not a "command not found", it is an unwanted mutation.
- `usage()` (270) — add `  ledger    check the records ledger is valid schema-v1 JSONL (read-only)` after the `feedback` line.
- `usage_full()` (304) — add the corresponding prose entry describing diagnosis-only scope.

### `bin/seams.sh` — fail-closed guards (advances LED-001, AC4 and AC5)

Each guard is `ledger_require "$root" <surface>` in the named function's own shell, at the anchor given.

| Surface | Function | Anchor |
| --- | --- | --- |
| `state`, `state --expect` | `run_state` (3709) | immediately before `artifact_stage "$root" "${plan_abs#"$root"/}"` (3774) |
| `progress` | `cmd_progress` (3981) | immediately before `load_ledger "$root"; digest_preload "$dir"` (3994) |
| `info` | `cmd_info` (4183) | after the artifact-folder `die` (4195), before `seam_effective_source` (4199) |
| `diff <seam_id>` | `cmd_diff` (4311) | inside the numeric branch, after the artifact-folder `die` (4317), before `artifact_commit_sha` (4322) |
| `summary` | `cmd_summary` (4537) | after the artifact-folder `die` (4540), before `seam_effective_source` (4544) |
| `record --show` | `cmd_record_show` (2112) | after `rel=` is resolved, before the `yq ea` read (2119) |
| `feedback` | `cmd_feedback` (1208) | after `rel=` is resolved (1220), before the `lf` existence branch (1222) |
| `record` | `cmd_record` (2164) | immediately after `rel="${file#"$canonical_root"/}"` (2213), before the spike-first gate (2215) |
| `route` | `cmd_route` (3217) | after `root="$(project_root)"` (3236), before the ledger read at 3308 |
| `set done true` | `cmd_set` (4367) | in the `done)` branch, before `all_non_superseded_seams_complete` (4389) |

`run_state`'s guard sits inside the final `else` branch on purpose. `stage: setup`, `stage: finished`, `master_plan_unrecorded`, `master_plan_selection`, and `master_plan_invalid` are all derived from `seams.toml` and front matter, never from the ledger, so they remain honest and available while the ledger is broken. Every ledger-derived path in `run_state` flows through the `artifact_stage` call at 3774, including the seam-focus block at 3812-3820 and the `--expect` assertion at 3888, so one guard covers AC4's `--expect` requirement.

`cmd_record`'s guard placement is the AC5 contract. Everything before line 2213 is argument and placement validation — unknown option, `--show` exclusivity, missing artifact/outcome/source, `--target` enum, session-done, symlink and containment checks, `validate_record_artifact` — and all of it keeps its current precedence and messages. The guard is the first ledger-derived step, ahead of the spike-first gate at 2215 which itself calls `artifact_stage`. `--details -` reads stdin at 2470, after legality resolution, so the guard exits before any byte is consumed; the existing comment at 2465-2467 already states validate-first-stream-second, and this preserves it. No `--outcome` value bypasses the guard, including `superseded`: corruption must not be convertible into a lifecycle record, so the only exit is restoring the ledger bytes.

Guard output on stderr:

```
[seams] ERROR: the records ledger is not valid schema-v1 JSONL; refusing to derive lifecycle state from it:
  row 6: malformed JSON
ledger: .seams/<issue>/records/ledger.jsonl
Diagnose with: seams ledger check   (read-only; it never rewrites the ledger)
```

The final line is why no agent-prompt change is needed: every blocked agent is told the exact recovery command at the moment it is blocked.

### `docs/running-a-session.md` (advances LED-001, AC7)

Extend `## Restart-Safe, Evidence-Backed Records` (line 73) with `seams ledger check` and the recovery boundary: the ledger is append-only and the CLI never repairs it; the sanctioned recoveries are restoring the exact bytes from a backup or from `~/.seams/archive/<repo>/<issue>-<timestamp>/` left by a prior `seams cleanup`, or a human deleting a single trailing partial row written by a killed process. State that no `seams` command will do that deletion.

### `docs/seams-in-practice.md` (advances LED-001, AC7)

One sentence appended to the ledger paragraph at line 213: a ledger that is not valid schema-v1 JSONL blocks every lifecycle read and every new record until it is restored, and `seams ledger check` names the offending row.

### `CHANGELOG.md` and `checksums.txt`

Add an `### Added` entry under `## [Unreleased]` for the fail-closed ledger and the new command. Run `./install.sh` per `AGENTS.md` so `checksums.txt:1` matches the new `bin/seams.sh` bytes. `manifest.txt` must come back byte-identical, because this seam ships no new file under `template/`, `build/`, or `router/`; a `manifest.txt` diff means an unintended shipped file and must be investigated before the commit. `git status --porcelain build/` must be empty after the run, since no `template/` source changed.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Ledger parser, cache hardening, and the read-only `seams ledger check` command with dispatch and help wiring | `bin/seams.sh` (`ledger_scan`, `ledger_status`, `ledger_require`, `load_ledger`, `ledger_invalidate`, `cmd_ledger`, `usage`, `usage_full`, dispatch case), `tests/seams-ledger-scenarios.sh` | `bash tests/seams-ledger-scenarios.sh` |
| c2 | Fail-closed guards on all ten ledger-backed routes plus their hermetic scenarios | `bin/seams.sh` (`run_state`, `cmd_progress`, `cmd_info`, `cmd_diff`, `cmd_summary`, `cmd_record`, `cmd_record_show`, `cmd_feedback`, `cmd_route`, `cmd_set`), `tests/seams-ledger-scenarios.sh` | `bash tests/seams-ledger-scenarios.sh && bash tests/seams-record-scenarios.sh && bash tests/seams-slot-scenarios.sh` |
| c3 | Operator documentation, changelog entry, and regenerated shipped checksums | `docs/running-a-session.md`, `docs/seams-in-practice.md`, `CHANGELOG.md`, `checksums.txt` | `bash tests/run-all-scenarios.sh` |

## Production Deploy Safety

No service deploys. The shipped artifact is the CLI, installed by `install.sh` from `manifest.txt` and verified against `checksums.txt`. The safety requirement per **Branching Strategy** is that the branch is cut fresh from `origin/main` and the PR targets `main`, and that `checksums.txt` is regenerated in the same commit series as the `bin/seams.sh` change. A stale `checksums.txt` fails remote installs at download verification, so c3 is not optional cleanup — it is the deploy-safety commit. `VERSION` is not bumped here; releases are a separate one-commit ritual per `AGENTS.md`.

## Test Plan

New suite `tests/seams-ledger-scenarios.sh`, auto-discovered by `tests/run-all-scenarios.sh:6`. It needs its own minimal `make_repo` because `tests/seams-record-scenarios.sh` executes its scenarios at file scope and cannot be sourced; duplicating the helper is the cost of leaving that suite untouched for AC6.

Direct parser-contract scenarios, using the `SEAMS_SOURCE_ONLY=1` subshell pattern from `tests/seams-slot-scenarios.sh:154` to call `ledger_scan` on crafted files with no CLI in the loop:

- `scenario_parser_accepts_initial_state` — absent file and zero-byte file each return 0 with `LEDGER_COUNT=0` and empty findings.
- `scenario_parser_accepts_historical_writers` — a row carrying only the eleven fields documented at `docs/plans/2026-07-20-capability-routing-and-router-cli.md:927`, a current full row, a slot row with `slot` and `slot_row`, and a row with an unknown extra key all validate together.
- `scenario_parser_rejects_matrix` — one crafted file per rule: blank row, whitespace-only row, two objects on one row, `[1,2]` row, bare `5` row, truncated final row, truncated first row, `schema_version: 2`, `schema_version: "1"`, absent `schema_version`, absent `outcome`, `artifact` as a number, `target` as an object. Each returns 1 with the exact diagnostic string and the correct row number.
- `scenario_parser_counts_unterminated_final_row` — a file whose last row lacks a newline reports the row in `LEDGER_COUNT` and validates.
- `scenario_parser_caps_findings` — a file with 30 blank rows emits 20 findings plus the `… 10 more finding(s)` line.

Command scenarios:

- `scenario_ledger_check_initial_state` — exit 0 and `records: 0` with no records directory; `.seams/<issue>/records/` is still absent afterward.
- `scenario_ledger_check_counts_valid` — after a full record sequence, `records:` equals `awk 'END{print NR}'` on the ledger, exit 0, and the file's sha256 is unchanged across the run.
- `scenario_ledger_check_diagnoses_and_never_repairs` — for each rejection fixture, exit 1, the finding names the row, and the ledger sha256 is byte-identical afterward; `seams ledger repair` and `seams ledger check --fix` both exit non-zero.
- `scenario_ledger_check_requires_setup` — no configured issue exits non-zero with the setup message.

Fail-closed scenarios, all against a ledger of three valid records followed by one malformed row:

- `scenario_reads_fail_closed` — `state`, `state --expect <stage>`, `progress`, `info 0001`, `diff 0001`, `summary 0001`, `record --show <plan>`, and `feedback <plan>` each exit non-zero, print the guard text on stderr, and print none of `stage:`, `## Shipped`, `# Record audit`, or `## Round 1` on stdout.
- `scenario_no_valid_prefix_leaks` — none of those surfaces prints the commit SHA recorded in the three valid rows, and none prints `records: 3`.
- `scenario_diff_by_ref_still_works` — `seams diff <sha>` succeeds against the same broken ledger, proving the guard is scoped to the numeric branch.
- `scenario_record_precedence_preserved` — with the broken ledger, `record --outcome approved` with an unknown option, with a missing `--source`, and with `--target everything` each fail with their existing messages and not the ledger message; a well-formed invocation then fails with the ledger message; the ledger sha256 is unchanged and no record was appended.
- `scenario_record_does_not_consume_stdin` — `printf 'MARKER\n' | { seams record <plan> --outcome changes_requested --target report --source agent-session:x --details -; cat; }` exits non-zero and the trailing `cat` still prints `MARKER`.
- `scenario_corruption_is_not_recordable` — `record --outcome superseded --source agent-session:x` is refused with the ledger message.
- `scenario_set_done_fails_closed` — `seams set done true` refuses with the ledger message, and `seams.toml` still has no `done` key.

Regression evidence for AC6: `bash tests/seams-slot-scenarios.sh` run **without** `READ_SURFACES_REGEN`, which byte-compares `state`, `progress`, `info`, and `record --show` for both the legacy and one-slot shapes against `tests/expected/read-surfaces-*.txt` at the staged and shipped checkpoints. Those eleven expected files must appear in no commit's diff; a diff there means the goldens were regenerated instead of satisfied.

Verification commands, per **Verification Policy**, smallest loop first:

```
bash tests/seams-ledger-scenarios.sh
bash tests/seams-record-scenarios.sh
bash tests/seams-slot-scenarios.sh
bash tests/run-all-scenarios.sh
git diff --cached --check
```

`bash tests/run-all-scenarios.sh` is the extended pass whose run-id feeds the `verified` record. Slow-path verification beyond it is not recommended: this repo has no bugatti harness and no cargo workspace, and the scenario suites are the only end-to-end surface.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| The field predicate is stricter than some historical writer, e.g. a row missing `schema_version` | A live session with a legitimate ledger is hard-blocked and cannot record or read state, converting a safety feature into an outage | Agent must confirm with user | Addressed — predicate derived from both documented writer generations (D5); any real counterexample is a finding, never a silent widening |
| A guard is placed inside a command substitution or process substitution | `die` exits only the subshell and the caller proceeds with an empty result, reproducing the fail-open one layer down | Agent must check instructions | Addressed — anchors in Proposed Code Changes are all main-shell, ahead of `seam_effective_source` and `slot_committed_rows` call sites |
| The dispatch arm for `ledger` is omitted or added after `*)` | `seams ledger check` falls through to `intake_spike` and provisions a session instead of diagnosing | Agent may decide | Addressed — arm ordering pinned; `scenario_ledger_check_initial_state` asserts no session artifacts appear |
| The projection is switched to `yq ea` for atomicity | `LEDGER_TSV` collapses to one physical row and every lifecycle derivation silently breaks | Agent must check instructions | Addressed — D2 forbids it and records the measured flattening |
| `checksums.txt` is not regenerated after the `bin/seams.sh` edit | Remote curl installs fail download verification at the shipped checksum | Agent may decide | Addressed — c3 scope, with `manifest.txt` required to stay byte-identical |
| Read-surface goldens are regenerated to make a suite pass | AC6's byte-identical guarantee is asserted away instead of verified | Agent must confirm with user | Addressed — `READ_SURFACES_REGEN` must stay unset and `tests/expected/` must not appear in any diff |
| Three yq/awk forks per invocation regress `seams state` latency on a large ledger | The coordinator's most frequent command slows down | Agent may decide | Addressed — cost is per invocation, not per artifact, preserving the property documented at `bin/seams.sh:1146` |
