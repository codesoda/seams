---
artifact: master_plan
issue: GH-88
title: "Hardening round 1: post-GH-75 earned backlog"
created_by: master_planner
created_at: "2026-08-25"
---

# Hardening round 1: post-GH-75 earned backlog

- **Issue:** [#88](https://github.com/codesoda/seams/issues/88) — *Hardening round 1: post-GH-75 earned backlog (first babysat seams-on-seams run)*
- **Date:** 2026-08-25
- **Verified against:** `feat/gh88` @ `e7efde7` (worktree off `origin/main`) — prefer symbol names over line numbers.

## Overview / Problem

The GH-75 v1 stack (#77/#86/#87) shipped saved workflows, workflow breadcrumbs
and the t1 micro-audit. Three independent evidence sources then produced a
concrete defect list: the GH-75 independent audit (advisories 3–6), the live
exit-criteria drives that seeded `tools/fixture-drive/`, and the GH-82 incident
on the antiburn GH-70 seam. Each item below is a measured harm, not a
speculation.

Two harms dominate. First, the CLI tells operators to record things the stage
machine refuses (GH-82: the operator followed `tree binding: legacy (no tree
hash) — stale; record a fresh verified` into `(no records are legal for this
artifact right now)`; ~6 wasted agent rounds, two destroyed report paths).
Second, the shipped workflows spend real money on work the ledger already
proves done (drive C: $1.08, mostly re-running Phase 0 and the t1 report check
on an R14 relaunch).

Two further defects surfaced during the first live 0.5.0 adoption and were
appended to this round by the operator as CH-009 (GH-90: a relaunch bakes the
new routing but not the workflows it routes to) and CH-010 (GH-91: a
`CONFLICTING` PR can never start CI, and ci-watch reports that as a CI error).

This is also the first seams-on-seams round: the coordinator routes t1/t2 seams
through the shipped `seam-t1`/`seam-t2` workflows, and each merged CLI/workflow
change gets a `tools/fixture-drive/` row.

## Goals

- No SEAMS surface ever suggests a `seams record` invocation the stage machine
  will refuse.
- A legacy-bound in-flight `verified` regains currency without re-executing the
  verification command.
- The reflection tail is structural in the shipped workflows, not a prompt rule
  the coordinator can forget, and an actual reflector dispatch is observable.
- An R14 relaunch skips Phase 0 and the t1 report check when the ledger already
  proves them, without breaking R5 brief injection.
- `seams build` installs workflows even when the agent bake fails.
- The shipped R15/R16 wording, and GH-75's own requirement text, match shipped
  behavior.
- `tools/fixture-drive/` has a runbook a fresh operator can follow.
- The `pi -p` foreground-workflow hang is retested on the updated fork and
  either closed or filed upstream with repro logs.
- Every `seams` entry path that re-bakes agents for the coordinator installs the
  same dependency set, so a relaunch can never route to a workflow the runtime
  cannot resolve.
- A conflicting PR is named as conflicting immediately, instead of masquerading
  as a CI failure after ci-watch's grace window.

## Current State (evidence)

Single-binary Bash CLI: `bin/seams.sh` (~10.8k lines). No separate modules.

**Legal-records matrix and remediation emitters (CH-001).**
`bin/seams.sh:legal_records` is the single stage → legal-record matrix; its
header comment already claims "All read surfaces (`seams state`, rejection
messages) and the write surface (`seams record` legality) consume this one
function". `bin/seams.sh:print_legal_records` formats it; `cmd_record` rejects
illegal outcomes and then prints it. But two remediation surfaces are
hand-written in parallel and consume nothing from the matrix:

- `bin/seams.sh:cmd_record_show` hardcodes `tree binding: legacy (no tree hash)
  — stale; record a fresh verified` (and the `stale (staged/cumulative tree
  changed since this run)` twin). GH-82 occurrence 1 followed exactly this
  string into a refusal.
- `bin/seams.sh:run_state` carries a per-stage `next_action=` case arm for every
  stage (`scope_open`, `t1_fix`, `report_blocked`, `implementation_revision`,
  …) — a second table maintained by hand beside `legal_records`. `run_state`
  does call `print_legal_records` for the "Legal Records" block, so the two
  blocks in one `seams state` output can disagree.
- `cmd_handoff` and the evidence validators (`slot_evidence_adopt`,
  `verified_evidence_findings`) also emit imperative "re-run …" text.
- `print_legal_records` already has the no-escape case:
  `(no records are legal for this artifact right now)` — it states the fact but
  names no recovery.

#83 (`scenario_report_blocked_recovery` in `tests/seams-record-scenarios.sh`)
made the GH-82 trap recoverable: the plan falls through to
`implementation_resume`, where a fresh tree-bound `verified` is legal. The
remediation text was explicitly left open ("fix 4 … still open in #82").

**Evidence/tree binding (CH-002).** All in `bin/seams.sh`:
`lc_impl_verified_current` (a `verified` is current iff its recorded
`tree_hash` equals the current staged/cumulative tree; a record with no
`tree_hash` is stale in flight but keeps shipped seams intact),
`seam_verified_current` (coverage across plan *or* report),
`seam_verified_for_tree` (the commit gate — comment: "legacy records (no tree
hash) never match"), `seam_verified_citation`, and `staged_tree_hash` /
`commit_tree_hash` / `seam_tree_hash`. Existing coverage:
`tests/seams-treebinding-scenarios.sh:scenario_legacy_records_migration`
asserts both halves (stale in flight, shipped stays shipped).

Relevant surprise: the non-slot `verified` path in `cmd_record` validates
`--evidence` only for *form* (`verified_evidence_findings`: capture header,
`exit: 0`, matching `seam:`, no slot provenance). It does not require the
evidence run to be recent. So re-recording `verified` with the *existing*
legacy run-id already appends a fresh tree-bound record. The gap is
discoverability and a documented one-step path, not a missing capability —
which is why CH-002 collides with CH-001.

**Saved workflows (CH-003, CH-004, CH-006).** Source: `template/workflows/seam-t1.json`,
`template/workflows/seam-t2.json`, `template/workflows/settings.json`. All
three are listed in `manifest.txt` (lines 114–116) and shipped verbatim —
`build.sh` renders only `build/pi/agents/*.md`, so a workflow edit changes
`manifest.txt`/`checksums.txt`, not `build/`. `bin/seams.sh:bake_workflows`
plain-copies them into `<project>/.pi/workflows/saved/`.

- Declared phases today: `seam-t1` = Brief, Implement, Verify, Report, Handoff,
  Micro-Audit; `seam-t2` = Brief, Implement, Verify, Report, Adversarial Pass,
  Fix, Handoff. **Neither declares a reflection phase** (CH-003). Reflection
  lives only as coordinator prose: `template/pi/agents/coordinator.md`
  §"Reflect & refine (post-handoff, never on the critical path)" — launch
  `seam-reflector` in background, then `seam-refiner`. GH-75 R4's own evidence
  is that this prompt-driven channel never fired in the GH-33 dogfood.
- Phase 0 (`phase('Brief')` + the `hint+packet brief` launch) runs
  unconditionally in both scripts: no `idem(...)` guard, unlike Implement /
  Verify / Report / Handoff which each open with
  `seams workflow ff --seam <id> --phase <kind>` (CH-004). `seam-t1`'s Report
  phase launches a `t1 report check` agent whose expected answer is always
  "skipped: t1 tier matrix: no report document owed" — a paid agent turn for a
  constant. `bin/seams.sh:workflow_ff` accepts only
  `--phase implement|verify|report|review|handoff`; there is no `brief` kind.
  Phase 0 also produces `briefBlock`, injected into every later prompt (R5), and
  captures the `run_id` from `seams workflow launched` — so skipping it must
  still yield a brief and a run id.
- **Nothing today can prove a relaunch is the same launch** (CH-004).
  `bin/seams.sh:workflow_launched` defines the flight plan as `{run id,
  workflow name, declared phases}` and persists exactly
  `schema_version,issue,event,run_id,workflow,phases,recorded_at`; its conflict
  check compares only `[workflow, phases]`, and it states "a relaunch is a NEW
  run". `tier`, `packet` and `overrides` are never recorded, so identical-args
  equality is not decidable from the ledger. `workflow_ff` takes only `--seam`
  and `--phase`, and `ff_phase_current` maps phase kinds to durable *stages* —
  it has no notion of a run's inputs. `workflow_result_copy` persists the
  returned payload at `records/workflows/<run-id>.json`; the Phase-0 brief is
  not in it, so no artifact exists to reinject for R5.
- R15/R16 wording (CH-006). GH-75 R15: "Each saved workflow's final phase is the
  seam-github handoff". GH-75 R16: "The t1 saved workflow ends with one
  small-tier … audit agent". Shipped behavior is handoff → micro-audit. In-repo
  surfaces carrying the wording: `template/workflows/seam-t2.json` comment
  `// ── Handoff (R15): final phase — …` (correct for t2),
  `template/workflows/seam-t1.json` comment `// ── Handoff (R15): …` plus its
  `description` ("stacked draft-PR handoff, then the R16 micro-audit
  backstop"), and `template/pi/agents/coordinator.md` (t1 lane: "then commit +
  draft-PR handoff — and ends with the R16 micro-audit"). The requirement prose
  itself lives only in the GH-75 issue body, not in the repo.

**`cmd_build` ordering (CH-005).** `bin/seams.sh:cmd_build` calls
`bake_agents` first, then `git_local_ignore_global`, then (guarded on
`template/workflows` existing) `bake_workflows` + `bake_workflow_settings`.
`bake_agents` → `render_file` → `render_canonical_file`/`render_cycle_die` →
`render_die`, which is `exit 1` in the main shell (`bin/seams.sh` runs under
`set -euo pipefail`). A single bad include therefore kills the process before
any workflow is installed, though agents and workflows are independent
artifacts. Coverage: `tests/seams-workflows-scenarios.sh` (`run_build` helper)
asserts install + pruning of `.pi/workflows/saved`, not failure independence.

**fixture-drive (CH-007).** `tools/fixture-drive/`: `README.md`,
`make-fixture.sh` (owns `FIXTURE_VERSION`), `prep-ledger.sh`, `drive.sh`,
`collect.sh`, `fixture-src/`, `stub/gh`, `results/README.md`,
`results/results.jsonl` (4 rows). The README already carries the freezing rule
and a "Reading a row" paragraph; `results/README.md` carries the row schema and
comparability rules. Nothing under `docs/` mentions fixture-drive, and nothing
in `manifest.txt` ships `docs/` or `tools/`.

**`pi -p` hang (CH-008).** `tools/fixture-drive/drive.sh` documents and works
around it: "the pi turn can outlive the workflow; the breadcrumb is truth, so
we key shutdown off it" — it backgrounds `pi -p --no-session`, polls
`records/workflows.jsonl` for `"event":"completed"`, grants a 90s grace, then
`kill`/`kill -9`. That watchdog is the live repro harness.

**Bake call-site drift (CH-009).** Four paths bake for the coordinator and
three disagree about what "up to date" means:

- `bin/seams.sh:cmd_build` — `bake_agents`, then (guarded on
  `template/workflows`) `bake_workflows` + `bake_workflow_settings`.
- `bin/seams.sh:setup_pi_agents` (provisioning) — `bake_workflows` and
  `bake_agents`, but **no** `bake_workflow_settings`.
- `bin/seams.sh:run_state`'s `rebuild=true` auto-path — `bake_agents` +
  `bake_workflows`, **no** settings.
- `bin/seams.sh:run` (bare `seams`, immediately before `run_coordinator`) —
  `bake_agents` only. Its comment states the invariant it is defending: "so the
  coordinator always launches up-to-date specialists".

Since #79 the saved workflows and their settings *are* part of what the
coordinator launches, so that invariant moved and three call sites did not.
Live evidence (GH-90): the first 0.5.0 relaunch of an existing project re-baked
`.pi/agents` with the new t1/t2 → `workflow('seam-t2', …)` routing while
`.pi/workflows/saved/` did not exist, so the first t2 launch would have resolved
nothing. Workaround today is a manual `seams build` before relaunching.
`bake_workflows` prunes only names in its `.seams-owned` sidecar manifest, so
project-added workflows are never touched; `bake_workflow_settings` is
set-when-absent and never overwrites a user's settings file. Coverage:
`tests/seams-workflows-scenarios.sh:run_build` drives the `cmd_build` path only.
`tests/seams-record-scenarios.sh:scenario_rebuild_setting_and_state_bake` already
drives `seams state` with `rebuild=true` and asserts the agent re-bake
(`baked agents/coordinator.md`, the baked file on disk, and idempotence on a
second run) — so the `rebuild=true` path is covered **for agents only**. No
scenario covers the bare-entry path, and no scenario asserts saved workflows or
workflow settings on any re-bake path.

**Conflicting-PR detection (CH-010).** `bin/seams.sh:cmd_ci_watch` prints one
`CI_RESULT pr=<n> status=<green|failing|timeout|error>` line (returns 0/1/2/3)
and never queries `mergeable`/`mergeStateStatus`. GitHub runs no `pull_request`
workflows for a conflicting PR — no test-merge commit, so no check suite ever
registers. The polling loop then sees no pending rows and a non-zero `gh` rc,
tolerates that inside `grace=300`, and finally prints `status=error` carrying
the raw first line of `gh` output. Live evidence (GH-91): antiburn GH-70 seam
0008 sat at handoff with `mergeStateStatus: DIRTY`, zero check suites on the
recorded commit, and a `status=error` that read as "CI broke" when the truth was
"CI can never start until the base is merged". On the handoff side,
`bin/seams.sh:resolve_handoff_pr` proves range ownership through
`gh api repos/<repo>/compare/…` and carries exactly `number,url,state,head_ref,
head_oid,base_ref,base_oid` into the `HANDOFF_PR_*` fields; `cmd_handoff`'s
`routing_status`/`next_action` case arms have no unmergeable branch. Coverage:
no suite exercises `cmd_ci_watch` at all (`grep -rn ci-watch tests/` is empty);
the reusable fake-`gh`-on-PATH pattern is
`tests/seams-entry-scenarios.sh:write_gh_stub`. Downstream prompt surface:
`template/pi/agents/seam-github.md` enumerates the four statuses and maps
`timeout`/`error` to `ci_inconclusive`.

**Tests / CI.** `tests/run-all-scenarios.sh` runs every `tests/seams-*-scenarios.sh`
hermetically against `bin/seams.sh` with `SEAMS_NO_DAEMON=1`; no install needed.
`.github/workflows/ci.yml` runs `bash -n bin/seams.sh install.sh build.sh
bin/gen-manifest.sh tests/*.sh`, then `tests/run-all-scenarios.sh`, then the
Rust/seamsd/router/web-UI jobs (untouched by this plan).

## Desired End State

- Every **`seams record` suggestion** a SEAMS surface prints is derived from
  `legal_records` for the artifact's current stage, or the surface explicitly
  states that no legal record exists and names the single recovery. `seams
  state`'s `next_action` and its "Legal Records" block cannot disagree.
  Non-record advice (`seams verify`, `seams handoff`) stays hand-written and is
  out of CH-001's authority — see Locked Decision 1.
- A seam whose only `verified` is legacy-bound is refreshed by one documented,
  ledger-legal step that reuses the intact evidence file; the commit gate's
  tree-equality rule is unchanged.
- Both shipped workflows run the **canonical total order** of Locked Decision 4:
  Handoff is the last shipping phase, then (t1 only) the advisory Micro-Audit,
  then Reflection as the terminal advisory phase in both. Reflection observably
  dispatches the reflector and never gates the payload.
- Relaunching either workflow with a proven-identical durable input binding does
  not pay for Phase 0 or the t1 report check, and every later prompt still
  receives an R5 brief and a valid run id.
- `seams build` installs workflows and settings even when agent baking fails,
  and reports both outcomes.
- Shipped wording *and the GH-75 requirement text* state that one total order,
  with no surviving "final phase is the handoff" claim.
- `docs/` has a fixture-drive runbook: when to drive, how to read a row, when
  `FIXTURE_VERSION` must bump.
- CH-008 ends as a findings report, plus an upstream issue link if the hang
  reproduces.
- Every path that re-bakes for the coordinator installs the same set — agents,
  saved workflows, workflow settings — with identical semantics, so no entry
  path leaves the routing pointing at an absent workflow.
- `seams ci-watch` returns immediately on a conflicting PR with a status
  distinct from `error` and `timeout`, naming the safe recovery; `seams handoff`
  surfaces the PR's mergeability in its packet so routing states the base merge
  instead of leaving the discovery to ci-watch.

## Locked Decisions

1. **`seams record` suggestions are derived; other advice is not.** One matrix
   (`legal_records`) feeds both the legality check and every operator-facing
   *record* suggestion. A stage→record matrix cannot derive advice in other
   command domains, so the `seams verify` and `seams handoff` remediation in
   `verified_evidence_findings`, `slot_evidence_adopt` and `cmd_handoff` stays
   hand-written and outside CH-001's scope. Rationale: GH-82's harm was two
   *record* tables disagreeing; inventing a cross-domain authority is scope this
   round has no evidence for.
2. **No stage-legality or gate-acceptance change in this round.** CH-001 changes
   text only. If a seam concludes the honest fix requires a new legal record at
   a stage, or a change to what the commit gate accepts, it stops and forces
   re-planning as a t3 item — never an in-seam workaround. Rationale: #83
   already made the trap recoverable; reopening GH-82's stage-machine design is
   a different, larger change.
3. **The commit gate keeps strict tree equality.** `seam_verified_for_tree`
   continues to reject records with no `tree_hash`; "cheap" means reusing the
   existing evidence file to write a real tree-bound record, never
   grandfathering an unbound record into coverage. Rationale: execution
   integrity (#60) is the whole point of the binding.
4. **One canonical total order, with Reflection terminal and advisory.**
   `seam-t1`: Brief → Implement → Verify → Report → **Handoff** → Micro-Audit →
   **Reflection**. `seam-t2`: Brief → Implement → Verify → Report → Adversarial
   Pass → Fix → **Handoff** → **Reflection**. Handoff is the last *shipping*
   phase in both (this is what GH-75 R15 means); Micro-Audit and Reflection are
   advisory tails that never gate the payload and whose failure is at most an
   `advisory` entry — the shipped micro-audit failure branch in `seam-t1.json`
   is the precedent. Rationale: GH-75 R4/R15/R16 and the #64 never-blocking
   rule, stated once so FR-6, FR-9, CH-003 and CH-006 cannot drift apart.
5. **Fast-forward answers come from the ledger via `seams workflow ff`.** A
   phase is skipped only on a CLI-issued fast-forward answer with a citation;
   workflow scripts never decide currency themselves. Rationale: R14's
   ledger-is-the-checkpoint rule, and the existing `idem(kind)` contract.
6. **`template/` is source; `build/` is generated.** Any seam touching
   `template/**` runs `SEAMS_HOME=/tmp/seams-throwaway
   SEAMS_BIN_DIR=/tmp/seams-throwaway/bin ./install.sh` and commits the
   regenerated `build/`, `manifest.txt` and `checksums.txt` in the same commit
   (`AGENTS.md` §"Editing agent prompts" and §"Testing a build without
   replacing the live install").
7. **CH-008 is a research seam, not implementation.** `seam_kind: research`
   report, `research|started` → `research|complete`; no code work is
   manufactured from it. Rationale: its deliverable is a finding plus a
   conditional upstream filing.

## Invariants & Constraints

- **Never hand-edit `build/`, `manifest.txt` or `checksums.txt`** — regenerate
  via `./install.sh` (`AGENTS.md`).
- **Agents and CI always override `SEAMS_HOME`/`SEAMS_BIN_DIR`** when running
  `./install.sh`; a bare run replaces the user's live install and destroys the
  single `~/.seams/.previous` rollback generation (`AGENTS.md` §"Testing a build
  without replacing the live install").
- **Scenario suites stay hermetic**: they run `bin/seams.sh` directly with
  `SEAMS_NO_DAEMON=1` and need no install (`AGENTS.md`; `tests/run-all-scenarios.sh`).
- **Human-facing standards duplicated under `docs/` are updated alongside their
  `template/shared/` partial** (`AGENTS.md`).
- **The ledger is append-only**; no seam rewrites or migrates existing records.
- **Workflow JSON stays a valid saved workflow**: `.name` matches the filename
  stem, `.location == "project"`, `.script` starts with `export const meta =`,
  and the file is in `manifest.txt` (asserted by
  `tests/seams-workflows-scenarios.sh`).
- **Workflows never wait for humans** — every exit path returns a structured
  payload (GH-75 §2 hard rule, encoded in both scripts' `payload()`).
- **t1 micro-audit findings stay advisory** — no auto-opened rounds
  (`template/pi/agents/coordinator.md`; GH-75 R16).
- **Version/CHANGELOG**: user-facing changes append to `[Unreleased]` in
  `CHANGELOG.md`; a release bump is a separate commit per `AGENTS.md`
  §"Versioning and releases" and is out of scope here.
- **Worktree discipline**: all work happens in this worktree; the main checkout
  stays untouched (issue process contract).

## Definition of Done (applies to every seam)

- `tests/run-all-scenarios.sh` exits 0 (the whole suite, not just the touched
  one) and `bash -n bin/seams.sh install.sh build.sh bin/gen-manifest.sh tests/*.sh`
  passes — these are the CI gates.
- Any behavior change adds or extends a scenario assertion in the suite that
  owns the surface; a string-compared check that never exercises the path is a
  micro-audit blocker by construction.
- A `template/**` touch commits the regenerated `build/`, `manifest.txt` and
  `checksums.txt` in the same commit (Locked Decision 6).
- User-facing changes get a `CHANGELOG.md` `[Unreleased]` entry.
- Where a scope area names an out-of-repo observable (the GH-75 issue body in
  CH-006), the **seam's `seam-github` agent** owns that edit and the seam's
  verification cites the `gh` command proving it.
- The seam ships as a stacked PR per the **Stacked PR Naming & Description
  Standard**, with the base PR's stack list refreshed.
- Every merged CLI or workflow change appends one `tools/fixture-drive/` row to
  `results/results.jsonl` via `collect.sh --append` (issue exit criterion).

## Patterns & Utilities to Reuse

- `bin/seams.sh:legal_records` / `print_legal_records` — the matrix and its
  formatter; extend rather than duplicate.
- `bin/seams.sh:slot_evidence_pin` / `slot_evidence_adopt` /
  `verified_evidence_findings` — the existing evidence resolve-validate-adopt
  pattern for anything reusing an evidence file.
- `bin/seams.sh:bake_agents` / `bake_workflows` — the sidecar-manifest
  install+prune pattern (`.seams-owned`).
- The `idem(kind)` prompt block in both workflow scripts — the canonical
  ledger-first fast-forward instruction; `workflow_ff` is its CLI half.
- The micro-audit failure branch in `seam-t1.json` — the shipped precedent for
  an advisory phase that cannot fail the run.
- Scenario helpers in `tests/seams-treebinding-scenarios.sh` (`make_repo`,
  `approve_master`, `write_plan`, `stage_and_verify`, `record`, `state_field`)
  and `tests/seams-record-scenarios.sh` (`expect_record_fail`, `record_out`).

## Functional Requirements

- **FR-1:** Every operator-facing remediation string naming a `seams record`
  invocation must be derived from `legal_records` for the artifact's current
  stage. Remediation in other command domains (`seams verify`, `seams handoff`)
  is out of scope (Locked Decision 1).
- **FR-2:** When no legal record exists for an artifact, the surface must say so
  and name the single available recovery.
- **FR-3:** `seams state`'s `next_action` must never contradict the same
  output's "Legal Records" block.
- **FR-4:** An in-flight seam whose only `verified` is legacy-bound must regain
  currency in one documented, ledger-legal step that reuses the intact evidence
  file, without re-executing the verification command.
- **FR-5:** The commit gate must continue to reject `verified` records carrying
  no `tree_hash`.
- **FR-6:** `seam-t1` and `seam-t2` must each declare Reflection as the terminal
  phase of Locked Decision 4's total order, must observably dispatch the
  reflector when reached, and must leave the returned payload status unchanged
  whatever that dispatch returns.
- **FR-7:** A relaunch whose durable input binding is proven identical must not
  re-execute Phase 0 or the t1 report check, and must still supply an R5 brief
  and a valid run id to every later phase.
- **FR-8:** `seams build` must install workflows and workflow settings even when
  agent baking fails, and must report both outcomes.
- **FR-9:** Shipped wording (workflow scripts, coordinator prompt, changelog)
  **and the GH-75 requirement text** must describe exactly Locked Decision 4's
  total order, with no surviving claim that the handoff is a workflow's final
  phase.
- **FR-10:** `docs/` must contain a fixture-drive runbook covering when to
  drive, how to read a row, and when `FIXTURE_VERSION` must bump.
- **FR-11:** The `pi -p` foreground-workflow hang must be retested on the
  updated fork and either recorded as resolved or filed upstream with the drive
  logs as repro.
- **FR-12:** Every `seams` entry path that re-bakes agents for the coordinator
  must also install the saved workflows and workflow settings, with identical
  semantics across paths.
- **FR-13:** `seams ci-watch` must detect a conflicting PR before it watches and
  return at once with `status=unmergeable` in its `CI_RESULT` line and new exit
  code **4** (0/1/2/3 are taken by green/failing/timeout/error per the ci-watch
  help text in `bin/seams.sh`), with detail text naming the actual base ref —
  `PR conflicts with <base>; pull_request workflows cannot run — merge the base
  branch into the head (never rebase/force-push a recorded commit), then re-run
  ci-watch`. `seams handoff` must surface the PR's mergeability in its packet as
  a named field (`pr.mergeable`, plus a merge-state field if one is needed),
  mapping GitHub's UNKNOWN/null to "not proven conflicting" — never a failure and
  never `unmergeable` — and must use `routing_status=merge_base_required` to
  distinguish base-merge-required from watch-ready.

## Scope Areas (backlog — NOT seams)

Ordering is a dependency hint. Collisions are stated as facts; the seam scoper
chooses seam boundaries.

- [ ] **CH-001 (t2) — No surface suggests an illegal `seams record`.**
  Acceptance: `cmd_record_show`'s binding lines and `run_state`'s `next_action`
  arms derive their suggested **record** commands from `legal_records`; a stage
  with no legal record states that and names the recovery; a scenario reproduces
  GH-82 occurrence 1 (legacy-staled in-flight seam) and asserts that every
  record command printed by `record --show` and `state` is accepted by `seams
  record`. Non-record advice is untouched (Locked Decision 1); a seam that finds
  the fix needs new stage legality stops per Locked Decision 2. Likely touches: `bin/seams.sh:cmd_record_show`, `bin/seams.sh:run_state`,
  `bin/seams.sh:print_legal_records`, `tests/seams-record-scenarios.sh`,
  `tests/seams-treebinding-scenarios.sh`. (Refs: FR-1, FR-2, FR-3)

- [ ] **CH-002 (t2) — Legacy-binding refresh is cheap.** Acceptance: a seam
  whose only `verified` is legacy-bound is refreshed in one step that reuses the
  intact evidence file; the step is what CH-001's derived remediation prints;
  `seam_verified_for_tree` still rejects unbound records; a scenario asserts
  both. Likely touches: `bin/seams.sh:lc_impl_verified_current`,
  `seam_verified_current`, `verified_evidence_findings`, `cmd_record`,
  `tests/seams-treebinding-scenarios.sh:scenario_legacy_records_migration`.
  **Collision:** CH-001 owns the same remediation surface, and the discovery
  above suggests the mechanism may already exist and only need a named path plus
  a test. CH-001 is the dependency — its derived text is what CH-002's step is
  printed by. (Refs: FR-4, FR-5)

- [ ] **CH-003 (t2) — Structural reflection tail.** Acceptance: both workflow
  scripts declare `meta.phases` exactly as Locked Decision 4 states, with
  Reflection terminal; reaching Reflection observably dispatches the reflector
  (a launch the run's breadcrumb or result artifact records — a declared phase
  that dispatches nothing does not satisfy this, which is the GH-33 failure this
  item exists to prevent); a forced failure of that dispatch leaves the returned
  payload status unchanged; the coordinator prompt's reflect section states
  which side now owns reflector launch and which owns refiner launch;
  `template/` regeneration committed per Locked Decision 6. Likely touches:
  `template/workflows/seam-t1.json`, `template/workflows/seam-t2.json`,
  `template/pi/agents/coordinator.md`, `build/pi/agents/coordinator.md`
  (generated), `manifest.txt`, `checksums.txt`,
  `tests/seams-workflows-scenarios.sh`, `CHANGELOG.md`.
  **Collision:** CH-004 and CH-006 touch the same two JSON files; CH-006 also
  touches the same t1 ordering wording. **Tier note:** escalate to t3 if the
  tail changes phase-completion or breadcrumb semantics rather than appending an
  advisory phase. (Refs: FR-6, FR-9)

- [ ] **CH-004 (t3) — Relaunch cost trim.** This item must first *define* a
  contract that does not exist today (see Current State): the **durable input
  binding** (which launch inputs — at minimum `workflow`, `seam`, `tier`,
  `packet`, `overrides` — are recorded at launch and compared on relaunch, and
  in what canonical form), **brief storage and retrieval** (where the Phase-0
  brief persists so a later run can reinject it for R5, given the run artifact
  holds only the returned payload), the **freshness rule**, and **new-run
  close-out semantics** (a relaunch is a new run id, so a fast-forwarded phase
  must still appear in the new run's `phases_skipped` with a citation naming the
  earlier run).

  **The freshness rule binds every Phase-0 input, not just launch args.** Phase
  0 reads exactly four things (both scripts' Phase-0 prompt), each of which
  stales a cached brief when it changes:
  1. **Session hints** — `seams hint list`, stored in `.seams/seams.toml` under
     `[seams].hints` and mutable at any moment by `seams hint add|rm|merge`
     (`bin/seams.sh:cmd_hint`, `hint_append`, `read_hints`). Nothing records
     their state today. Hints encode past failures and exist to be injected
     (R5), so reusing a brief across a changed hint buffer reintroduces the
     exact bug the hint system prevents.
  2. **The verification packet** — `seams diff <seam> --packet`, whose currency
     token is the packet's binding hash; staged code changes move it.
  3. **`seams state`** — the seam's durable stage, focus artifact and legal
     records; every appended ledger record can move it.
  4. **Launch args** — `{issue, seam, tier, packet, overrides}`. `packet` here
     is the caller-supplied string injected into `ctx`, not a file read.

  The scope and plan artifacts are **not** separate inputs: Phase 0 never opens
  them, reaching the brief only through (2) and (3), so binding stage plus focus
  artifact digest covers them. Nothing else Phase 0 reads is mutable.

  Acceptance: that contract is written down and implemented; on a relaunch with
  a proven-identical binding, Phase 0 and the t1 Report phase launch **no agent**
  and appear in `phasesSkipped` with a citation; every later phase still
  receives a non-empty brief and a valid run id; a mismatched launch-arg binding
  does not fast-forward; **a mutated hint buffer with identical launch args
  regenerates the brief and records no skip** (the named negative test); a
  moved packet binding hash or changed durable stage likewise regenerates; and
  **a legacy breadcrumb carrying no binding never satisfies freshness — it
  fails closed and regenerates**, asserted as a test rather than left to
  implementation inference. Likely touches:
  `bin/seams.sh:workflow_launched`, `workflow_completed`, `workflow_ff` /
  `ff_phase_current` (no `brief` phase kind exists), `workflow_result_copy`,
  `template/workflows/seam-t1.json`, `template/workflows/seam-t2.json`,
  `tests/seams-workflow-run-scenarios.sh` (`scenario_launch_breadcrumbs`,
  `scenario_completion_breadcrumbs`, `scenario_fast_forward_checks`),
  regenerated `manifest.txt`/`checksums.txt`, `CHANGELOG.md`. **Tier note:** the
  issue proposes "t1/t2" and the first pass of this plan said t2; both were
  wrong. This changes the public launch-breadcrumb and fast-forward contracts
  that seamsd and every workflow read, so it is **t3** — full ceremony, human
  gate. **Collision:** CH-003 and CH-006 touch the same two JSON files.
  (Refs: FR-7)

- [ ] **CH-005 (t2) — `seams build` step independence.** Acceptance: with a
  deliberately broken agent source, `seams build` still installs
  `.pi/workflows/saved/*.json` and `.pi/workflows/settings.json`, reports the
  agent failure, and exits non-zero; a scenario asserts it. Likely touches:
  `bin/seams.sh:cmd_build`, `bake_agents`, `render_file`/`render_die`,
  `tests/seams-workflows-scenarios.sh`. **Tier note:** the issue proposes t1;
  this changes a CLI command's failure semantics and needs a new scenario, so
  t2. (Refs: FR-8)

- [ ] **CH-006 (t1) — Resolve the R15/R16 wording contradiction.** Acceptance:
  (a) every in-repo surface states Locked Decision 4's total order with no
  surviving "final phase is the handoff" claim, and (b) the GH-75 issue body —
  the origin of the contradiction, line 186 "Each saved workflow's final phase
  is the seam-github handoff" against §R16 — carries the correction, either as
  an edited R15 or an explicit superseding clarification comment that R15 names.
  Verification: `gh issue view 75 --json body --jq .body | grep -nE 'final
  phase'` returns no uncorrected claim, plus a `grep` over the in-repo surfaces;
  the issue-body edit is owned per Definition of Done. `template/` regeneration
  committed per Locked Decision 6. Likely touches:
  `template/workflows/seam-t1.json` (`description` + Handoff comment),
  `template/workflows/seam-t2.json` (Handoff comment),
  `template/pi/agents/coordinator.md`, `build/pi/agents/coordinator.md`
  (generated), `manifest.txt`, `checksums.txt`, `CHANGELOG.md`, and the GH-75
  issue body. **Collision:** CH-003 and CH-004 touch the same two JSON files,
  and CH-003 owns the same ordering wording. (Refs: FR-9)

- [ ] **CH-007 (t1) — fixture-drive runbook page.** Acceptance: a `docs/` page
  covers when to run a drive, how to read a `results.jsonl` row, and when
  `FIXTURE_VERSION` must bump; `tools/fixture-drive/README.md` links it and the
  two documents do not disagree. Likely touches: new `docs/*.md`,
  `tools/fixture-drive/README.md`, `tools/fixture-drive/results/README.md`.
  No `template/` touch, so no `install.sh` regeneration. (Refs: FR-10)

- [ ] **CH-008 (spike, `seam_kind: research`) — Retest the `pi -p`
  foreground-workflow hang.** Acceptance: a research report records the retest
  on the updated pi-dynamic-workflows fork (3.7.0 + project-local settings)
  with the drive log evidence, and states either "resolved — watchdog may be
  simplified" or an upstream issue link with the repro. No code change is
  produced by this item. Likely touches: `.seams/GH-88/` research report only;
  the repro harness is `tools/fixture-drive/drive.sh`. (Refs: FR-11)

- [ ] **CH-009 (t2) — Bake call sites agree on what the coordinator depends
  on.** Acceptance: every path that re-bakes for the coordinator (`cmd_build`,
  `setup_pi_agents`, `run_state`'s `rebuild=true`, the bare-`seams`
  pre-`run_coordinator` re-bake) installs agents, saved workflows and workflow
  settings with identical semantics; a relaunch-shaped scenario provisions a
  project with no `.pi/workflows`, drives the bare-entry bake path, and asserts
  both `saved/*.json` and `settings.json` land; the existing rebuild-flow
  scenario in `tests/seams-record-scenarios.sh`
  (`scenario_rebuild_setting_and_state_bake`, which asserts agents only today) is
  extended to assert saved workflows and settings on the `rebuild=true` path,
  plus `bake_workflow_settings`'s set-when-absent rule and idempotence on a
  second `seams state`; `bake_workflows`' manifest-scoped pruning still holds
  through the widened paths; the manual `seams build` workaround is no longer
  needed before a relaunch. Likely touches: `bin/seams.sh:cmd_build`,
  `setup_pi_agents`, `run_state`, `run`, `bake_workflows`,
  `bake_workflow_settings`, `tests/seams-workflows-scenarios.sh`,
  `tests/seams-entry-scenarios.sh`, `tests/seams-record-scenarios.sh`,
  `CHANGELOG.md`. **Collision:** CH-005
  changes `cmd_build`'s failure semantics on the same bake sequence, and GH-90
  suggests fixing both in one seam. That is a carving input, not a mandate —
  the seam scoper decides the boundary. (Refs: FR-12)

- [ ] **CH-010 (t2) — Conflicting PRs are named upfront.** Acceptance: three
  gh-stub scenarios pin the contract. (a) `CONFLICTING`/`DIRTY`: `seams ci-watch`
  returns before any polling or grace wait, prints `status=unmergeable` in its
  `CI_RESULT` line, exits **4**, and its detail names the actual base ref —
  `PR conflicts with <base>; pull_request workflows cannot run — merge the base
  branch into the head (never rebase/force-push a recorded commit), then re-run
  ci-watch`. (b) `UNKNOWN`/null mergeability: treated as "not proven
  conflicting" — watching proceeds exactly as today, never `unmergeable`, never a
  failure. (c) `MERGEABLE`: behaves exactly as today. Additionally, `seams
  handoff`'s packet carries the mergeability under a named field (`pr.mergeable`,
  plus a merge-state field if needed) with the same UNKNOWN/null mapping, and
  emits `routing_status=merge_base_required` when a base merge is required rather
  than watch-ready; `template/pi/agents/seam-github.md`'s status list and
  `ci_inconclusive` mapping learn `unmergeable` in the same seam. This
  remediation is non-record advice, so it stays hand-written (Locked Decision
  1). **Constraint:** GitHub computes mergeability asynchronously, which is why
  (b) is a required scenario and not an edge note. Likely touches: `bin/seams.sh:cmd_ci_watch`,
  `resolve_handoff_pr`, `cmd_handoff`, a ci-watch scenario (new suite, or
  extending `tests/seams-entry-scenarios.sh`'s `write_gh_stub` pattern),
  `template/pi/agents/seam-github.md`, `build/pi/agents/seam-github.md`
  (generated), `manifest.txt`, `checksums.txt` per Locked Decision 6,
  `CHANGELOG.md`. (Refs: FR-13)

## Out of Scope (Non-Goals)

- Upstreaming the fork's project-local settings loader (external PR to
  QuintinShaw/pi-dynamic-workflows).
- GH-75 v2: R10 budget checkpoints, R11 judge panels, R13 router-filled
  overrides.
- Adding or removing any legal record at any stage, or otherwise reopening the
  GH-82 stage-machine design (Locked Decision 2).
- Weakening or reinterpreting the commit gate's tree equality (Locked
  Decision 3).
- Simplifying or removing `drive.sh`'s watchdog before CH-008 reports.
- Workflow-architecture work — tier-graduated in-workflow design, a
  phase-completion provability protocol, structured context transport between
  phases, and a `seams state` seam selector. That work is scoped to
  [GH-102](https://github.com/codesoda/seams/issues/102), lands after this
  round, and owns any rewrite of CH-004's Phase-0 input boundary. This plan
  keeps CH-004 at its four-input model (the CH-004 scope area is the authority)
  and adds no design phase to either workflow.
- Rust surfaces: `seamsd/`, `router/`, `extension/`, and the web UI.
- `tools/bakeoff/` and any bake-off work.
- A version bump or release cut.

## Risks & Open Questions

- **CH-002 may be nearly empty.** The non-slot `verified` path already accepts a
  prior run-id as `--evidence`. If a seam confirms the one-step refresh already
  works, the honest outcome is a documented path plus a regression test — not
  invented mechanism. Flag it rather than manufacturing code.
- **CH-001's derivation may expose stages whose only honest remediation is
  "supersede".** That is a correct output under Locked Decision 2; a seam
  tempted to add a legal record instead stops and forces re-planning as t3.
- **CH-004 may not be worth its t3 price.** The contract it must invent (durable
  input binding, brief persistence, migration) is larger than the $1.08 it
  saves per relaunch. If planning confirms that, the honest outcomes are
  deferring it to GH-75 v2 or shrinking it to the cheap half — dropping the t1
  Report phase's constant-answer agent, which needs no new contract. Surface
  that choice to the human rather than building the contract by default.
- **Workflow changes are only weakly testable in-repo.** The scenario suites
  assert JSON shape and installation, not live agent behavior; live proof comes
  from a fixture drive, which costs money and time. Plan for shape assertions
  plus one drive per merged workflow change.
- **CH-008 may not reproduce**, in which case the finding is "resolved on
  3.7.0" — a legitimate deliverable, not a failure.
- **CH-009 widens paths that currently bake less.** The bare-entry and
  `rebuild=true` paths run on every relaunch and every `seams state` with
  `rebuild=true`. A seam must confirm the widened call adds no user-visible
  cost or overwrite on those hot paths before adopting one shared helper.
- **CH-010 depends on a field GitHub computes lazily.** A seam that treats
  unknown mergeability as conflicting will fail legitimate PRs; the negative
  test for the unknown case matters as much as the `CONFLICTING` one.

## Verification Strategy & Success Metrics

- Per seam: `tests/run-all-scenarios.sh` (hermetic, `SEAMS_NO_DAEMON=1`, no
  install) plus `bash -n bin/seams.sh install.sh build.sh bin/gen-manifest.sh
  tests/*.sh` — the two CI gates that cover this plan's surfaces.
- Suite ownership: `tests/seams-record-scenarios.sh` (CH-001),
  `tests/seams-treebinding-scenarios.sh` (CH-001/CH-002),
  `tests/seams-workflows-scenarios.sh` (CH-003/CH-005/CH-006/CH-009),
  `tests/seams-entry-scenarios.sh` (CH-009's bare-entry path),
  `tests/seams-record-scenarios.sh` also owns CH-009's `rebuild=true` path — its
  existing `scenario_rebuild_setting_and_state_bake` is extended to assert saved
  workflows, settings, the set-when-absent rule and idempotence on that path —
  `tests/seams-workflow-run-scenarios.sh` (CH-004). **CH-010 owns no suite
  today** — no scenario exercises `cmd_ci_watch`, so its seam creates one or
  extends an existing gh-stub suite; naming that suite is part of its seam plan.
- `template/` touches additionally verify with
  `SEAMS_HOME=/tmp/seams-throwaway SEAMS_BIN_DIR=/tmp/seams-throwaway/bin
  ./install.sh` followed by `git status --porcelain` showing the regenerated
  `build/`, `manifest.txt` and `checksums.txt` staged in the same commit.
- End-to-end: one `tools/fixture-drive/` row per merged CLI/workflow change
  (`make-fixture.sh` → `prep-ledger.sh` → `drive.sh` → `collect.sh --append`),
  compared only within the same `FIXTURE_VERSION`.
- **Cost is informational, never a gate.** `tools/fixture-drive/README.md`
  requires N≥2 drives per data point before reading a trend, and the corpus
  holds exactly one baseline relaunch row — so no seam may claim a cost
  improvement from a single post-change row. Rows are recorded and read as
  trend data only.
- Success metrics, all deterministic: zero printed record commands rejected by
  `seams record` in the GH-82 reproduction; on a proven-identical relaunch,
  `phases_skipped` contains Brief (and the t1 Report phase) and **no agent
  launch is observed** for them in the run's transcript/usage records;
  `review_rounds` and `status` not degrading across rows at the same fixture
  version.

## Rollback / Safety

CH-001, CH-002, CH-003, CH-005, CH-006, CH-007, CH-008, CH-009 and CH-010 make
no records-ledger, migration or data-state change: the ledger format is
untouched and no record is rewritten. Two output-contract changes in that set
are worth naming. CH-009 changes only what an entry path installs on disk under
`.pi/`, which a revert re-derives on the next bake.

**CH-010 is an additive public-contract change**, not a contract-free one. It
extends the versioned handoff packet (`SCHEMA=seams.handoff.v1` in
`bin/seams.sh`) with a mergeability field and a new `routing_status` value, and
it widens the closed `CI_RESULT` status enum (`green|failing|timeout|error`)
with `unmergeable` plus exit code 4. The shipped consumer of that enum is
`template/pi/agents/seam-github.md`'s status branching, which today handles only
the four existing statuses. So the consumer prompt learns `unmergeable` **in the
same seam** as the producer, and a revert must revert producer and consumer
together — reverting only one leaves a prompt branching on a status the CLI no
longer emits, or a CLI emitting a status the prompt cannot route. Both surfaces
are additive for readers that ignore unknown fields/statuses; neither is safe to
roll back alone.

**CH-004 is a schema change** to the workflow breadcrumb ledger
(`.seams/<issue>/records/workflows.jsonl`) and, if the brief persists there, to
the run artifact under `records/workflows/`. Both files are append-only, so the
change must be **additive**: new fields alongside the existing
`schema_version,issue,event,run_id,workflow,phases,recorded_at`, no field
removed or retyped. What the code supports today, verified before asserting it:
`schema_version` is written as the constant `1` by `workflow_launched` and
`workflow_completed` and is **never read** — the only reader, `workflow_row`,
selects rows by `run_id` and `event` alone. Readers are therefore
field-presence-based, which is what makes additive fields safe in both
directions: a newer CLI reading an older row sees the binding absent and fails
closed to regeneration (the acceptance test above); an older CLI reading a newer
row ignores the unknown fields and behaves exactly as it does now. That
tolerance is a property of `workflow_row`, not of `schema_version`, so a seam
that changes how rows are selected loses it. One trap: `workflow_launched`'s
idempotency check compares only `[workflow, phases]`, so any new binding field
must join that comparison or two different bindings under one run id will look
identical.

Rolling CH-004 back after rows carrying the new fields exist needs no data
repair: the reverted CLI ignores the extra fields, every affected run
regenerates its brief, and the cost saving is simply lost. Do not migrate or
rewrite existing rows in either direction — the ledger is append-only.

Each seam is a separate PR and reverts independently. A `template/` revert must
re-run `./install.sh` (with the env overrides) so
`build/`/`manifest.txt`/`checksums.txt` match the reverted source — a revert
that skips this ships a stale manifest to curl installs. `tools/fixture-drive/`
rows are append-only history and are never rewritten on revert.

## Progress Log

_(append-only as seams land)_
