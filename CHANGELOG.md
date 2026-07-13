# Changelog

All notable changes to SEAMS are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- `seams record <artifact> --outcome <value> --source <structured-evidence>` —
  the single mutating durable-state command. Reviewer verdicts, required human
  `/discuss` verdicts (including durable failed/cancelled attempts), the
  implementation/verification boundary, the two-phase commit (intent + SHA
  validated via `rev-parse` and ancestor checks), post-commit handoff, and
  superseding are appended as digest-bound records to
  `.seams/<issue>/records/ledger.jsonl`. Editing an approved artifact makes its
  approvals stale and routes it back to review; free-text/PR-prose evidence is
  rejected. One internal routing function feeds every surface: `seams state`
  prints the exact legal record commands per stage and illegal records fail by
  printing them.
- `seams state --expect <stage>` for scripted stage assertions.
- Evidence owners record their own outcomes: reviewers, verifiers, the
  implementer, and the GitHub agent run `seams record` inside their own
  sessions; the coordinator records only `/discuss` outcomes and superseding.

### Changed
- Artifact front matter is demoted to static identity/description metadata.
  Lifecycle fields (`status`, `review_verdict`, `human_approval`,
  `implementation_status`, `commit`, `handoff_status`, `revision_target`) are
  removed from templates and ignored by the CLI; `seams progress`, `seams info`,
  `seams summary`, and `seams diff` derive lifecycle truth from the records
  ledger. Approved plan documents are immutable — checklist/progress rollup is
  derived from static `checklist_ids` plus ledger commit/handoff records, so
  shipping seams requires no plan-document edits.
- `seams set plan` records the draft path first; review and human approval are
  recorded after, in the ledger.

### Removed
- Legacy front-matter lifecycle projections (a configured plan or committed
  report is no longer assumed approved without ledger records). No public
  `seams transition`, `seams gate`, or `seams checkpoint` command families ship;
  the uncommitted `transition` state machine semantics were consolidated behind
  `seams record`.
- Five granular Haiku support agents for bounded file discovery, call-site
  tracing, pattern search, test inventory, and adversarial claim challenges.
  Eligible planners and plan reviewers launch a runtime-allowlisted nested batch;
  decisive evidence remains subject to first-hand specialist review.
- Support-agent transcript persistence through Pi's normal session store via
  `persist_session: true` with no `session_dir` override.

## [0.1.0] - 2026-06-28

First tagged cut of the SEAMS harness: a GitHub issue/plan shipped as a sequence
of the smallest reviewable commits, each planned → adversarially reviewed →
implemented → verified → reported → re-reviewed → committed by role-specialist
subagents (Claude + Codex), driven by one coordinator.

### Added
- `seams setup` — bootstraps `.seams/`, links the shared config layer, bakes the
  self-contained specialist agents into `.pi/agents/`, and installs the
  pi-subagents extension. Offers an isolated git **worktree** on a fresh
  main-checkout setup (`--worktree-dir <dir>`, default `.worktrees`;
  `--no-worktree` to skip) and re-roots into it.
- Project **setup-hook**: `seams setup` runs `<config dir>/setup-hook.sh` last
  (with `SEAMS_*` env) for project-specific provisioning (DB, build warmup); a
  hook failure fails setup.
- `seams run` — launch the coordinator session.
- Context layer (meta, not payload): `seams state`, `seams progress`,
  `seams matter <file>`, `seams info <seam_id>`, `seams diff <seam_id|commit>`,
  and `seams ask` (logged context-request fallback).
- Usage telemetry: top-level invocations logged to `.seams/commands.jsonl`
  (nested calls pass `--no-log`); optional global `--agent <type>` flag tags the
  caller. `seams ask` logs to `.seams/ask.jsonl`.
- `seams --version` (`-V` / `version`) — prints the version plus the clone's
  short SHA when run from a git checkout.
- Eleven baked, self-contained specialist agents: `coordinator`,
  `master-planner`, `master-plan-reviewer`, `seam-planner`, `seam-plan-reviewer`,
  `seam-implementer`, `seam-verifier`, `seam-e2e-verifier`, `seam-reporter`,
  `seam-report-reviewer`, `seam-github`.
- Two-stage build: `build.sh` expands `{{@include}}` partials into committed
  `build/`; `seams build` bakes project config into real `.pi/agents/*.md`.
- Tier 3 callout in plan/report templates; prompt-cache retention
  (`PI_CACHE_RETENTION=long`) and headless monitor shell enabled at launch.
- `CHANGELOG.md` (this file).

### Changed
- Agents read as one self-contained document — shared methodology is baked into
  each agent at build time, not linked at `.seams/prompts`.
- Reworked `seams state` into a lean state packet (phase + current seam +
  locations); `seams progress` rollup (shipped / in flight / anomalies / next).
- Leaner coordinator and slimmer shared partials.
- Shared rules/config are referenced by name (e.g. **Approval Tiers**), never by
  file path.
- Renamed the up-front PRD-grade plan from **source plan** to **master plan**
  throughout: agents `source-planner` → `master-planner` and
  `source-plan-reviewer` → `master-plan-reviewer`, phase `needs_source_plan` →
  `needs_master_plan`. Consumer repos pick up the new agent-type names on their
  next `seams setup`.

### Removed
- The `/seams` skill — its functions are covered by `seams setup` (worktree +
  bootstrap), the project setup-hook (DB tiers + build warmup), and
  `seams cleanup`.
- The `instructions` plumbing (`seams.toml` field, state exposure, and test
  scaffolding).
- Legacy shims `setup.sh` and `bin/promptly.sh` (render now lives in
  `seams render`).

[Unreleased]: https://github.com/codesoda/seams/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/codesoda/seams/releases/tag/v0.1.0
