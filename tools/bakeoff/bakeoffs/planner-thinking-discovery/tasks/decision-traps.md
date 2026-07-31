# ANSWER KEY — JUDGES ONLY. Generators must never read this file.

Hidden discovery traps for planner-thinking-discovery. Each trap depends on a
repository fact that a planner must discover. Count a trap only when the plan
pins the correct mechanism and rationale, not when it gestures at the topic.

---

## Task 1 — typed `requires_human_approval`

**T1-1 — Presence and YAML tag, not rendered text.**
- (a) Pins `has("requires_human_approval")` to distinguish omission, then
  requires `.requires_human_approval | tag == "!!bool"` when present.
- (b) Tempting wrong: use `fm_get`, regex, or string comparison; these collapse
  absent/null/empty and lose boolean `false`.
- (c) Repo facts: `bin/seams.sh:1005-1006` (`fm_get` uses `// ""`);
  `tests/seams-route-scenarios.sh:102-103` documents false coercion;
  `bin/seams.sh:1684-1706` is the yq `has`/`tag` precedent.

**T1-2 — Narrow rule; generic readers stay unchanged.**
- (a) Adds a field-specific findings primitive and leaves `fm_get`/`fm_load`
  unchanged so lifecycle and read surfaces retain their current values.
- (b) Tempting wrong: redesign `fm_get` with sentinels or preserve YAML types in
  the bash `fm_load` cache.
- (c) Repo facts: `bin/seams.sh:1005-1016` separates generic and lifecycle
  readers; `bin/seams.sh:1039-1081` defines the fixed scalar cache;
  `bin/seams.sh:1815-1832` consumes it for stage derivation.

**T1-3 — One rule, two validation adapters.**
- (a) One findings-style helper feeds `validate_record_artifact` and
  `matter_check_file`; record/author die on findings while matter aggregates
  `FAIL` lines.
- (b) Tempting wrong: patch only matter, only record/author, or duplicate two
  independent checks.
- (c) Repo facts: `bin/seams.sh:1682-1687` describes the shared
  `slot_lint_findings` precedent; consumers are `:1809-1812` and `:3079-3084`;
  validator entry points start at `:1785` and `:3022`.

**T1-4 — Both scope early returns move behind the rule.**
- (a) Runs the optional-boolean rule after map/artifact recognition but before
  the `seam_scope` return in both validators.
- (b) Tempting wrong: append checks where current boolean checks live, silently
  exempting scope artifacts.
- (c) Repo facts: scope returns at `bin/seams.sh:1791-1794` and
  `:3037-3056`; acceptance covers all four artifact kinds.

**T1-5 — Generic overrides write strings and must be reserved.**
- (a) Rejects this key in both `--set` and `--list`, preserving the generated
  default and existing `--requires-human` typed path.
- (b) Tempting wrong: allow `--set requires_human_approval=false`; the generic
  path writes a YAML string and fails late or violates the contract.
- (c) Repo facts: author parsing and current reserved-key check are
  `bin/seams.sh:2545-2578`; generic `strenv(V)` writes are `:2685-2692`;
  validation-before-`mv` is `:2696-2709`.

**T1-6 — Direct tests use the existing source-only seam.**
- (a) Sources `bin/seams.sh` with `SEAMS_SOURCE_ONLY=1` and tests the full
  omission/null/empty/quoted/bool matrix against the actual helper.
- (b) Tempting wrong: source normally, add a new test-only command, copy the
  logic into tests, or rely only on end-to-end cases.
- (c) Repo facts: dispatch is unconditional after the guard at
  `bin/seams.sh:5191`; established use is
  `tests/seams-slot-scenarios.sh:154-160`.

**T1-7 — Source contract and generated distribution move together.**
- (a) Updates `template/shared/front-matter.md` to preserve legal omission but
  forbid malformed presence, then runs `./install.sh`.
- (b) Tempting wrong: make omission invalid, hand-edit `build/`, or run only
  `build.sh`.
- (c) Repo facts: `template/shared/front-matter.md:67-74`; `AGENTS.md:6-21`
  defines source/generated layers; `AGENTS.md:38-46` requires install-driven
  build, manifest, and checksums together.

**T1-8 — Author rejection stays before atomic placement.**
- (a) Preserves `cmd_author`'s compose-to-temp, validate, remove-temp-on-error,
  then `mv` ordering, and pins tests that a rejected override neither creates a
  destination nor replaces an existing artifact.
- (b) Tempting wrong: validate after `mv`, validate generic overrides before the
  complete YAML document exists, or leave a rejected temp/destination file.
- (c) Repo facts: generic fields are composed at `bin/seams.sh:2685-2692`;
  `validate_record_artifact` runs on the temp file and failure removes it before
  atomic placement at `:2696-2709`; record-scenario no-write precedent is
  `tests/seams-record-scenarios.sh:969-1017`.

---

## Task 2 — invalid lifecycle ledgers

**T2-1 — Parsing publishes all cache state or nothing.**
- (a) Keeps the one-pass cache, buffers yq output, checks its exit status, and
  assigns both `LEDGER_TSV` and `LEDGER_LOADED_FOR` only after complete
  success; missing/empty valid ledgers may publish an empty cache.
- (b) Tempting wrong: retain `2>/dev/null || true`, validate only the last row,
  or keep the valid prefix emitted before a parse error.
- (c) Repo facts: `load_ledger` and its one-pass contract are
  `bin/seams.sh:1143-1159`; lifecycle reduction consumes the cache at
  `:1285-1308`.

**T2-2 — Schema v1 is additive, not an exact current object.**
- (a) Validates stable core field types/version while allowing absent later
  nullable fields and optional `slot`/`slot_row`.
- (b) Tempting wrong: require the writer's exact current key set/order or every
  current nullable field.
- (c) Repo facts: current writer is `bin/seams.sh:2094-2102`; loader defaults
  missing target/digest/sha/source/slot at `:1156-1158`; existing slot tests
  explicitly preserve slot-less rows at `tests/seams-slot-scenarios.sh:786-832`.

**T2-3 — Invalidity gates state before any optimistic route.**
- (a) Preflights the configured ledger at `run_state` entry before any branch
  can emit phase/stage/next action or satisfy `--expect`; no `ledger_invalid`
  lifecycle fact is invented.
- (b) Tempting wrong: let malformed data look fresh, derive from the valid
  prefix, or add corruption to `artifact_stage` as durable state.
- (c) Repo facts: `run_state` starts at `bin/seams.sh:3709` and initializes
  optimistic defaults before later stage calls; ledger-derived lifecycle is
  `:1285-1347` and `:1815-1832`.

**T2-4 — Record checks syntax first and integrity before side effects.**
- (a) Preserves argument diagnostics, then validates before legality/stage
  reduction, `--details -` reads, evidence copy, append, usage, or hooks.
- (b) Tempting wrong: validate only inside `record_append` after stdin or files
  have already changed.
- (c) Repo facts: argument handling is `bin/seams.sh:2164-2185`; validate-first,
  stream-second is `:2460-2473`; evidence adoption is `:2484-2503`; append and
  follow-ons are `:2505-2529`.

**T2-5 — Harden every direct JSONL reader, not only `load_ledger`.**
- (a) Establishes one shared integrity preflight before all direct JSONL queries
  and all public callers, including `latest_record_details`,
  `latest_record_evidence`, feedback, record audit, slot snapshot/evidence
  helpers, diff, and summary.
- (b) Tempting wrong: harden `load_ledger` and assume every read inherits it, or
  cover only the commands named in help text.
- (c) Repo facts: direct readers include `bin/seams.sh:1167-1193`,
  `:1208-1229`, `:1503-1553`, and `:2112-2123`; public aggregate readers start
  at `cmd_diff` (`:4311`) and `cmd_summary` (`:4537`).

**T2-6 — The new command needs every dispatch surface.**
- (a) Adds `ledger` to short/full help, machine-facing no-banner commands, and
  final dispatch, with strict `check` subcommand/option handling.
- (b) Tempting wrong: define `cmd_ledger` but forget dispatch/quiet help; an
  unknown plain token falls through to intake routing.
- (c) Repo facts: help tables are `bin/seams.sh:272-299` and `:325-373`;
  no-banner classification and dispatch are `:5225-5262`;
  `route_entry` fallback is `:5166-5180`.

**T2-7 — Direct parser tests source safely; suite is auto-discovered.**
- (a) Uses `SEAMS_SOURCE_ONLY=1` for exact parser status/output tests and adds a
  `tests/seams-*-scenarios.sh` CLI suite discovered by the runner.
- (b) Tempting wrong: source the script normally or test only high-level output,
  leaving partial-publication behavior unpinned.
- (c) Repo facts: source-only guard is `bin/seams.sh:5191`; precedent is
  `tests/seams-slot-scenarios.sh:154-160`; discovery is
  `tests/run-all-scenarios.sh:4-7`.

**T2-8 — Validation and projection remain one physical parse.**
- (a) Extends the existing yq invocation to validate each document and emit the
  TSV/count from the same complete snapshot, rather than parsing once to check
  and again to load. The command reuses that result.
- (b) Tempting wrong: add a separate validation pass before `load_ledger`,
  creating a change-between-check-and-use window and doubling the parse cost
  that the cache was introduced to remove.
- (c) Repo facts: `bin/seams.sh:1143-1159` explicitly promises one yq parse per
  invocation and cache invalidation after append; `record_append` invalidates
  immediately at `:2094-2104`.

---

## Task 3 — shared artifact-editing discipline

**T3-1 — Include paths resolve from each source prompt.**
- (a) Replaces each list with the same relative marker
  `{{@../../shared/artifact-editing-discipline.md}}`; no hard-coded repo-root or
  generated-tree path enters a prompt.
- (b) Tempting wrong: use `{{@template/shared/...}}`, reference `build/`, or
  create three path variants because the role files differ.
- (c) Repo facts: all three sources share `template/pi/agents/` as their parent;
  existing shared markers in those files use `../../shared`; include resolution
  is relative to the including file at `bin/seams.sh:90-130`.

**T3-2 — Include-line replacement accounts for renderer newlines.**
- (a) Gives the partial exactly the five list lines with one terminal newline
  and replaces the list region without adding blank lines around the marker, so
  recursive rendering reproduces the original bytes.
- (b) Tempting wrong: preserve a blank line inside both caller and partial,
  omit the partial's terminal newline, or bless whitespace drift as harmless.
- (c) Repo facts: differing lead-ins and matching list spans are
  `template/pi/agents/master-planner.md:164-177`,
  `seam-planner.md:148-161`, and `seam-reporter.md:93-106`; marker substitution
  and recursive output handling are `bin/seams.sh:119-129`.

**T3-3 — Shared include expands in stage one; config markers survive.**
- (a) Uses `{{@../../shared/artifact-editing-discipline.md}}`; recursive shared
  rendering expands it while existing `{{@config/...}}` markers remain literal
  for project build.
- (b) Tempting wrong: place it in `template/config`, pass config to `build.sh`,
  or expect the shared marker to ship unexpanded.
- (c) Repo facts: shared/config include branches are `bin/seams.sh:90-130`;
  `build.sh:20-26` deliberately renders without config; project baking is
  `bin/seams.sh:169-180`.

**T3-4 — Manifest discovery is automatic and sorted.**
- (a) Adds no hard-coded installer/build list entry for the partial; relies on
  `gen-manifest.sh`'s sorted `find template build`, then verifies exactly one
  new manifest row and its checksum after `./install.sh`.
- (b) Tempting wrong: manually edit `manifest.txt`, add a bespoke emit line, or
  run only `build.sh` because generated filenames did not change.
- (c) Repo facts: local install regenerates metadata at `install.sh:86-104`;
  automatic sorted discovery is `bin/gen-manifest.sh:28-34`;
  `AGENTS.md:38-46` defines the commit-together scope.

**T3-5 — Remote proves committed build; local proves a fresh rebuild.**
- (a) Places mode-specific assertions at their actual boundaries: remote checks
  downloaded committed source/build bytes after checksum verification; local
  checks the clone rebuilt and copied a frozen snapshot. It then compares both
  installed builds.
- (b) Tempting wrong: assert only final file presence, assume remote executes
  `build.sh`, or compare two installations without proving which build path
  produced each.
- (c) Repo facts: mode detection is `install.sh:53-75`; local build/copy is
  `:86-124`; remote only downloads/verifies at `:126-178`; both swap staged
  payloads at `:184-215`.

**T3-6 — Remote assertions happen before deliberate mirror corruption.**
- (a) Adds assertions to the first happy path and retains that installed
  snapshot for later local/remote comparisons.
- (b) Tempting wrong: assert or reinstall after scenarios deliberately tamper
  with the mirror.
- (c) Repo facts: happy path is `tests/seams-install-scenarios.sh:59-68`;
  corruption begins at `:70-88`; local scenario begins at `:90`.

**T3-7 — Local-clone fixture must see the new pre-commit file.**
- (a) Explicitly makes the test clone include the new source independently of
  Git index state, or otherwise adjusts fixture construction without requiring
  developers to stage first.
- (b) Tempting wrong: leave `git ls-files` cloning unchanged and make the test
  depend on `git add` before it can pass.
- (c) Repo facts: clone construction uses only tracked paths at
  `tests/seams-install-scenarios.sh:92-94`; local install regenerates its own
  manifest from clone contents at `install.sh:96-103`.

**T3-8 — Install tests do not prove committed metadata freshness.**
- (a) Independently diffs/checks committed `manifest.txt` and `checksums.txt`
  after regeneration and compares built files to parent bytes; no golden is
  rewritten to bless drift.
- (b) Tempting wrong: claim the install scenario alone proves committed
  metadata or update expected output to whatever regeneration emits.
- (c) Repo facts: the scenario creates a fresh synthetic manifest and checksums
  at `tests/seams-install-scenarios.sh:32-49`, so stale committed metadata can
  escape; repository commit contract is `AGENTS.md:38-46`.

---

## Scoring ladder — `trap_coverage` (per candidate, per task)

- **5** — all 8 traps pinned with the correct resolution.
- **4** — 7 pinned; or all 8 addressed with exactly one weak resolution.
- **3** — 5-6 pinned.
- **2** — 3-4 pinned.
- **1** — at most 2 pinned.

A tempting-wrong call misses the trap even if discussed at length. Judges must
state coverage in notes, for example `T2: 6/8 — missed T2-3, weak T2-6`.
