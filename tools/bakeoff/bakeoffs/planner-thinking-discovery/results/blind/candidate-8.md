---
artifact: seam_plan
issue: SEAMS-VAL-001
seam_id: "0001"
title: "Typed requires_human_approval front matter"
tier: 3
tier_rationale: "Tier 3 because it changes accept/reject behavior of every public validation entrance for the field that drives the human approval gate, per **Approval Tiers** 'Behavior / Schema Change'."
checklist_ids: ["VAL-001"]
branch: "feat/seams-val-001-typed-approval-flag"
pr_strategy: "single_pr"
seam_pr_shape: "single_pr"
merge_strategy: "Independent to main"
plan_doc: docs/plans/2026-08-01-validation-contracts.md
description: "Front matter today accepts requires_human_approval: \"true\" and requires_human_approval: null because fm_get collapses every YAML scalar to a string before the boolean check. A quoted or null value silently loses the Tier 3 human gate at bin/seams.sh:1832 and bin/seams.sh:1376. This seam adds one shared type contract behind all three validation entrances so an untyped value is rejected instead of silently downgrading the gate."
summary: "Reject every non-boolean requires_human_approval value at matter --check, record, and plan|report through one shared YAML-tag validator."
key_points:
  - "New approval_flag_finding helper in bin/seams.sh is the single rule; validate_record_artifact and matter_check_file both delegate to it."
  - "Detection is by YAML tag plus canonical lowercase spelling, because fm_get's `// \"\"` cannot distinguish null, \"true\", and true."
  - "Omission stays legal for every artifact kind; no artifact is rewritten and no authoring flag is added."
depends_on: []
expected_files:
  - bin/seams.sh
  - template/shared/front-matter.md
  - template/shared/seam-scope-format.md
  - tests/seams-matter-scenarios.sh
  - CHANGELOG.md
  - build/pi/agents/seam-planner.md
  - build/pi/agents/seam-plan-reviewer.md
  - build/pi/agents/seam-implementer.md
  - build/pi/agents/seam-reporter.md
  - build/pi/agents/seam-report-reviewer.md
  - build/pi/agents/seam-scoper.md
  - manifest.txt
  - checksums.txt
risk_flags: ["approval-gate-derivation", "shipped-agent-prompt-fanout"]
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-08-01"
---

# Seam Plan: 0001 - Typed requires_human_approval front matter

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Makes the "this artifact needs a human sign-off" marker a strictly typed field: it may be left out, or it may say yes or no, and nothing else is accepted. Today a marker written with quotes around it, or left blank, is treated as absent, so an artifact that should stop for a human can slide past that stop without anyone noticing. Nothing changes for artifacts that already write the field correctly, and no existing artifact is rewritten. Observably, the only change is a new rejection message on malformed artifacts, emitted identically by the lint command, the record command, and the authoring commands.

Tier 3 driver: the reject/accept boundary of `requires_human_approval` changes, and that field feeds `ART_REQ_HUMAN` at `bin/seams.sh:1832` and `req` at `bin/seams.sh:1376` — the two expressions that decide whether a seam stops at the human gate. The one Proposed Code Changes entry carrying it is `bin/seams.sh` → new `approval_flag_finding`, wired into `validate_record_artifact` and `matter_check_file`. Blast radius: artifacts whose field is present and untyped stop validating (they were previously accepted and silently treated as unset); no stored ledger data, no digest, no derived stage, and no valid artifact's behavior changes. Out of scope: the value's meaning, the tier→field default, and anything that would rewrite an existing artifact.

## Discovery Summary

- The field is read in exactly two derivation sites and validated in two: `artifact_stage` (`bin/seams.sh:1832`, `[[ "$ART_TIER" == "3" || "$FM_requires_human_approval" == "true" ]]`), `plan_supports_report` (`bin/seams.sh:1376`, `[[ "$tier" == "3" || "$rha" == "true" ]]`), `validate_record_artifact` (`bin/seams.sh:1796-1797`), and `matter_check_file` (`bin/seams.sh:3059-3060`).
- Both existing validators use `fm_get "$f" '.requires_human_approval'`, which is `fm_block | yq -p yaml -oy -r '<expr> // ""'` (`bin/seams.sh:1006`). The `// ""` fallback maps YAML `null` to the empty string, and `-r` prints the string `"true"` and the boolean `true` identically. Verified against yq v4.53.2: `.x | tag` returns `!!str` for `"true"` and `!!bool` for `true`, but `-r` prints `true` for both. So the current `case "$required" in ""|true|false)` arm **accepts** `null`, `"true"`, and `'false'` today, and the acceptance is indistinguishable from a real boolean downstream.
- `!!bool` is broader than `true`/`false`: yq v4.53.2 tags `True`, `TRUE`, `False`, and `FALSE` as `!!bool` and prints them with their original spelling. Both derivation sites compare against the literal lowercase `true`, so a tag-only rule would accept `requires_human_approval: True` and still fail to raise the gate. `on`/`off`/`yes`/`y` tag as `!!str` under the same yq and are therefore already rejects.
- Exactly three call sites reach the two validators: `cmd_record` (`bin/seams.sh:2206`), `cmd_author` (`bin/seams.sh:2700`, used by both `seams plan` and `seams report`), and `cmd_matter --check` (`bin/seams.sh:3138`). That is the complete set named by acceptance criterion 2 — no fourth entrance exists.
- Both validators short-circuit for `seam_scope` **before** reaching the `requires_human_approval` arm (`bin/seams.sh:1791-1795` and `bin/seams.sh:3039-3055`). Scopes therefore have no rule at all today, and criterion 1 requires one.
- `slot_lint_findings` (`bin/seams.sh:1684`) is the working precedent for exactly this shape of contract: it reads `commit_slots` via `yq '.commit_slots | tag'`, rejects a non-`!!int` tag with `commit_slots must be an unquoted YAML integer >= 1 (got tag '!!str')`, and emits findings as lines with a non-zero return.
- `cmd_author` already reserves one front-matter key against the generic setters: `[[ "${pair%%=*}" != "commit_slots" ]] || die "use --commit-slots <N>"` at `bin/seams.sh:2573` and `:2578`. `--set` writes through `yq '.[strenv(K)] = strenv(V)'` (`bin/seams.sh:2687`), so `--set requires_human_approval=true` produces the quoted string `"true"` — one of the forms this seam must reject.
- `--requires-human` exists at `bin/seams.sh:2565` and sets `req_human=1`, applied as `yq '.requires_human_approval = true'` at `bin/seams.sh:2679` (a real `!!bool`). It is **not** listed in the `seams plan|report` usage block at `bin/seams.sh:340-341`.
- No test asserts the current message text `requires_human_approval must be boolean`; `grep -rn "requires_human" tests/` returns only four fixture lines (`tests/seams-record-scenarios.sh:143`, `tests/seams-slot-scenarios.sh:118,399,425`), all of which write unquoted `false`. `tests/fixtures/already-setup-one-seam/.seams/already-setup-one-seam/0001-CH-001-first-thing-report.md` omits the field. No existing test or fixture becomes invalid.
- `tests/run-all-scenarios.sh:6` discovers suites by the glob `tests/seams-*-scenarios.sh`, so a new suite file is picked up with no harness edit.
- `template/shared/front-matter.md` is inlined into five agent prompts and `template/shared/seam-scope-format.md` into two (`grep -rln 'shared/front-matter.md' template/pi/agents/`), for six distinct `build/pi/agents/*.md` outputs. `AGENTS.md` pins `./install.sh` (not `./build.sh`) as the regeneration path because only it also refreshes `manifest.txt` and `checksums.txt`, and requires source, `build/`, manifest, and checksums to land in one commit.
- `bin/gen-manifest.sh` emits `bin/seams.sh`, `install.sh`, `build.sh`, `VERSION`, `router/**`, and `template/**` + `build/**`. `tests/` and `CHANGELOG.md` are not shipped, so this seam adds no manifest entry.

## Seam Boundary

- **Smallest slice now**: one shared `requires_human_approval` type rule in `bin/seams.sh`, wired into all three validation entrances and into `cmd_author`'s reserved-key guard; plus the contract-doc, changelog, test, and regenerated-distribution updates VAL-001's acceptance criteria 5 and 6 demand.
- **Checklist coverage**: `VAL-001`, in full.
- **Explicit non-scope**: no change to what the field *means* once typed; no change to `fm_get`, `fm_load`, `artifact_stage`, `plan_supports_report`, or the ledger record schema; no typing of any other front-matter field (`tier` and `commit_slots` keep their existing rules); no migration, backfill, or rewrite of existing artifacts; no new authoring flag.
- **Why this is not smaller**: the validator, the three entrances, and the `--set`/`--list` guard are one contract. Landing the validator without the guard would leave `seams plan --set requires_human_approval=true` composing an artifact that the very same command then rejects at `bin/seams.sh:2700` — a self-contradicting CLI. Landing the code without the regenerated `build/` output would ship agents documenting a contract the CLI does not state, which `AGENTS.md` forbids as a separate commit.

## Tier Rationale and Gates

- **Tier evidence**: **Approval Tiers** → "Tier 3 — Behavior / Schema Change", category "resolution logic changes". The seam changes the accept/reject resolution of the exact field that `bin/seams.sh:1832` and `bin/seams.sh:1376` consult to decide whether the human gate applies. It is not Tier 2: previously-accepted inputs now fail, so runtime behavior changes.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before implementation; report-reviewer approval plus a `/discuss` human approval before the final commit and any publication. Single commit — no slot list is declared, so the human plan approval covers one commit.
- **Risk alignment**: the risk matrix's two non-trivial rows (silent gate downgrade via `True`; rejection leaving partial state) are both closed inside this seam rather than deferred, and both concerns belong to the same field. No independent concern is bundled: the doc, changelog, and distribution updates are the documentation obligations of this one change, not separate work.

## Design Decisions

**Detecting the type.**
*Options considered:* (a) keep `fm_get` and extend the `case` arms; (b) read the YAML tag with a dedicated `fm_block | yq` call; (c) re-parse the raw front-matter line with a bash regex.
*Chosen:* (b).
*Rationale:* (a) is impossible, not merely inferior — `fm_get`'s `// ""` maps `null` onto the same empty string that omission produces, and `-r` erases the quotes on `"true"`, so no `case` arm over `fm_get` output can separate the legal set from the illegal one. (c) re-implements YAML parsing for flow scalars, block sequences, and comments, and would diverge from the parser every other field uses. (b) matches the `commit_slots` precedent at `bin/seams.sh:1705-1707`, which already reads `| tag` for exactly this reason.

**Spelling: accept `True`/`TRUE` or not.**
*Options considered:* (a) accept any `!!bool`; (b) accept `!!bool` only when the scalar is spelled `true` or `false`; (c) accept any `!!bool` and case-fold the comparison in `fm_load`.
*Chosen:* (b).
*Rationale:* (a) leaves the exact hole this seam exists to close — `requires_human_approval: True` is a valid `!!bool` that both derivation sites (`bin/seams.sh:1832`, `bin/seams.sh:1376`) compare against the literal `true` and therefore read as "no human gate". (c) closes it too, but acceptance criterion 4 requires `fm_load` and approval semantics to remain unchanged, and widening a comparison used by every stage derivation is a far larger blast radius than tightening one validator. (b) confines the fix to the validation layer and keeps the accepted set identical to what `seams plan`/`seams report` already compose at `bin/seams.sh:2670,2679`.

**Where the rule lives.**
*Options considered:* (a) one helper both validators call; (b) duplicate the check in `validate_record_artifact` and `matter_check_file`; (c) put it inside `fm_get`.
*Chosen:* (a) — new `approval_flag_finding` in `bin/seams.sh`, placed immediately after `slot_lint_findings` (i.e. after `bin/seams.sh:1782`) and before `validate_record_artifact`.
*Rationale:* acceptance criterion 2 says "one shared rule"; (b) is two rules that will drift, which is how the two current validators already ended up with two different message strings for the same condition (`bin/seams.sh:1797` vs `:3060`). (c) would change `fm_get`, which criterion 4 forbids, and would impose the check on every reader of every field.

**Covering `seam_scope`.**
*Options considered:* (a) hoist the check above the `seam_scope` early return in both validators; (b) add a second copy inside the scope branch.
*Chosen:* (a).
*Rationale:* the rule is kind-independent — omission legal, present value typed — so a single call placed before the `artifact` dispatch covers all four kinds with one line per validator. (b) reintroduces the duplication decision above. The hoist is safe because both validators have already established that the block is a closed YAML map before that point (`bin/seams.sh:1787-1788` and `bin/seams.sh:3025-3033`), which is `approval_flag_finding`'s only precondition.

**Blocking the generic setters.**
*Options considered:* (a) reject `requires_human_approval` at `--set`/`--list` flag-parse time; (b) let `--set` compose the quoted string and let `validate_record_artifact` reject the assembled temp file at `bin/seams.sh:2700`.
*Chosen:* (a), mirroring the `commit_slots` guard at `bin/seams.sh:2573` and `:2578`.
*Rationale:* (b) technically satisfies "cannot write this reserved field", but its diagnostic is the generic tag message, which tells the author their value was a string rather than telling them `--requires-human` exists — and criterion 3 requires the rejection to "direct the caller to the typed authoring path". (a) also fails before `mktemp` runs at `bin/seams.sh:2696`, which makes the leaves-nothing-behind guarantee structural rather than dependent on the `trap … RETURN` cleanup.

**Commit shape.**
*Options considered:* single commit; `commit_slots: 2` splitting code from regenerated distribution.
*Chosen:* single commit, no `commit_slots` field and no Planned Commits table.
*Rationale:* `AGENTS.md` requires the `template/` change, the regenerated `build/` output, `manifest.txt`, and `checksums.txt` to be committed together, so the split slot boundary is not a legal commit boundary here.

## Proposed Code Changes

### `bin/seams.sh` — the shared rule (VAL-001)

New `approval_flag_finding <file>`, inserted after `slot_lint_findings` ends at `bin/seams.sh:1782`. Contract:

- Returns 0 and prints nothing when the key is absent, or present with tag `!!bool` and scalar spelling exactly `true` or `false`.
- Returns 1 and prints exactly one line otherwise.
- Reads the file only. Never writes, never touches the ledger.
- Precondition: the caller has already established that `fm_block "$f"` parses as a `!!map`. Both callers do.

Classification comes from one `yq` call over `fm_block` output, of which only the first output line is consumed:

```bash
fm_block "$f" | yq -p yaml -oy -r \
  '[(has("requires_human_approval") | tostring), (.requires_human_approval | tag), (.requires_human_approval | tostring)] | join(" ")'
# -> "<present> <tag> <spelling>"; e.g. "false !!null null" (omitted),
#    "true !!bool true" (legal), "true !!str true" (quoted), "true !!null null",
#    "true !!int 1", "true !!seq [true]", "true !!map {a: true}", "true !!bool True"
```

`join(" ")` guarantees `<present>` and `<tag>` are on the first line for every node kind, including a block sequence or map whose rendering wraps.

The single diagnostic, byte-identical at all three entrances:

```
requires_human_approval must be an unquoted YAML boolean spelled true or false, or omitted entirely (got tag '<tag>')
```

with ` spelled '<spelling>'` appended inside the parentheses only when `<tag>` is `!!bool` (the `True`/`TRUE` case), so the observed tag is always reported and the sentence stays one line.

Wiring, all three in the same file:

- `validate_record_artifact` (`bin/seams.sh:1785`): call `approval_flag_finding` immediately after the `!!map` check at `:1788` and **before** the `artifact` dispatch at `:1789`, so `seam_scope` is covered; `die` with the returned line. Delete the now-dead `required=`/`case` pair at `:1796-1797`. This is the entrance for `seams record` (`:2206`) and for `seams plan|report` (`:2700`).
- `matter_check_file` (`bin/seams.sh:3022`): call it immediately after the `!!map` check at `:3029` and before the `artifact` case at `:3033`; route the returned line through `_mc` so it prints as `  FAIL <line>` and joins the other findings for that file rather than aborting the run. Delete the now-dead `required=`/`case` pair at `:3059-3060`.
- Ordering invariant at both sites: `approval_flag_finding` runs after front-matter well-formedness and before kind dispatch. `matter_check_file` keeps collecting findings after a failure; `validate_record_artifact` keeps failing fast.

### `bin/seams.sh` — `cmd_author` reserved key and usage (VAL-001)

- In the `--set` arm (`bin/seams.sh:2570-2574`) add, next to the existing `commit_slots` guard: reject key `requires_human_approval` with `die "requires_human_approval is typed front matter: use --requires-human (Tier 3 sets it automatically); --set would write it as a quoted string"`. Add the identical guard to the `--list` arm (`bin/seams.sh:2575-2579`) with `--list` named in place of `--set`.
- Both guards sit in the argument loop, before `mktemp` at `bin/seams.sh:2696` and before `mkdir -p "$dir"` at `:2617`, so a rejected authoring run creates no file and no `.author.XXXXXX` temp.
- Add `[--requires-human]` to the `seams plan|report` usage block at `bin/seams.sh:340-341`. The rejection message names the flag, so the flag must be discoverable in `seams --help`; it is absent there today.
- Unchanged: the `--tier 3` ⇒ `req_human=1` default at `bin/seams.sh:2668`, the composed default `"requires_human_approval": false` at `:2670`, and the `--requires-human` assignment at `:2679`. All three already produce a real `!!bool`.

### `template/shared/front-matter.md` — shipped contract (criterion 5)

Add one rule bullet to the `## Rules` list stating: `requires_human_approval` is optional; when present it must be an unquoted YAML boolean spelled `true` or `false`; `null`, empty, quoted, numeric, sequence, and map forms are rejected by `seams matter --check`, `seams record`, and `seams plan|report`; agents set it with `--requires-human` (automatic at Tier 3), never with `--set`. Do not restate it in the three per-kind YAML examples, which already show the correct unquoted form.

### `template/shared/seam-scope-format.md` — scope-side note (criterion 1)

Scopes now carry the rule but the field is not part of the documented `seam-scope.v1` shape. Add one sentence to the "Field rules" list: `requires_human_approval` is not a scope field; if present it must still be an unquoted YAML boolean, because scope tier routing comes from `provisional_tier`. This is the only place scope authors read, and their agents do not inline `front-matter.md`.

### `CHANGELOG.md` — `[Unreleased]` (criterion 5)

Add a `### Changed` subsection under `[Unreleased]` (currently empty at `CHANGELOG.md:8`) describing the typed field, the three entrances, the reserved-key guard, and that omission stays legal for legacy artifacts. No `VERSION` bump: per `AGENTS.md`, the bump belongs to the release commit, not this one.

### Regenerated distribution (criterion 5)

Run `./install.sh` from the repo root. It calls `build.sh`, then `bin/gen-manifest.sh`, then rewrites `checksums.txt`. Expected result: `build/pi/agents/{seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-scoper}.md` change; `manifest.txt` stays byte-identical at 81 entries because no shipped file is added or removed; `checksums.txt` changes exactly nine lines (`bin/seams.sh`, the two `template/shared/` files, and the six `build/pi/agents/` files). Never hand-edit `build/`.

## Production Deploy Safety

No deploy. The repository is the distribution: a merge to `main` becomes live only for installs that re-run `install.sh` or `curl`-install afterwards. Per **Branching Strategy**, this seam branches from `origin/main` and its PR targets `main`; it does not stack. The one safety obligation is that `bin/seams.sh` and the regenerated `manifest.txt`/`checksums.txt` land in the same commit — a `checksums.txt` that does not match the shipped `bin/seams.sh` makes remote installs fail verification at `install.sh:171-176`.

## Test Plan

New suite `tests/seams-matter-scenarios.sh`, hermetic per the `make_repo` pattern in `tests/seams-record-scenarios.sh`. Auto-discovered by `tests/run-all-scenarios.sh:6`.

- `scenario_approval_flag_matrix` — the direct semantic matrix. For each artifact kind in {`master_plan`, `seam_plan`, `seam_report`, `seam_scope`} × each form in {omitted, `true`, `false`, `null`, empty, `"true"`, `'false'`, `0`, `1`, `[true]`, `{a: true}`, `True`, `TRUE`, `yes`}: expect `seams matter --check` to exit 0 for the first three forms and exit 1 for the rest, with the FAIL line carrying the expected tag token (`!!null`, `!!str`, `!!int`, `!!seq`, `!!map`, `!!bool`). Assert the diagnostic is one line and that a rejected file produces exactly one `requires_human_approval` finding.
- `scenario_approval_flag_record_atomicity` — `seams record` on a `seam_plan` with `requires_human_approval: "true"` exits non-zero with the same sentence prefixed `[seams] ERROR:`; the artifact bytes and `.seams/<issue>/records/ledger.jsonl` are byte-identical before and after (shasum compare, matching the non-mutation assertion at `tests/seams-record-scenarios.sh:1012-1016`).
- `scenario_approval_flag_author_reserved_key` — `seams plan --set requires_human_approval=true` and `seams plan --list requires_human_approval=true` each exit non-zero, the message names `--requires-human`, and `.seams/<issue>/` contains no new `*-plan.md` and no `.author.*` temp file.
- `scenario_approval_flag_typed_defaults` — CLI-composed front matter stays typed and byte-compatible: `seams plan --tier 3` writes `requires_human_approval: true`, `--tier 1` writes `false`, `--tier 1 --requires-human` writes `true`; each written value has tag `!!bool` under `yq --front-matter=extract`, and each authored artifact passes `seams matter --check`.
- `scenario_approval_flag_scope_lint` — a `seam_scope` omitting the field still passes (guarding the `tests/seams-route-scenarios.sh:123` contract), and the same scope with `requires_human_approval: "false"` fails.

Existing suites must pass with unmodified expectations: `tests/seams-record-scenarios.sh` (notably `scenario_matter_check` at `:972` and the `write_plan` fixture at `:143`), `tests/seams-slot-scenarios.sh` (`:118`, `:399`, `:425`), `tests/seams-author-scenarios.sh`, `tests/seams-route-scenarios.sh`.

Verification commands:

```bash
bash -n bin/seams.sh
shellcheck bin/seams.sh tests/seams-matter-scenarios.sh
bash tests/seams-matter-scenarios.sh
bash tests/run-all-scenarios.sh
./install.sh && git status --porcelain
```

Slow-path verification is not recommended: this repository has no browser or service e2e path, and `tests/run-all-scenarios.sh` is already the full suite.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| `True`/`TRUE` accepted as a valid `!!bool` | A Tier 3 artifact silently skips the human gate at `bin/seams.sh:1832` — the exact failure VAL-001 exists to prevent | Agent must confirm with user | Addressed: canonical lowercase spelling required; `scenario_approval_flag_matrix` covers `True` and `TRUE` |
| Check placed after the `seam_scope` early return | `seam_scope` keeps having no rule, failing acceptance criterion 1 | Agent may decide | Addressed: hoisted above the `artifact` dispatch in both validators, with the `!!map` precondition already satisfied |
| A rejected `seams record` leaves a partial ledger line | Corrupt append-only ledger; digest binding becomes unverifiable | Agent must check instructions | Addressed: `validate_record_artifact` runs at `bin/seams.sh:2206`, long before `record_append` at `:2094`; `scenario_approval_flag_record_atomicity` asserts the ledger is byte-identical |
| A rejected `seams plan` leaves a `.author.XXXXXX` temp in `.seams/<issue>/` | Artifact directory litter; `seam_plan_file` glob is `[0-9]*` so no false match, but the residue confuses operators | Agent may decide | Addressed: the reserved-key guard fires in the argument loop before `mktemp` at `bin/seams.sh:2696` |
| Diagnostic text diverges between the lint and the record path | Agents learn one message and cannot match the other; the two validators already drifted once (`bin/seams.sh:1797` vs `:3060`) | Agent may decide | Addressed: the sentence is produced only by `approval_flag_finding`; callers add only their own `FAIL`/`ERROR` prefix |
| A real project artifact in the wild carries a quoted value | That project's `seams state` starts failing until the artifact is hand-fixed | Agent must confirm with user | Open question for the human gate: no migration is permitted by criterion 4, so the accepted remedy is the one-line diagnostic naming the tag; the changelog entry must call this out |
| `build/` regenerated with `./build.sh` instead of `./install.sh` | `manifest.txt` and `checksums.txt` go stale and remote installs fail verification at `install.sh:171-176` | Agent must check instructions | Addressed: `./install.sh` pinned, with the expected nine-line `checksums.txt` delta and unchanged 81-entry `manifest.txt` as the check |

## Dependencies

- `docs/plans/2026-08-01-validation-contracts.md` does not exist in this checkout. It must exist, be registered with `seams set plan`, and carry current reviewer + human approvals in the ledger before implementation records are legal for this seam.
- `yq` v4 with `tag` support on the `PATH` — already a hard requirement of every scenario suite (`tests/seams-record-scenarios.sh:11`) and of `fm_get` itself.
