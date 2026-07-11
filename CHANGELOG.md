# Changelog

All notable changes to SEAMS are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- CLI-enforced, SHA-256-bound approval receipts via `seams gate`, strict state
  routing for master plans and Tier 3 seam plans/reports, and durable blocked
  state for failed or cancelled `/discuss` attempts. GitHub/chat/front-matter
  prose is explicitly non-evidence.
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
