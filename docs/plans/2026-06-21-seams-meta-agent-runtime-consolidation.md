# SEAMS Meta-Agent Runtime Consolidation

- **Issue:** N/A — source plan for merging Dispatch capabilities into SEAMS and making SEAMS the user-facing meta-agent CLI/runtime.
- **Date:** 2026-06-21
- **Status:** draft
- **Verified against:** `main` @ `0c05aec` — line numbers may drift; prefer symbol/function names over line numbers throughout.

## Overview / Problem

SEAMS has proven out an opinionated AI-native engineering process: source-plan creation, adversarial review, small reviewable seams, explicit human gates, artifact trails, and one-commit-at-a-time execution. Dispatch has proven out the lower-level mechanics needed to coordinate multiple agent workers: broker, worker registry, message routing, supervised process lifecycle, monitor UI, event history, JIT prompts, and stop/continue control for vendor CLIs.

Today those capabilities are split across two projects and several local scripts. The user-facing SEAMS experience still depends on `setup.sh`, symlinked `.seams/seams.sh`, `.seams/reconstruct-state.sh`, `.seams/cleanup.sh`, and a `dispatch.config.toml` that exposes Dispatch as a separate concept. That made sense while the pieces were being discovered, but it creates friction and hides the product shape.

The desired product is **SEAMS as a first-class meta-agent CLI**:

```text
human ⇄ SEAMS coordinator ⇄ SEAMS workflow runtime ⇄ Pi RPC worker agents / pools
```

Dispatch should become internal SEAMS runtime machinery, not the thing users think about. The current shell script should become `seams run`. Setup should become `seams setup` / `/seams`. Cleanup should become `seams cleanup`. The monitor should be the SEAMS monitor. The coordinator should be the fixed human-facing control plane. Worker agents should be composable Pi RPC subprocesses with agent definitions and workflow-declared parallelism.

This plan documents how to move Dispatch CLI capabilities into this repo (copying much of the code), reframe the runtime around Pi RPC by default, and implement the workflow/coordinator/worker model in phases.

This is a **master plan**. It defines product direction, locked decisions, migration phases, compatibility posture, and long-term runtime shape. It deliberately does not prescribe every implementation seam. Several areas are resolved by **required child specs** that must be written before coding the corresponding area (see "Child Specs Required Before Implementation"). The Scope Areas below are backlog and dependency ordering, not seams; the seam planner carves the smallest safe behavior-preserving slice from the live code at implementation time.

## Re-iterating What We Need To Do

We need to consolidate the current SEAMS and Dispatch split into one coherent SEAMS product:

1. **Move/copy Dispatch runtime code into SEAMS.** Bring over the broker, local backend, orchestrator/process supervision, socket protocol, monitor, event log, worker registry, message routing, agent lifecycle, and tests from `~/projects/dispatch-cli`.
2. **Make SEAMS the CLI and product surface.** Users should run `seams setup`, `seams run`, `seams run --once`, `seams attach`, `seams status`, and `seams cleanup`; they should not need to know Dispatch exists.
3. **Replace project-local shell scripts with first-class commands.** Current `.seams/seams.sh`, `setup.sh`, `reconstruct-state.sh`, and `cleanup.sh` responsibilities become SEAMS CLI/runtime commands and internal library functions.
4. **Use Pi RPC as the default execution runtime.** Instead of Claude/Codex hook-driven processes that run `dispatch listen`, SEAMS manages long-lived `pi --mode rpc` subprocesses, sends prompts over stdin JSONL, watches JSONL events, treats `agent_end` as idle, and stops workers by aborting/terminating subprocesses.
5. **Keep the coordinator first-class and human-accessible.** A human must always be able to talk directly to the coordinator. The coordinator is a singleton, human-facing supervisor, not just another background worker.
6. **Split workflow from worker definitions.** Workflows define the process DAG, gates, loops, checkpoints, fan-out/fan-in, and artifacts. Agent definitions define reusable capabilities: model, tools, prompts, concurrency, and permissions. Task-specific instructions are sent at runtime.
7. **Support parallelism through SEAMS-managed worker pools.** Implementers and coordinators can fan out read-only discovery, review, verification, and analysis tasks across multiple Pi RPC workers, then fan in summaries before a single owner writes or commits.
8. **Preserve SEAMS engineering discipline.** Source plans, adversarial review, seam plans/reports, approval tiers, human gates, audit artifacts, and one-commit-at-a-time delivery remain core.
9. **Provide a phased migration path.** Keep existing script-based SEAMS usable while the new CLI/runtime reaches parity, then turn scripts into compatibility shims and eventually stop generating them.

## Why This Exists: The Gap in Today's Simple Agents

Claude Code, Codex, and Pi are useful coding agents, but as simple agents they leave important production-engineering gaps:

- **They are single-session oriented.** A long task either depends on fragile context retention or requires the user to manually reconstruct state.
- **They do not impose an engineering process.** They can code, but they do not inherently enforce PRD review, risk tiers, seam plans, seam reports, verification policy, or commit boundaries.
- **They do not provide durable multi-agent orchestration.** Running separate agents is possible, but coordinating them, routing messages, supervising lifecycle, and preserving an audit trail is left to the user.
- **They do not make parallelism safe by default.** Multiple agents can be launched manually, but there is no built-in distinction between read-only fan-out workers and a single write owner.
- **They do not keep the human in the right loop.** The human can chat with a model, but there is no first-class coordinator responsible for approvals, scope control, pauses, summaries, and gates.
- **They do not encode brownfield delivery discipline.** Mature codebases need small reviewable commits, reviewer convergence, scope-change handling, deferred-cleanup tracking, and rollback/safety thinking.

SEAMS fills this gap by being an **opinionated AI-native software delivery runtime**, not just another prompt wrapper. It treats software work as a supervised workflow of artifacts, decisions, review loops, worker agents, and checkpoints. The models do the labor; the coordinator and workflow enforce the process; the human remains the accountable divergent decision-maker.

## Goals

- Make SEAMS the single user-facing CLI/runtime that subsumes Dispatch capabilities.
- Copy and adapt Dispatch's broker, protocol, monitor, process supervision, event log, and tests into this repo.
- Replace `./seams.sh` with `seams run` and preserve `./seams.sh` only as a compatibility shim during migration.
- Replace `setup.sh` with `seams setup` while preserving `/seams` skill behavior for Pi-driven setup.
- Replace `reconstruct-state.sh` with `seams status` / internal state reconstruction while keeping a compatibility command or shim initially.
- Replace `.seams/dispatch.config.toml` with SEAMS-native `.seams/agents.toml` and `.seams/workflow.toml`.
- Use Pi RPC as the default and initially only worker runtime; do not require `adapter = "pi_rpc"` on every agent.
- Define the coordinator as a singleton, human-facing, attachable agent.
- Support SEAMS-managed worker pools for parallel read-only discovery, verification, review, and analysis.
- Preserve source-plan-first and existing-plan workflows while moving choreography out of the coordinator prompt and into workflow definitions.

## Current State (evidence)

### In this repo

- `docs/seams-101.md` defines SEAMS as supervised engineering via adversarial model steps, emphasizing one commit at a time, source plans/PRDs, adversarial review, approval tiers, human gates, and durable seam artifacts.
- `skill/SKILL.md` implements `/seams` setup behavior as a Pi skill: infer plan/no-plan, preserve instructions, provision worktree/DB where applicable, bootstrap `.seams/`, then hand the user off to `./seams.sh`.
- `setup.sh` creates `.seams/`, symlinks template prompts/scripts, renders `.seams/dispatch.config.toml`, writes/preserves `.seams/seams.toml`, and links `./seams.sh`.
- `template/seams.sh` is the current run loop: resolve checkout, require setup, patch `cell_id`, start the Dispatch broker, compute state via `reconstruct-state.sh`, launch the coordinator, and loop until done or `--once` stops.
- `template/reconstruct-state.sh` emits a lean state packet from `.seams/seams.toml`: phase, next action, issue, plan, branch prefix, instructions, checkout, and branch.
- `template/cleanup.sh` stops local brokers rooted in `.seams`, removes root symlinks, and removes `.seams/`.
- `template/dispatch.config.toml` defines the current fixed agent set and still exposes Dispatch concepts directly.
- `docs/plans/2026-06-21-workflow-definition-support.md` already plans workflow-definition support: `.seams/workflow.toml`, predefined workflow templates, coordinator as workflow interpreter, reusable agent pool, fan-out/fan-in, gates, and checkpoints.
- `tests/seams-skill-scenarios.sh` validates setup outcomes for no-plan, existing-plan, instruction-only, and already-setup sessions.

### In `~/projects/dispatch-cli`

- `README.md` documents the CLI primitives: `dispatch serve`, `register`, `team`, `send`, `listen`, `heartbeat`, `ack`, `result`, `status`, `events`, `messages`, and `agent start/stop/restart`.
- `README.md` documents supervised agent lifecycle, monitor UI, event history, JIT prompt control plane, and vendor stop hooks.
- `src/backend/local.rs` plus `src/backend/local/*` contain the local broker/backend implementation, socket/state/control components, and tests.
- `src/backend/orchestrator.rs` plus `src/backend/orchestrator/process.rs` contain agent supervision/process orchestration behavior.
- `src/backend/monitor.rs` and `src/backend/monitor.html` provide the monitor dashboard.
- `src/protocol.rs` defines broker requests/responses and worker/control-state protocol.
- `src/config.rs` parses config, agents, model/adapter fields, lifecycle knobs, prompts, and tests.
- `src/adapter/*` implements vendor process launch specs for `command`, `claude`, and `codex`.
- `src/hooks/*` implements Claude/Codex stop hook installation and hook-time control-state probing.

## Desired End State

SEAMS is a standalone CLI with internal runtime modules copied/adapted from Dispatch:

```bash
seams setup              # create/update .seams/ for a project/worktree
seams run                # run selected workflow to completion, attached to coordinator by default
seams run --once         # advance one workflow stage/node, then stop
seams attach             # attach/re-attach to the active coordinator conversation
seams status             # inspect workflow/coordinator/worker state
seams cleanup            # stop runtime processes and remove local scaffolding
seams monitor            # open or print monitor URL
```

A project has:

```text
.seams/
├── seams.toml          # session config: issue, branch_prefix, plan, instructions, done, selected workflow
├── workflow.toml       # selected workflow DAG/process definition
├── agents.toml         # coordinator, worker agents, worker pools, models, tools, prompts
├── state.toml          # workflow checkpoints, node outputs, process/session IDs
├── artifacts/ or <issue>/ # source/seam plans/reports, compatible with current layout
├── logs/
└── pi-sessions/        # optional per-worker Pi session storage
```

`agents.toml` assumes Pi RPC by default:

```toml
[defaults]
runtime = "pi_rpc"
system_prompt_file = "prompts/shared/pi-worker-system.md"
session_dir = ".seams/pi-sessions"

[[agents]]
name = "coordinator"
human_facing = true
singleton = true
model = "anthropic/claude-sonnet-4"
thinking = "high"
tools = ["read", "grep", "bash"]
role_prompt_file = "prompts/agents/coordinator.md"

[[agents]]
name = "seam_plan_reviewer"
model = "openai/gpt-5.5"
thinking = "high"
tools = ["read", "grep", "bash"]
role_prompt_file = "prompts/agents/seam-plan-reviewer.md"

[[pools]]
name = "research"
max_concurrency = 4
model = "anthropic/claude-haiku"
tools = ["read", "grep", "bash"]
role_prompt_file = "prompts/agents/research-worker.md"
```

The runtime spawns a Pi RPC subprocess per active worker:

```bash
pi --mode rpc --no-session --model <model> --thinking <level> --tools <tools> --system-prompt <composed prompt>
```

SEAMS sends work via RPC stdin:

```json
{"type":"prompt","message":"<workflow node task payload>"}
```

SEAMS watches stdout events. `agent_end` means the worker is idle and can receive the next task. `dispatch agent stop`-style behavior becomes `seams worker stop`: abort if busy, terminate if idle, mark stopped. No Claude/Codex stop hooks are required for Pi RPC workers.

The coordinator is special:

- It is a singleton.
- It is human-facing.
- `seams run` attaches the terminal to it by default.
- `seams attach` reconnects the human to it later.
- Worker agents do not talk directly to the human; they report to the coordinator/runtime.

## Locked Decisions

- **The merged product is SEAMS, not Dispatch.** Dispatch becomes internal runtime machinery copied/adapted into this repo.
- **Pi RPC is the default worker runtime.** We do not require `adapter = "pi_rpc"` in every agent. If future runtimes exist, they are configured globally or per exceptional agent, not as the central model.
- **The coordinator is always human-accessible.** A human must be able to speak to the coordinator via `seams run`, `seams attach`, and eventually monitor UI.
- **The current `./seams.sh` becomes first-class CLI behavior.** It should become a compatibility shim for `seams run`, then eventually disappear from default setup.
- **Workflow logic moves into data.** `.seams/workflow.toml` defines process nodes, dependencies, gates, review loops, fan-out/fan-in, checkpoints, and artifacts.
- **Agent definitions are separate from task instructions.** `agents.toml` defines reusable capabilities; workflow node messages provide task-specific instructions.
- **Parallelism is SEAMS-managed and permission-scoped.** Read-only fan-out and verification pools come first; write ownership stays single-agent unless a later design safely coordinates multi-writer work.
- **Copy code before redesigning it.** First bring over Dispatch primitives with tests and behavior intact, then rename/adapt toward SEAMS concepts.
- **Maintain compatibility while migrating.** Existing `.seams/seams.toml`, `.seams/<issue>/` artifacts, and current script flow should keep working until replacement commands are proven.

## Invariants & Constraints

- SEAMS remains supervised, not autonomous. Human gates and coordinator access are required.
- One-commit-at-a-time seam delivery remains the default software-delivery unit.
- Adversarial review remains required for source plans, seam plans, and seam reports.
- Workflow execution must be resumable after process restarts using durable local state.
- Agent output and process events must be observable through logs/events/monitor.
- Prompt bodies and sensitive content should not be logged by default; preserve Dispatch's hash/size logging posture unless explicitly configured.
- `.seams/` remains local/gitignored tooling by default.
- Worker termination must not strand a model waiting on a vendor hook; Pi RPC subprocess lifecycle is owned by SEAMS.
- The migration should not require users to install or understand Dispatch separately.
- The system must support both foreground attached operation and background/reattachable operation eventually.

## Definition of Done (applies to every seam)

- The slice preserves or improves current SEAMS behavior.
- Tests cover migrated runtime behavior, config parsing, workflow selection, or Pi RPC lifecycle introduced by the slice.
- Existing `template/seams-test.sh` and `tests/seams-skill-scenarios.sh` remain green or are intentionally replaced by equivalent SEAMS CLI tests.
- Shell scripts pass `bash -n` while they still exist.
- Rust or TypeScript tests for copied Dispatch code pass in the new repo when applicable.
- Documentation is updated for user-facing command changes.
- Backward compatibility behavior is explicitly tested or explicitly documented as broken only after a migration phase.

## Patterns & Utilities to Reuse

- `docs/seams-101.md` for the product philosophy and process invariants.
- `docs/plans/2026-06-21-workflow-definition-support.md` for workflow schema and node concepts.
- `skill/SKILL.md` for no-input `/seams` setup inference and source-plan-first behavior.
- `setup.sh` for current idempotent scaffolding behavior and `seams.toml` migration logic.
- `template/seams.sh` for current run-loop behavior to convert into `seams run`.
- `template/reconstruct-state.sh` for current lean state packet behavior to convert into `seams status` / internal reconstruction.
- `template/cleanup.sh` for cleanup safety behavior to convert into `seams cleanup`.
- Dispatch `src/backend/local/*` for broker/socket/state/control implementation.
- Dispatch `src/backend/orchestrator*` for process supervision and lifecycle.
- Dispatch `src/backend/monitor*` for monitor UI/API.
- Dispatch `src/protocol.rs` for JSON protocol and worker control state.
- Dispatch `src/config.rs` tests as a starting point for `agents.toml` and workflow config tests.
- Pi RPC docs: JSONL stdin commands, stdout event stream, `agent_end` idle signal, `abort`, `prompt`, `steer`, `follow_up`, `get_state`, and extension UI protocol.

## Functional Requirements

- **FR-1:** SEAMS must provide a first-class CLI binary or command surface with `setup`, `run`, `run --once`, `attach`, `status`, and `cleanup`.
- **FR-2:** SEAMS must copy/adapt Dispatch's broker, socket, protocol, worker registry, event log, process supervisor, monitor, and tests into this repo.
- **FR-3:** `seams run` must cover the current `.seams/seams.sh` responsibilities without requiring a project-local shell script.
- **FR-4:** `seams setup` must cover current `setup.sh` responsibilities and still support `/seams` no-input plan detection behavior.
- **FR-5:** `seams cleanup` must cover current cleanup script safety: stop only this session's processes, confirm/force unfinished cleanup, remove local scaffolding.
- **FR-6:** SEAMS must support `.seams/agents.toml` with defaults and agent definitions that do not require `adapter = "pi_rpc"` for the common case.
- **FR-7:** SEAMS must support a singleton human-facing coordinator definition.
- **FR-8:** A human must be able to speak to the coordinator while the workflow is running.
- **FR-9:** `seams attach` must reconnect the human to a live coordinator or report why it cannot.
- **FR-10:** SEAMS must manage Pi RPC subprocesses directly: spawn, send JSONL commands, parse JSONL events, detect `agent_end`, abort, terminate, and capture logs.
- **FR-11:** Worker stop must work without vendor stop hooks by using Pi RPC abort/termination semantics.
- **FR-12:** Workflow definitions must support sequential dependencies, fan-out/fan-in, conditions, review loops, human gates, config updates, expected artifacts, and checkpoints.
- **FR-13:** Workflow execution must be resumable from `.seams/state.toml` or equivalent local durable state.
- **FR-14:** SEAMS must support worker pools with `max_concurrency`, tool restrictions, model/thinking configuration, and read-only task patterns.
- **FR-15:** Write-capable tasks must have a single clear owner unless a later explicit multi-writer protocol is implemented.
- **FR-16:** The monitor must show coordinator state, workflow node state, worker pool state, events, logs, and start/stop controls.
- **FR-17:** Existing SEAMS artifacts under `.seams/<issue>/` must remain readable and compatible.
- **FR-18:** Current Dispatch concepts must be renamed in the user-facing UI/docs to SEAMS concepts where possible.
- **FR-19:** The migration must provide compatibility shims for `./seams.sh` and existing setup flow during transition.
- **FR-20:** Documentation must explain why SEAMS is an opinionated AI-native software delivery runtime, not merely a wrapper around Claude/Codex/Pi.

## Child Specs Required Before Implementation

This master plan stays broad on purpose. Before coding each major area, a smaller implementation spec must be written and approved. These child specs resolve the open decisions the master plan intentionally leaves abstract, and they keep early seams from mixing code import, product rename, runtime replacement, workflow execution, and coordinator UX redesign in one change.

- **CLI/package shape spec** — implementation language, package/build layout, binary install path, test harness, and how `setup.sh` / `/seams` locate `seams` during migration. (Gates CH-001, CH-002; Phase 0–1)
- **Dispatch import spec** — exact import inventory, module boundaries, tests copied, what remains verbatim, what is renamed, what is explicitly excluded, expected compile/test surface, allowed namespace changes, forbidden semantic changes in the import slice, and when Pi RPC changes may begin. This spec makes "copy before redesign" testable. (Gates CH-001; Phase 1)
- **Compatibility CLI parity spec** — `seams run/status/cleanup` behavior matching the current scripts before any runtime redesign. (Gates CH-002, CH-003; Phase 2)
- **State model spec** — ownership of `.seams/seams.toml`, the workflow state file (`.seams/state.toml` vs `.seams/workflow-state.toml`), process IDs, checkpoints, node outputs, and compatibility fields. Must be locked before implementing workflow checkpoints or process lifecycle persistence. (Gates CH-004, CH-007; Phase 3)
- **Pi RPC runtime spec** — subprocess protocol, JSONL event parsing, idle detection, abort/terminate behavior, stub-worker tests, and log redaction guarantees. (Gates CH-005; Phase 4)
- **Coordinator attach spec** — v1 terminal UX, message routing, replay/scrollback expectations, busy-state behavior, and reattach semantics. Must define the minimum viable `seams run` / `seams attach` UX and explicitly avoid turning CH-006 into an unbounded TUI project. (Gates CH-006; Phase 5)
- **Monitor scope spec** — split FR-16 by maturity: (1) imported Dispatch monitor still works, (2) SEAMS language/branding, (3) workflow/coordinator state display, (4) interactive controls. Only level 1 is required during import/parity work. (Gates CH-008, CH-010; Phases 1, 7, 8)
- **Worker safety spec** — read-only pool enforcement, tool restrictions, single write-owner guarantees, and validation rules, expressed as tests/acceptance criteria (see "Safety Acceptance Criteria"). (Gates CH-008; Phase 7)

Master-plan phases describe migration strategy and dependency order. Implementation specs and seam plans carve the smallest safe behavior-preserving slices from the live code. A phase is not a seam.

## Safety Acceptance Criteria (for child specs)

The Invariants & Constraints section names the safety posture. Child specs must turn the following into concrete tests or validation, not prose:

- Default logs do not include full prompt bodies or sensitive content (preserve Dispatch hash/size logging posture).
- Pi RPC tests use stub workers and do not require real model access.
- Read-only pools cannot receive write-capable tools.
- Write-capable workflow nodes have exactly one clear owner.
- Invalid workflow/agent references fail before launching any workers, with a printed repair path.

## Scope Areas (backlog — NOT seams)

- [ ] **CH-001 — Import Dispatch runtime as SEAMS internal runtime with tests preserved.** Acceptance: copied modules compile/run in this repo under SEAMS naming or an internal namespace; broker/socket/protocol/orchestrator/monitor tests are present; no user-facing rename required yet. Likely touches: new `src/` or package structure, Cargo/package config, copied tests. (Refs: FR-2)
- [ ] **CH-002 — Introduce SEAMS CLI command surface.** Acceptance: `seams setup`, `seams run`, `seams run --once`, `seams status`, and `seams cleanup` exist; `seams run` can perform current script flow against existing `.seams/seams.toml`; docs show new commands. Likely touches: CLI entrypoint, setup/run/status/cleanup modules, docs. (Refs: FR-1, FR-3, FR-4, FR-5)
- [ ] **CH-003 — Convert project-local scripts into compatibility shims.** Acceptance: generated `./seams.sh` delegates to `seams run`; `reconstruct-state.sh` delegates to `seams status --state-packet` or equivalent; `cleanup.sh` delegates to `seams cleanup`; old tests pass through shims. Likely touches: `setup.sh`, `template/*.sh`, tests. (Refs: FR-3, FR-5, FR-19)
- [ ] **CH-004 — Add SEAMS-native session/config files.** Acceptance: `.seams/agents.toml`, `.seams/workflow.toml`, and `.seams/state.toml` are defined; setup creates/selects them; config parser validates them; existing `.seams/seams.toml` remains source of session identity/instructions. Likely touches: config parser, setup, docs, scenario tests. (Refs: FR-4, FR-6, FR-12, FR-13)
- [ ] **CH-005 — Implement Pi RPC worker process runtime.** Acceptance: SEAMS can spawn a Pi RPC worker, send prompts, parse responses/events, detect `agent_end`, record logs, abort, and terminate; unit/integration tests use a stub Pi RPC process. Likely touches: runtime/process module, protocol/event parser, tests. (Refs: FR-10, FR-11)
- [ ] **CH-006 — Model the coordinator as the singleton human-facing control plane.** Acceptance: coordinator config supports `human_facing = true` and `singleton = true`; `seams run` attaches to coordinator by default; user messages can be delivered to coordinator while workflow is active; worker agents remain background. Likely touches: coordinator runtime, CLI attach/run, monitor API. (Refs: FR-7, FR-8, FR-9)
- [ ] **CH-007 — Implement workflow runner v1.** Acceptance: runner validates and executes source-plan-first and existing-plan workflows from `.seams/workflow.toml`; checkpoints prevent repeated completed nodes; config-update/human-gate/review-loop node kinds preserve current behavior. Likely touches: workflow parser/validator/runner, coordinator prompt/runtime, tests. (Refs: FR-12, FR-13, FR-17)
- [ ] **CH-008 — Add worker pools and safe parallel fan-out/fan-in.** Acceptance: workflow nodes can launch read-only fan-out tasks across a pool, collect summaries, enforce max concurrency, timeout/abort slow workers, and deliver fan-in context to a writer/implementer. Likely touches: workflow runner, pool runtime, monitor, tests. (Refs: FR-14, FR-15)
- [ ] **CH-009 — Preserve SEAMS source-plan/seam artifact discipline in the new runtime.** Acceptance: source plans, seam plans, seam reports, front matter, tier gates, and human approvals are still produced and enforced; compatibility with `.seams/<issue>/` artifact history is tested. Likely touches: prompts, workflow templates, artifact helpers, tests. (Refs: FR-17, FR-20)
- [ ] **CH-010 — Replace Dispatch-facing UI/docs with SEAMS product language.** Acceptance: docs no longer require users to understand Dispatch; monitor says SEAMS; command examples use `seams`; architecture docs explain internal runtime lineage without exposing it as the primary concept. Likely touches: README/docs/monitor labels/help output. (Refs: FR-18, FR-20)
- [ ] **CH-011 — Deprecate script-first setup.** Acceptance: `/seams` and docs use `seams setup/run`; symlinked scripts are optional compatibility only; tests cover both legacy and first-class command paths. Likely touches: skill, setup docs, tests. (Refs: FR-1, FR-19)

> Ordering is a dependency hint (foundational first), not a seam sequence. Do **not** expand these into prescriptive seam steps here — the seam planner carves the smallest next change from the live code.

## Phased Implementation Plan

### Phase 0 — Source-plan and vocabulary alignment

- Commit this plan and the workflow-definition plan as the source of truth.
- Decide binary/package shape (`seams`) and internal module naming.
- Decide which Dispatch code is copied verbatim first and which is immediately renamed.
- Define migration vocabulary: broker → runtime/message bus, worker → agent/worker, dispatch monitor → SEAMS monitor.

Exit criteria: source plans approved; no implementation starts from ad hoc chat notes.

### Phase 1 — Code import and compatibility harness

- Copy Dispatch core modules and tests into this repo under an internal namespace.
- Preserve behavior before product renaming.
- Add build/test scaffolding for the copied runtime.
- Keep current `setup.sh` / `seams.sh` path working.

Exit criteria: internal runtime tests pass; no user-facing behavior changed.

### Phase 2 — First-class SEAMS CLI parity

- Implement `seams run --once` equivalent to current `./seams.sh --once`.
- Implement `seams status` equivalent to `reconstruct-state.sh` output.
- Implement `seams cleanup` equivalent to `cleanup.sh`.
- Make `./seams.sh` delegate to `seams run`.

Exit criteria: existing script tests pass through first-class commands.

### Phase 3 — SEAMS config model

- Add `.seams/agents.toml`, `.seams/workflow.toml`, `.seams/state.toml` schemas.
- Setup selects source-plan-first vs existing-plan workflow.
- Tests validate no-plan, existing-plan, instruction-only, and already-setup scenarios with workflow files.

Exit criteria: setup produces complete SEAMS-native control files.

### Phase 4 — Pi RPC worker runtime

- Implement Pi RPC subprocess manager.
- Send `prompt`, `steer`, `follow_up`, `abort` commands over stdin JSONL.
- Parse `response`, `agent_start`, `message_*`, `tool_execution_*`, `turn_end`, and `agent_end` events.
- Treat `agent_end` as idle; stop by abort/terminate.
- Add stub-based tests without requiring real Pi/model access.

Exit criteria: a test worker can receive multiple prompts in one long-lived process and be stopped cleanly.

### Phase 5 — Coordinator attachability

- Run the coordinator as the singleton human-facing Pi RPC session.
- `seams run` attaches foreground input/output to coordinator.
- `seams attach` reconnects to a live coordinator.
- Background workers remain managed by the runtime.

Exit criteria: a human can speak to the coordinator while worker tasks run.

### Phase 6 — Workflow runner v1

- Execute `source-plan-first` and `existing-plan-seams` workflows from `.seams/workflow.toml`.
- Preserve current source-plan review, seam plan/review, implementation, verification, report/review, commit/PR, and human gate semantics.
- Record checkpoints in `.seams/state.toml`.

Exit criteria: current SEAMS process can run through workflow data rather than hardcoded coordinator prose.

### Phase 7 — Parallel worker pools

- Add read-only research/analysis/verification pools.
- Add workflow fan-out/fan-in nodes.
- Allow implementer/coordinator to request declared parallel subtasks.
- Keep single write owner for code edits and commits.

Exit criteria: an implementation workflow can run multiple read-only discovery tasks concurrently and fan in summaries.

### Phase 8 — Productization and deprecation

- Rename monitor/help/docs to SEAMS language.
- Remove Dispatch as a user-facing concept.
- Make scripts optional shims only.
- Publish setup and migration docs.

Exit criteria: users can start from `seams setup && seams run` or `/seams` and never see Dispatch terminology unless reading internal architecture docs.

## Out of Scope (Non-Goals)

- Keeping Dispatch as a separate user-facing CLI inside this repo.
- Implementing Claude/Codex vendor stop hooks as the primary future path.
- Solving unrestricted multi-writer code editing in parallel.
- Building a visual workflow editor in the first migration.
- Replacing Pi itself or forking Pi internals.
- Eliminating human gates or making SEAMS fully autonomous.
- Changing the semantics of source plans/seam plans/seam reports unless a later approved plan does so.

## Risks & Open Questions

- **Code import complexity:** Dispatch may assume its own crate/package structure. Mitigation: copy first under an internal namespace and preserve tests before renaming.
- **Pi RPC terminal attachment:** Pi RPC is headless JSONL; a human-facing coordinator needs a good attach UI. Open question: build a lightweight terminal chat bridge first or embed/reuse Pi TUI capabilities later?
- **Session persistence:** Pi RPC can run with or without sessions. Open question: store one Pi session per SEAMS worker in `.seams/pi-sessions`, or keep workers ephemeral and rely on SEAMS artifacts/state?
- **Coordinator lifecycle:** Should coordinator be a Pi interactive/TUI process or an RPC process with SEAMS-provided UI? Preference: RPC process with `seams run/attach` as the UI, because it enables attachability.
- **Dispatch command compatibility:** Existing agents use `dispatch send/listen/result`. In the Pi RPC future, runtime can deliver prompts directly, but compatibility may require keeping message CLI commands internally for a while.
- **Parallelism safety:** Read-only pool fan-out is safe; write parallelism is not. Mitigation: enforce tool restrictions and single write owner in v1.
- **Workflow schema maturity:** Too much workflow flexibility could slow implementation. Mitigation: support current SEAMS workflows first.

## Appendix A — Newly Discovered Requirements From 2026-06-23 Review

These requirements refine and, where they conflict, supersede earlier assumptions in this master plan. They should be folded into the relevant child specs before implementation begins.

### A.1 Setup and startup UX

- Running `seams` in a project directory should be enough to begin the guided flow.
- If the project is not initialized, the binary detects that setup is required and asks whether to proceed.
- Setup logic belongs in the `seams` binary, not in a project-local `setup.sh` as the primary mechanism.
- After setup completes, `seams` should not automatically require a coordinator process to be launched. The reliable v1 flow is to print the exact coordinator launch command for the user to run in a second terminal.
- Automatic coordinator launch in a new tab/window is desirable later, but is not a hard requirement because it depends on terminal-specific integrations such as tmux, iTerm, Terminal.app, VS Code terminals, or screen.

### A.2 Custom config and lifecycle hooks

- Users should be able to choose default SEAMS templates/prompts/config or provide a custom SEAMS config location.
- If overrides are chosen, the CLI should prompt for the custom config path. Path completion for `@...`-style input would be a useful enhancement but is not required for the first implementation.
- Custom setup behavior should be declarative in TOML rather than assuming a script named `setup.sh`.
- Custom TOML may define lifecycle commands such as `pre-setup`, `post-setup`, `pre-seam`, and `post-seam`; the schema should leave room for additional hooks later.
- Lifecycle commands write to stdout. SEAMS must capture that stdout and inject it into coordinator context so the coordinator can respond to hook findings or instructions.
- Hook execution and output capture must be owned by the `seams` binary/runtime.

### A.3 Dispatch-style harness and agent attach model

- When `seams` starts, it runs as the setup/runtime harness and owns Dispatch-style IPC/message-routing behavior.
- By default, no agent starts automatically. The coordinator tells SEAMS which agents to start.
- The coordinator should normally be launched as a separate ordinary agent process using a command printed by the running harness after setup.
- The coordinator launch command should include a generated `SEAMS_WORKER_ID` and instruct the agent to run `seams listen` to attach, for example conceptually: `SEAMS_WORKER_ID=<id> pi ... "run seams listen to get started"`.
- `seams listen` reads `SEAMS_WORKER_ID`, attaches the worker to the running harness, and returns the coordinator or worker prompt/context/messages.
- The coordinator is a role, not inherently a Pi-only implementation. Config should be able to select a coordinator adapter such as `pi`, `claude`, or `codex`, changing the launch command while preserving the `seams listen` contract when the adapter is listen-based.

### A.4 Adapter capabilities

- All non-RPC adapters can use the common `seams listen` pull-based contract.
- `pi-rpc` adapters are special because they support live bidirectional communication and therefore do not need to call `seams listen` for message delivery.
- Agent/adapter definitions should model communication capabilities, at minimum distinguishing listen-based transports from bidirectional RPC transports.
- One-shot or prompt-only adapters such as `claude -p` remain possible but have limited follow-up communication; runtime messages may need to be injected through subsequent prompts, filesystem hooks, or other adapter-specific mechanisms.

### A.5 Pi prompt-cache retention and keep-alives

- `pi-rpc` agent definitions may include keep-alive policy specifically to keep provider prompt caches warm.
- Pi currently supports `PI_CACHE_RETENTION=long` for extended prompt cache retention where supported.
- Documented Pi behavior: Anthropic/Claude long retention is 1 hour; OpenAI/Codex long retention is 24 hours.
- Without long retention, adapters should assume shorter/default provider cache behavior, such as Anthropic's usual short-lived cache window.
- Keep-alives only help if they reuse the same stable prompt/session prefix that should remain cached. Random heartbeat prompts are not sufficient.
- SEAMS should allow per-agent keep-alive interval/configuration and should set `PI_CACHE_RETENTION=long` when an agent definition requests long cache retention.

### A.6 Monitor UI

- The web monitor UI should live inside this SEAMS repo.
- It should be copied/adapted from `~/projects/dispatch-cli`, not launched as a long-term dependency from that external checkout.

### A.7 Documentation requirements

- `README.md` should explain the clean-repo-to-running-project flow assuming a plan already exists.
- The README should cover: install/build, `cd` into project, run `seams`, guided setup, default vs custom config, lifecycle hooks at a high level, printed coordinator command, `seams listen`, and launching/opening the SEAMS monitor.

## Verification Strategy & Success Metrics

- Copied Dispatch tests pass under the SEAMS repo.
- Existing `template/seams-test.sh` passes until replaced.
- Existing `tests/seams-skill-scenarios.sh` passes and is extended for `.seams/workflow.toml` / `.seams/agents.toml`.
- New Pi RPC runtime tests use stub JSONL workers to prove prompt delivery, multi-prompt reuse, `agent_end` idle detection, abort, and terminate.
- CLI parity tests prove `seams run --once` matches current `./seams.sh --once` behavior on fixtures.
- Coordinator attach tests prove a human message can be routed to the coordinator while workflow state is active.
- Workflow runner tests prove no-plan and existing-plan sessions choose the correct workflow and resume from checkpoints.
- Success metric: a new user can run `/seams` or `seams setup && seams run` in a repo and experience SEAMS as one product, with a reachable coordinator and background worker agents, without learning Dispatch.

## Rollback / Safety

- Keep current script-based SEAMS working until CLI parity is proven.
- Keep copied Dispatch code behavior-preserving before renaming.
- Gate Pi RPC runtime behind a config flag until stable if needed.
- Preserve `.seams/seams.toml` and `.seams/<issue>/` artifacts as the stable compatibility layer.
- Make `./seams.sh` a shim to `seams run` before removing it from setup.
- If workflow-runner execution fails validation, stop before launching agents and print a repair path.

## Progress Log

- 2026-06-21 — Draft plan created from discussion: SEAMS absorbs Dispatch runtime, Pi RPC becomes default worker substrate, coordinator remains human-facing, scripts become first-class CLI commands, workflows/agents/pools become data-driven.
- 2026-06-21 — Incorporated review feedback (`2026-06-21-seams-meta-agent-runtime-consolidation-feedback.md`): reframed document explicitly as a master plan; added "Child Specs Required Before Implementation" gating each major area; added "Safety Acceptance Criteria" promoting safety invariants into testable child-spec criteria; clarified phases-vs-seams distinction; made "copy before redesign" a child-spec gate; flagged state-model ownership and coordinator attachability as locked-before-implementation child specs; split monitor (FR-16) expectations by maturity.
- 2026-06-23 — Added Appendix A capturing newly discovered requirements from review discussion: binary-owned setup flow, custom TOML lifecycle hooks, Dispatch-style harness with `seams listen`, coordinator-as-configured-adapter, special bidirectional `pi-rpc` handling, prompt-cache keep-alives, in-repo monitor UI copied from Dispatch, and README clean-start documentation requirements.
- 2026-06-23 — Added V1 child spec breakdown in `docs/plans/2026-06-23-seams-v1-implementation-specs.md`, covering the usable harness/setup/listen milestone, native setup/hooks, in-repo Dispatch runtime/monitor import, coordinator command generation, `seams listen`, `pi-rpc`, and README guide.
