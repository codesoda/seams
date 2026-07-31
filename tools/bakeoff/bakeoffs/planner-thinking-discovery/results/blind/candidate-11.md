---
artifact: seam_plan
issue: SEAMS-LEDGER-001
seam_id: "0001"
title: "Fail closed on an invalid lifecycle ledger"
tier: 3
tier_rationale: "Tier 3 because it changes what every lifecycle read concludes from stored data — a ledger that today reduces to a fresh seam will refuse instead — per **Approval Tiers** 'Behavior / Schema Change'."
commit_slots: 3
checklist_ids: ["LED-001"]
branch: "feat/seams-ledger-001-ledger-fail-closed"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main; no branch or PR exists yet."
plan_doc: docs/plans/2026-08-01-ledger-integrity.md
description: "The records ledger is parsed with `yq ... 2>/dev/null || true` at every read site, so a corrupt or truncated `ledger.jsonl` silently yields zero records and every lifecycle surface reports a fresh, unreviewed, uncommitted seam. This seam introduces a validating schema-v1 parser, routes every ledger-backed read and the one mutating record path through it, and adds `seams ledger check` so an operator can diagnose the file without the CLI trying to repair it."
summary: "Introduce a validating schema-v1 JSONL ledger parser, make every ledger-backed read and `seams record` refuse an invalid ledger, and add the read-only `seams ledger check` diagnostic."
key_points:
  - "One parser, `ledger_scan`, is the sole ledger reader; `load_ledger` and the new `ledger_guard` are its only callers."
  - "Parsing is all-or-nothing: `LEDGER_TSV` is assigned only after every physical row validates, so no valid prefix can be cached."
  - "`tests/expected/read-surfaces-*.txt` must pass unregenerated; `READ_SURFACES_REGEN` must not be set at any point in this seam."
depends_on: []
expected_files:
  - bin/seams.sh
  - tests/seams-ledger-scenarios.sh
  - docs/running-a-session.md
  - CHANGELOG.md
  - checksums.txt
risk_flags: ["fail_closed_gate", "read_surface_bytes", "cli_dispatch"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Fail closed on an invalid lifecycle ledger

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

SEAMS keeps its workflow truth — reviewer verdicts, human approvals, commits,
handoffs — in one append-only file per session. Today, if that file is
truncated or hand-edited into invalid JSON, every SEAMS command quietly treats
it as empty and reports the work as never planned, never reviewed, never
committed. This seam makes the tool stop and say so instead, and adds a
read-only command that tells an operator exactly which line is wrong. After it
ships, a session with a healthy file behaves exactly as before; a session with
a damaged file refuses to move until a human restores the file.

Tier 3 driver: the reduction of stored lifecycle state changes. A damaged
`.seams/<issue>/records/ledger.jsonl` currently reduces to `stage: fresh_seam`
with zero records and today permits new records to be appended on top of it;
after this seam the same file produces exit 1 and no derived stage at all. The
Proposed Code Changes entry carrying that change is `bin/seams.sh` →
`ledger_scan` plus its `ledger_guard` call sites. Blast radius: the exit code
and stderr of `seams state`, `progress`, `info`, `diff <seam_id>`, `summary`,
`record`, `record --show`, `feedback`, `matter --check`, and `route` when the
ledger is invalid. No stored data changes; the ledger file is never written,
rewritten, or truncated by this seam. Out of scope: `routes.jsonl`,
`usage.jsonl`, `commands.jsonl`, `ask.jsonl`, and evidence captures.

## Discovery Summary

Every ledger read already funnels through two shapes, and both fail open.
`load_ledger` (`bin/seams.sh:1150-1160`) builds `LEDGER_TSV` with
`yq -p json -o tsv ... 2>/dev/null || true`; the five direct readers
(`latest_record_details:1167`, `latest_record_evidence:1181`,
`cmd_feedback:1224`, `slot_row_snapshot:1503`, `slot_evidence_ref:1537`,
`cmd_record_show:2119`) each use `yq ea ... 2>/dev/null || true` or
`|| printf '[]'`. A parse failure therefore becomes "no records" at every
surface, and `artifact_lifecycle` (`bin/seams.sh:1288`) reduces no records to
`LC_REVIEW=""`, `LC_COMMIT_SHA=""`, `LC_HANDOFF=""` — an unreviewed, uncommitted
seam.

`yq` v4.53.2 behavior on JSONL, confirmed against this checkout's binary,
determines the whole design. A blank physical row is silently skipped and
produces no document, so document count alone cannot see it. A non-object
document such as a bare JSON string does not error: `.artifact // "-"` returns
`"-"`, which materializes a phantom all-`-` record row. Malformed JSON aborts
the run with exit 1 **after** emitting every document that preceded it, so the
current `|| true` discards a real error while a prefix has already reached
stdout.

There is exactly one ledger writer: `record_append` (`bin/seams.sh:2093-2104`).
It emits `schema_version:1` plus `issue`, `artifact`, `digest`, `record`,
`role`, `outcome`, `source`, `recorded_at` as non-null strings; `target`,
`sha`, `details`, `evidence`, `evidence_digest` as string-or-null; and adds
`slot` and `slot_row` only when `--slot` was given. That is the additive
historical writer contract this seam must accept.

`seams ledger check` cannot simply be added as a `cmd_*` function. The
dispatcher's terminal arm is `*) route_entry "$@"` (`bin/seams.sh:5261`), and
`route_entry` sends non-URL text to `intake_spike`. Without a dedicated
`ledger)` arm, `seams ledger check` today prompts to create a spike session
named `ledger-check` and writes a master-plan stub.

`bin/seams.sh` is manifest entry 1 (`manifest.txt:1`) and its digest is
`checksums.txt:1`. `manifest.txt` is generated by `bin/gen-manifest.sh`, which
emits `bin/seams.sh`, `install.sh`, `build.sh`, `VERSION`, `router/**`,
`template/**`, and `build/**` — neither `tests/` nor `docs/` appears. Editing
only `bin/seams.sh`, `tests/`, `docs/`, and `CHANGELOG.md` therefore leaves
`manifest.txt` byte-identical and changes exactly one line of `checksums.txt`.

`bin/seams.sh:5191` already supports `SEAMS_SOURCE_ONLY=1`, which sources the
function library without dispatching. `tests/seams-slot-scenarios.sh:154-162`
already uses it to unit-test `plan_slot_table` directly. Direct parser-contract
coverage needs no new hook.

## Seam Boundary

- **Smallest slice now**: add `ledger_scan` and `ledger_guard` to
  `bin/seams.sh`, reroute `load_ledger` through `ledger_scan`, call
  `ledger_guard` at the ten entry points listed in Proposed Code Changes, add
  the `ledger` dispatch arm and `cmd_ledger`, add
  `tests/seams-ledger-scenarios.sh`, and update `docs/running-a-session.md`
  plus `CHANGELOG.md`. Sequenced as the three commit slots below.
- **Checklist coverage**: LED-001 in full. All seven acceptance criteria are
  discharged here; nothing in LED-001 is left for a later seam.
- **Explicit non-scope**: `routes.jsonl` and `usage.jsonl` share the
  `records/` directory and have their own path helpers (`routes_ledger:3185`,
  `usage_ledger:3412`); neither is validated here. `seams verify` reads no
  ledger — confirmed by grep across `cmd_verify:2750-2860` — and is untouched.
  No repair, migration, rewrite, or quarantine lane. No `template/shared/`
  edit, so no `build/` regeneration.
- **Why this is not smaller**: the parser without the guard call sites changes
  nothing observable and cannot be reviewed against LED-001's fail-closed
  claim. The guard call sites without the parser do not compile as a coherent
  contract. The command without either has nothing to report. Slots c1 and c2
  split the reviewable work while keeping each independently verifiable; they
  cannot be separate seams because a half-guarded CLI is a worse fail-open
  surface than the current uniform one.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** Tier 3, "Behavior / Schema Change" —
  "resolution logic changes" and "anything that changes what the database looks
  like after a user action". The lifecycle reducer is this system's resolution
  logic, and the records ledger is its database. The observable change is the
  interpretation of stored state, not the storage format.
- **Gate impact**: reviewer approval plus a completed `/discuss` human plan
  approval before implementation begins, and that approval covers the declared
  three-slot list per **Approval Tiers** Tier 3 plan gate. After
  implementation: report-reviewer approval plus a second `/discuss` human
  approval before the final commit and any publication. Intermediate slot
  commits c1 and c2 are local-only work products; nothing is pushed before the
  report gate. Each of c1 and c2 carries its own `seams verify --seam 0001
  --slot c<k>` run-id as required `--evidence` on its `committed` record.
- **Risk alignment**: the risk matrix concentrates on two scenarios — a
  false rejection of a legitimate historical ledger, and a byte-level drift in
  existing read-surface output. Both are single-concern risks of the same
  change, so the seam is not high only because independent concerns were
  bundled.

## Design Decisions

### One validating parser versus per-site validation

**Options considered.** (a) Validate inside each of the seven `yq` invocations
that read the ledger. (b) A single `ledger_scan` that both validates and
produces the projection, with every other reader consuming its result. (c) A
separate validator called alongside the existing readers.

**Approach chosen.** (b).

**Rationale.** Option (a) multiplies the contract across seven sites with
different `yq` expressions and different failure modes, and three of them
(`slot_row_snapshot`, `slot_evidence_ref`, `latest_record_details`) run inside
`$(...)`, where `die` exits only the subshell and `local x="$(f)"` masks the
status. Option (c) doubles the parse cost and permits the two paths to
disagree about what is valid. Option (b) preserves the documented one-yq-parse
-per-invocation property at `bin/seams.sh:1143-1148` and keeps a single place
where the schema is defined.

### Validation decided in bash from raw predicate columns, not inside the yq expression

**Options considered.** (a) Have `yq` emit a human-readable verdict string per
document. (b) Have `yq` emit raw predicate columns and decide in bash.

**Approach chosen.** (b).

**Rationale.** Measured against this checkout's `yq` v4.53.2, `select` used as
a filter inside an array-collect expression does not filter — every branch of
`[ (select(tag != "!!map") | "not-object") // "ok" ]` emitted `"not-object"`
for valid map documents. `if/elif/else` is not in the grammar; it fails with
`lexer: invalid input text`. Raw predicate columns evaluated correctly on all
six probe cases. Deciding in bash also keeps the diagnostic strings out of the
query, where the test suite can assert them as literals.

### Guard by explicit call at entry points, not by making `load_ledger` fatal

**Options considered.** (a) `load_ledger` calls `die` on an invalid ledger.
(b) `load_ledger` records the diagnostic and stays non-fatal; a separate
`ledger_guard` dies, called once per entry point from the main shell.

**Approach chosen.** (b).

**Rationale.** `load_ledger` is called from inside command substitutions —
`slot_committed_rows:1513` is consumed as `$(slot_committed_rows ...)` at
`bin/seams.sh:2248`, `3094`, and `4239`, and `artifact_record_rows:1253` runs
inside the `< <(...)` of `artifact_lifecycle:1345`. A `die` there exits a
subshell and the caller continues with an empty result, which is precisely the
fail-open being fixed. Making the guard an explicit main-shell call at each
entry point makes the refusal reachable and reviewable.

### Reject a blank physical row before inferring the malformed-JSON row number

**Options considered.** (a) Report whichever defect has the lower physical row
number. (b) Scan for blank rows first and report the lowest blank row, then run
`yq`.

**Approach chosen.** (b).

**Rationale.** `yq`'s parse error carries no line number — the observed text is
`Error: bad file '<f>': json: object of object unexpected end of JSON input`.
The failing row is *inferred* as one past the count of rows already emitted on
stdout, which is only sound once blank rows are known absent, because `yq`
silently skips them. A blank row's number is directly attributable; an
inferred number is not. Both defects produce the same exit code and the same
refusal, so no behavior depends on which is named first.

### Guard `matter --check` and `route`, leave plain `matter` and `verify` unguarded

**Options considered.** (a) Guard only the eight surfaces named in LED-001.
(b) Also guard `seams matter --check` and `seams route`. (c) Guard every
command.

**Approach chosen.** (b).

**Rationale.** `matter_check_file` reads the ledger at `bin/seams.sh:3092-3101`
to compare recorded `slot_row` snapshots against the current Planned Commits
table; an empty parse skips that entire block and the lint prints `ok`. That is
a fail-open audit conclusion, so LED-001's rule applies even though the command
is not named. `cmd_route:3309` derives attempt counts and prior
`changes_requested` outcomes from the ledger and writes them into a routing
record, so an empty parse fabricates "attempt 1, no priors". Option (c)
overreaches: plain `seams matter <file>` is pure front-matter I/O with no
ledger read, and it is the surface an operator needs while diagnosing a broken
session. `cmd_verify` reads no ledger at all.

### `seams ledger check` dies without a configured issue; `ledger_guard` does not

**Options considered.** (a) Both treat an unresolvable ledger path as
valid-empty. (b) `ledger_guard` treats it as valid-empty; `cmd_ledger` dies.

**Approach chosen.** (b).

**Rationale.** `run_state` must keep working before setup — it reports
`phase: bootstrap_incomplete`, `stage: setup` at `bin/seams.sh:3743-3744`, and
that path must not become an error. `seams ledger check` is invoked
deliberately against a session, so an unresolvable path means the operator is
in the wrong directory and deserves the same message `record_append:2097`
already gives.

## Proposed Code Changes

### `bin/seams.sh` — the parser

Insert `ledger_scan` immediately before the `LEDGER_TSV="" LEDGER_LOADED_FOR=""`
declaration at `bin/seams.sh:1149`. Advances LED-001, acceptance criteria 2 and
3.

```
ledger_scan <ledger-path>          # always returns 0
  sets LS_ERROR   ""  when valid; otherwise one single-line diagnostic
  sets LS_COUNT   physical row count when valid; "" when invalid
  sets LS_TSV     8-column projection when valid; "" when invalid
```

`LS_TSV` rows are exactly today's `load_ledger` projection, unchanged:

```
artifact<TAB>record<TAB>outcome<TAB>target<TAB>digest<TAB>sha<TAB>source<TAB>slot
```

Ordered contract:

1. Path empty, file absent, or file size zero ⇒ `LS_ERROR=""`, `LS_COUNT=0`,
   `LS_TSV=""`. This is valid initial state.
2. One `awk` pass yields the physical row count and the lowest 1-based row
   matching `^[[:space:]]*$`. A final row without a trailing newline counts as a
   physical row, because its JSON is complete and `yq` parses it. A blank row
   found ⇒ reject.
3. One `yq -p json -o tsv` pass emits twelve columns per document:

```
1 tag                 the document's yq tag, e.g. !!map or !!str
2 sv_ok               true when .schema_version == 1
3 core_bad            comma-joined names of required keys that are absent
                      or not !!str, from: issue artifact digest record role
                      outcome source recorded_at
4 opt_bad             comma-joined names of keys present with a tag that is
                      neither !!str nor !!null, from: target sha details
                      evidence evidence_digest slot slot_row
5-12                  the 8 projection columns above
```

   Non-zero exit ⇒ reject, naming row `emitted + 1`. The emitted stdout is
   discarded, never assigned to `LS_TSV`.
4. Emitted document count unequal to physical row count ⇒ reject. Unreachable
   after steps 2 and 3; kept as the defense that no document is silently
   dropped.
5. Rows are scanned in physical order and the first offending row wins, with
   this precedence inside a row: `tag != "!!map"`, then `sv_ok != true`, then
   non-empty `core_bad`, then non-empty `opt_bad`.
6. `LS_TSV` and `LS_COUNT` are assigned only after step 5 finds nothing. This
   assignment order is the invariant that satisfies acceptance criterion 3.

Diagnostic strings, asserted verbatim by the suite:

```
row <n>: blank physical row
row <n>: malformed JSON
row <n>: value is not a JSON object
row <n>: unsupported or missing schema_version (schema v1 required)
row <n>: core field(s) missing or not a string: <names>
row <n>: field(s) not a string or null: <names>
physical row count <p> does not match <e> parsed records
```

Fork budget: at most one `awk` and one `yq` invocation per CLI run. Step 5 is a
pure-bash scan. This preserves the property documented at
`bin/seams.sh:1143-1148`.

`yq` operator floor: this repository pins no minimum `yq` version and only
checks presence at `bin/seams.sh:816`. Decision rule, not a guess — the query
may use `tag`, `keys`, `to_entries`, `map`, `select`, `test`, `join`, `with`,
`//`, and an `as $x` binding, all exercised against v4.53.2 during discovery.
If the array-subtract operator proves unavailable on the implementer's
baseline, compute absent required keys by intersecting `to_entries | map(.key)`
in the bash scan of step 5 rather than in the query. Do not raise the effective
`yq` floor without recording it as a plan change.

### `bin/seams.sh` — `load_ledger`, `ledger_invalidate`, `ledger_guard`

Rewrite `load_ledger` (`bin/seams.sh:1150-1160`) to keep its
`LEDGER_LOADED_FOR` memoization and delegate to `ledger_scan`, assigning
`LEDGER_TSV="$LS_TSV"`, `LEDGER_COUNT="$LS_COUNT"`, `LEDGER_ERROR="$LS_ERROR"`.
It must never call `die`. Declare `LEDGER_COUNT="" LEDGER_ERROR=""` alongside
line 1149.

Extend `ledger_invalidate` (`bin/seams.sh:1161`) to clear `LEDGER_COUNT`,
`LEDGER_ERROR`, and the `LS_*` globals in addition to what it already clears.
`record_append:2103` calls it after every append; a stale `LEDGER_ERROR` would
outlive the append that fixed nothing.

Add `ledger_guard <root>` beside them:

```
ledger_guard <root>   # main shell only — never inside $( ) or < ( )
  load_ledger "$root"
  [[ -z "$LEDGER_ERROR" ]] || die <message>
```

Message, exactly:

```
records ledger is not compatible schema-v1 JSONL: <root-relative ledger path>
  <LEDGER_ERROR>
lifecycle state, audits, and new records are refused until the ledger parses. Diagnose with 'seams ledger check'. Restore the file from git history or from ~/.seams/archive/<repo>/<issue>-<timestamp>/.seams/<issue>/records/ledger.jsonl. SEAMS never repairs a ledger.
```

The main-shell-only restriction is a hard invariant, not a style preference:
`die` inside a command substitution exits the subshell and returns control to
the caller, reproducing the fail-open. Advances LED-001, acceptance criterion 4.

### `bin/seams.sh` — guard call sites

Each call goes after `root="$(project_root)"` and any `cd "$root"`, and before
the first ledger-derived value or any stdout. Advances LED-001, acceptance
criteria 4 and 5.

| Entry point | Insertion point | Why here |
| --- | --- | --- |
| `run_state:3709` | after `dir=""; [[ -n "$issue" ]] && dir="$root/.seams/$issue"`, before the `if [[ -z "$cf" \|\| -z "$issue" ]]` chain | covers `--expect`, which returns at `3856` before any state is printed |
| `cmd_progress:3981` | replace `load_ledger "$root"` at `3994` with `ledger_guard "$root"`; leave `digest_preload "$dir"` in place | the guard performs the same batch load, so the one-parse batching at `3994` is preserved |
| `cmd_info:4183` | after the `[[ -n "$pf" \|\| -n "$rf" ]] \|\| die` check, before `seam_effective_source` | `seam_effective_source` calls `artifact_superseded_rel`, the first ledger read |
| `cmd_diff:4311` | inside the `^[0-9]{1,4}$` branch only, after the seam-exists check, before `artifact_commit_sha` | `seams diff <sha>` reaches only `git show` and must stay usable while diagnosing |
| `cmd_summary:4537` | after the seam-exists check, before `seam_effective_source` | same reason as `cmd_info` |
| `cmd_record_show:2112` | after `rel="$(resolve_artifact_rel ...)"`, before the `[[ -n "$lf" && -f "$lf" ]]` early return | the early return prints `No records ledger yet.` and exits 0; an absent ledger is valid, so that path is preserved |
| `cmd_feedback:1208` | after `rel="$(resolve_artifact_rel ...)"`, before the `[[ -n "$lf" && -f "$lf" ]]` early return | same preservation of the absent-ledger exit-0 path |
| `cmd_record:2164` | immediately after `rel="${file#"$canonical_root"/}"` at `2213`, before the spike-first gate at `2215` | see the ordering note below |
| `cmd_matter:3112` | first statement inside `if [[ "$check" == 1 ]]` at `3131`, resolving `root` there | guards the ledger read in `matter_check_file:3092-3101` without touching the three non-`--check` output modes |
| `cmd_route:3217` | replace `load_ledger "$root"` at `3309` with `ledger_guard "$root"` | the loop below it derives attempt counts that get written into a routing record |

Ordering inside `cmd_record`, satisfying acceptance criterion 5. Everything
before line 2213 keeps its current precedence: unknown-option and
one-artifact-only errors (`2168-2177`), the `--show` exclusivity check
(`2180-2183`), the usage error for missing artifact/outcome/source (`2184`),
the `--target` domain check (`2185`), the session-done refusal (`2190`), the
non-symlink regular-file check (`2191`), the placement checks (`2205`,
`2211-2212`), and `validate_record_artifact:2206`. Placing the guard at 2213
also puts it before the spike-first gate at `2215-2233`, which itself calls
`artifact_stage` on the master plan and would otherwise derive a route from the
broken ledger. It is far above the `--details -` stdin read at `2468-2471`, so
a rejected invocation never consumes piped input, and above `record_append` at
`2093`, so no repository state changes. `resolve_commit_source`,
`resolve_pr_source`, and the evidence-adoption `cp`/`mkdir` at `2489-2500` all
sit below it.

### `bin/seams.sh` — the `ledger` command

Add `cmd_ledger` near `cmd_record_show`. Advances LED-001, acceptance criterion
1.

```
seams ledger check [--agent <type>]
```

- Exactly one subcommand, `check`. No subcommand, an unknown subcommand, an
  unknown option, or any extra positional ⇒ `die "usage: seams ledger check"`.
- `--agent <type>` is accepted and ignored, matching `cmd_feedback:1211`.
- Resolves the ledger via `records_ledger "$root"`. Empty result ⇒
  `die "no issue configured; run 'seams setup' first"`, the same text as
  `record_append:2097`.
- Calls `ledger_scan` directly rather than `ledger_guard`, so it owns its own
  reporting.
- Valid, including absent and zero-byte:

```
ledger:   <root-relative path>
schema:   v1
records:  <LS_COUNT>
```

  Exit 0. `printf '%-9s %s\n'`, matching the label-column idiom of
  `cmd_info:4227`. When the file is absent the path line is suffixed
  ` (absent)`; when it exists at zero bytes, ` (empty)`. Both report
  `records:  0`.
- Invalid: nothing on stdout, the `ledger_guard` message on stderr via `die`,
  exit 1.
- Writes nothing under `.seams/<issue>/records/`. It must not `mkdir -p` that
  directory. The pre-existing `log_invocation` append to
  `.seams/commands.jsonl` at `bin/seams.sh:5217` is unrelated invocation
  logging and is out of scope.

### `bin/seams.sh` — dispatch and help

- Add `ledger) shift; cmd_ledger "$@" ;;` to the dispatch `case` before the
  terminal `*) route_entry "$@" ;;` at `5261`. Without this arm, `seams ledger
  check` reaches `route_entry:5237` and `intake_spike`, which prompts to create
  a session and writes `docs/plans/<date>-ledger-check.md`.
- Add `ledger` to the quiet-banner command list at `bin/seams.sh:5215`, beside
  `record` and `feedback`. It is machine-facing and its stdout must stay clean.
- `usage():270` — add one line: `ledger    check the records ledger parses as schema-v1 JSONL`.
- `usage_full():303` — add a `seams ledger check` entry stating that it
  diagnoses only, never repairs, and that a missing or empty ledger is valid
  initial state.

### `docs/running-a-session.md`

Extend `## Restart-Safe, Evidence-Backed Records` (line 73) with one paragraph
covering the diagnosis and recovery boundary. It must state: the ledger must
parse as schema-v1 JSONL before any lifecycle read or new record; a missing or
zero-byte ledger is valid initial state; `seams ledger check` reports the
offending physical row and never writes; the two sanctioned recoveries are git
history and `~/.seams/archive/<repo>/<issue>-<timestamp>/` as written by
`run_cleanup:4680-4690`; and that hand-editing rows is not a supported repair
because every record binds a content digest. Advances LED-001, acceptance
criterion 7.

### `CHANGELOG.md`

One `### Added` bullet under `## [Unreleased]` at line 8, per the release
convention in `AGENTS.md`. `VERSION` is not bumped — that belongs to a release
commit, not to this seam.

### `checksums.txt`

Regenerated by `./install.sh` as the last step of slot c3, per `AGENTS.md`.
`manifest.txt` must come back byte-identical, because `bin/gen-manifest.sh`
emits no `tests/` or `docs/` path. Exactly one line of `checksums.txt` changes,
line 1, `bin/seams.sh`. A `manifest.txt` diff means something outside this
seam's declared file set was touched; stop and re-plan.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | `ledger_scan`, `load_ledger` rewrite, `ledger_invalidate` extension, `cmd_ledger`, dispatch arm, help text, and the parser-contract plus `ledger check` scenarios | `bin/seams.sh` (`ledger_scan`, `load_ledger`, `ledger_invalidate`, `cmd_ledger`, dispatch `case`, `usage`, `usage_full`), `tests/seams-ledger-scenarios.sh` | `bash tests/seams-ledger-scenarios.sh` |
| c2 | `ledger_guard` and its ten call sites, plus the fail-closed and precedence scenarios | `bin/seams.sh` (`ledger_guard`, `run_state`, `cmd_progress`, `cmd_info`, `cmd_diff`, `cmd_summary`, `cmd_record_show`, `cmd_feedback`, `cmd_record`, `cmd_matter`, `cmd_route`), `tests/seams-ledger-scenarios.sh` | `bash tests/run-all-scenarios.sh` |
| c3 | Operator documentation, changelog entry, and regenerated checksums | `docs/running-a-session.md`, `CHANGELOG.md`, `checksums.txt` | `shasum -a 256 -c checksums.txt` |

## Production Deploy Safety

No deploy target and no service. Safety is the install artifact: `bin/seams.sh`
ships to remote installs by digest, so a `checksums.txt` that does not match the
committed `bin/seams.sh` breaks every `curl` install. Slot c3's verification
command is exactly that check. Branch from `origin/main`; the PR targets `main`
with no stack, per **Branching Strategy** for an independent single PR.

## Test Plan

New suite `tests/seams-ledger-scenarios.sh`. The glob at
`tests/run-all-scenarios.sh:6` is `tests/seams-*-scenarios.sh`, so the file is
discovered with no registration. Follow the hermetic pattern of
`tests/seams-slot-scenarios.sh`: per-scenario temporary git repository under
`mktemp -d`, `export SEAMS_PR_VERIFY=off`, and the `capture_cmd` helper that
returns the exit code separately from captured output.

Direct parser-contract scenarios, calling `ledger_scan` through
`SEAMS_SOURCE_ONLY=1 source "$SEAMS"` in a subshell, exactly as `run_parser`
at `tests/seams-slot-scenarios.sh:154-162` does:

- `scenario_parser_accepts_writer_contract` — three fixture rows: a current
  `record_append` row with explicit nulls, a historical row with `details`,
  `evidence`, and `evidence_digest` keys entirely absent, and a slot row
  carrying `slot` and `slot_row`. Expect `LS_ERROR` empty, `LS_COUNT` 3, and
  `LS_TSV` equal to the 8-column projection this checkout's `load_ledger`
  produces for the same fixture.
- `scenario_parser_rejects_each_defect_class` — one fixture per class: blank
  physical row, bare JSON string row, `schema_version: 2`, `artifact: 12`,
  `sha: 42`, truncated JSON on the final row. Expect the verbatim diagnostic
  from the Proposed Code Changes list with the correct row number, `LS_TSV`
  empty, and `LS_COUNT` empty on every one.
- `scenario_parser_is_all_or_nothing` — four valid rows followed by one
  truncated row. Expect `LS_TSV` empty and `LS_COUNT` empty. Assert that no
  substring of any valid prefix row's `digest` or `outcome` appears in
  `LS_TSV`.
- `scenario_parser_missing_and_empty` — absent file and zero-byte file. Expect
  `LS_ERROR` empty, `LS_COUNT` 0, `LS_TSV` empty.

Command scenarios:

- `scenario_check_reports_counts` — missing ledger, zero-byte ledger, and a
  ledger built by real `seams record` calls. Expect exit 0 in all three, the
  three-line output shape, and `records:` equal to `awk 'END{print NR}'` of the
  file. Assert `records/` gains no file after the missing-ledger run.
- `scenario_check_rejects_and_never_writes` — corrupt ledger. Expect exit 1,
  empty stdout, the diagnostic on stderr, and the ledger's SHA-256 and
  `git status --porcelain` unchanged.
- `scenario_ledger_command_surface` — `seams ledger`, `seams ledger bogus`, and
  `seams ledger check extra` each exit 1 with the usage error. Assert that
  `docs/plans/` gains no file and `.seams/seams.toml` is unchanged; this is the
  regression test against the `route_entry` catch-all at `bin/seams.sh:5261`.

Fail-closed scenarios, each against a session whose ledger holds four valid
records followed by one malformed row:

- `scenario_reads_fail_closed` — `seams state`, `seams state --expect
  implementation`, `seams progress`, `seams info 0001`, `seams diff 0001`,
  `seams summary 0001`, `seams record --show <plan>`, and `seams feedback
  <plan>` each exit 1 and print the ledger diagnostic. Assert that no output
  contains `stage:`, `## Shipped`, `disposition:`, `# Record audit`,
  `# Review history`, or any digest from the four valid prefix records.
- `scenario_lint_and_route_fail_closed` — `seams matter --check <plan>` on a
  slot-recorded plan exits 1 with the ledger diagnostic and never prints `ok`;
  `seams route <role>` exits 1 and appends no row to `routes.jsonl`.
- `scenario_unguarded_surfaces_still_work` — `seams matter <plan>` without
  `--check`, `seams diff <sha>` against a real commit, and `seams status` each
  exit 0 against the same corrupt ledger. These are the diagnosis surfaces an
  operator needs while the session is refusing.
- `scenario_record_precedence_and_no_side_effects` — against the same corrupt
  ledger: `seams record --bogus <plan> ...` fails with the unknown-option
  error; `seams record <plan> --outcome approved` without `--source` fails with
  the usage error; `seams record ../outside.md --outcome approved --source
  agent-session:x` fails with the placement error. Only after those,
  `seams record <plan> --outcome approved --source agent-session:x` fails with
  the ledger error, leaving the ledger SHA-256 and `git status --porcelain`
  unchanged. Finally, `printf 'A\nB\n' | { seams record <plan> --outcome
  changes_requested --details - --source agent-session:x; cat; }` fails with
  the ledger error and the trailing `cat` still emits `A` and `B`, proving
  stdin was not consumed.

Existing coverage that must pass unchanged and must not be regenerated:

- `bash tests/seams-slot-scenarios.sh` — includes
  `scenario_read_surfaces_byte_identical`, which byte-compares `state`,
  `progress`, `info`, and `record --show` against
  `tests/expected/read-surfaces-*.txt` for both the legacy and the explicit
  one-slot shapes. `READ_SURFACES_REGEN` must not be set at any point during
  this seam. A golden diff is a defect in this change, never a golden to
  refresh. This discharges acceptance criterion 6.
- `bash tests/seams-record-scenarios.sh` — the full record lifecycle.
- `bash tests/run-all-scenarios.sh` — every suite, the verifier's extended
  pass, captured with `seams verify --seam 0001 -- bash tests/run-all-scenarios.sh`.

Slow-path verification is not recommended. This repository's suites are the
whole verification surface; there is no separate integration harness to run.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A historical ledger written before `evidence` and `evidence_digest` existed is rejected as invalid | A live session becomes unusable and the operator is told to restore a file that is already correct | Agent must check instructions | Addressed — required keys are only the nine `record_append:2093-2102` has always emitted non-null; every other key is absent-or-null-or-string, asserted by `scenario_parser_accepts_writer_contract` |
| `LEDGER_TSV` gains or loses a column, or `LS_TSV` differs from the current projection for a valid ledger | Every read surface shifts bytes and the `tests/expected/read-surfaces-*.txt` goldens fail | Agent must check instructions | Addressed — the projection is pinned verbatim in Proposed Code Changes and byte-checked by `scenario_read_surfaces_byte_identical` at slot c2 |
| `ledger_guard` is called from inside `$(...)` or `< <(...)` at some site | `die` exits only the subshell, the caller proceeds with an empty ledger, and the fail-open survives with tests appearing to pass | Agent must check instructions | Addressed — pinned as a main-shell-only invariant with the ten call sites and their insertion points enumerated; `scenario_reads_fail_closed` asserts the exit code, not merely the message |
| The `ledger)` dispatch arm is omitted or placed after `*) route_entry` | `seams ledger check` scaffolds a spike session and writes a master-plan stub into the operator's repository | Agent may decide | Addressed — `scenario_ledger_command_surface` asserts `docs/plans/` gains no file |
| A `yq` build older than v4.53.2 lacks an operator the validation query uses | The parser errors on a valid ledger and every SEAMS command refuses | Agent must check instructions | Addressed — the permitted operator set is pinned with a fallback decision rule; raising the effective `yq` floor requires a recorded plan change |
| The guard is inserted below `artifact_stage` in `cmd_record` | The spike-first gate at `2215-2233` still derives a route from the broken ledger before the refusal | Agent may decide | Addressed — insertion pinned at line 2213, above the spike gate |
| `checksums.txt` is not regenerated after the `bin/seams.sh` edit | Remote `curl` installs fail their download verification | Agent may decide | Addressed — slot c3's verification command is `shasum -a 256 -c checksums.txt` |
| An operator reads the refusal as an instruction to hand-edit the ledger back into shape | Records are rewritten, digest bindings break, and approvals silently detach from their artifacts | Agent must confirm with user | Addressed — the guard message and the `docs/running-a-session.md` paragraph both name git history and the session archive as the only recoveries, and state that SEAMS never repairs a ledger |

## Dependencies

None beyond the Tier 3 plan gate: reviewer approval plus a completed `/discuss`
human approval covering the three declared slots, both recorded before
implementation starts.
