# Workflow Definition Support for SEAMS

- **Issue:** N/A — local source plan for making SEAMS workflow choreography data-driven.
- **Date:** 2026-06-21
- **Status:** draft
- **Verified against:** `main` @ `0c05aec` — line numbers may drift; prefer symbol/section names over line numbers throughout.

## Overview / Problem

SEAMS currently works, but the process shape is mostly embedded in long prompts and role-specific assumptions. The coordinator prompt encodes the source-plan phase, seam plan/review loop, implementation/verification/report/review/commit loop, tier gates, and agent lifecycle. Specialist agents also assume particular message types and artifacts. That makes the workflow powerful but hard to inspect, customize, test, or reuse for adjacent processes such as review-only audits, bugfix campaigns, release checklists, docs-only changes, or future Pi-agent-support work.

This plan moves SEAMS toward a **workflow-runtime + reusable agent pool** model. Setup will choose or render a workflow definition file, stored under `.seams/`, that describes the process as data: tasks, dependencies, gates, loops, checkpoints, artifacts, and dispatch agent roles. The coordinator becomes a workflow interpreter/supervisor. Agents become reusable capabilities that receive most task-specific instructions in dispatch messages.

The first version should encode the current default SEAMS process as data without trying to build a general-purpose workflow engine. The goal is to make the workflow visible, auditable, selectable, and incrementally extensible while preserving today's behavior.

## Goals

- Add a durable `.seams/workflow.toml` contract that describes the SEAMS process selected at setup time.
- Ship a small library of predefined workflow templates for common modes: source-plan-first, existing-plan-seams, ship-one-seam, review-only, bugfix, refactor, docs-only, release-checklist, and security-audit.
- Update `/seams` setup to choose or render the appropriate workflow based on current worktree state, existing plan detection, and user instructions.
- Refactor the coordinator toward interpreting workflow nodes rather than hardcoding all stage choreography in prose.
- Keep the initial schema intentionally small but explicit enough for fan-out, fan-in, human gates, review loops, and checkpoints.
- Keep existing SEAMS behavior and artifacts compatible during the transition.

## Current State (evidence)

- `template/prompts/agents/coordinator.md` is the current process brain. It explicitly defines the source-plan phase, one-seam phase, review loops, tier gates, `/discuss` gates, which agents to start/stop, and when to record `seams.plan` / `seams.done`.
- `template/prompts/agents/coordinator.md` also defines a parent read allowlist and tells the coordinator to use `reconstruct-state.sh` plus front-matter skims, which is already close to a workflow-supervisor role.
- `template/dispatch.config.toml` defines a fixed set of dispatch agents: `source_planner`, `source_plan_reviewer`, `seam_planner`, `seam_plan_reviewer`, `seam_implementer`, `seam_verifier`, `seam_e2e_verifier`, `seam_reporter`, `seam_report_reviewer`, and `seam_github`. Every agent has `launch = false`, and the coordinator starts specialists on demand.
- `setup.sh` creates `.seams/`, symlinks the shared template layer, renders `.seams/dispatch.config.toml`, writes/preserves `.seams/seams.toml`, and creates `.seams/<issue>/`. It does not currently create or select `.seams/workflow.toml`.
- `setup.sh:read_toml_value` and `setup.sh:upsert_toml_string` already use `yq` for TOML reads/writes against `.seams/seams.toml`, establishing `yq` as acceptable setup tooling for TOML-backed local state.
- `template/reconstruct-state.sh` emits a deliberately lean state packet (`phase`, `issue`, `plan`, `branch_prefix`, `instructions`, checkout, branch). It currently derives phase procedurally from `seams.toml` rather than from a workflow checkpoint graph.
- `skill/SKILL.md` documents `/seams` setup as an inference-and-bootstrap process. It already distinguishes no-plan source-plan-first setup from existing-plan setup and preserves free-form `/seams` instructions as `seams.instructions`.
- `tests/seams-skill-scenarios.sh` covers setup scenarios for no plan, existing plan, instruction-only, and already-setup with one completed seam. It validates generated `.seams/seams.toml` and `reconstruct-state.sh` phase output, but it has no workflow-definition assertions yet.

## Desired End State

A SEAMS session has three local control files:

```text
.seams/seams.toml          # session state: issue, branch_prefix, plan, instructions, done, workflow name
.seams/workflow.toml       # selected workflow DAG/process definition for this session
.seams/dispatch.config.toml # dispatch cell and available agent pool
```

`/seams` setup chooses a workflow template from `template/workflows/`, copies or renders it into `.seams/workflow.toml`, and records the selected workflow in `.seams/seams.toml`. The coordinator reads `.seams/workflow.toml`, identifies the next runnable node from checkpoint state and conditions, starts the referenced agent(s), sends the node's task message, records node outputs/checkpoints, enforces gates, then exits at the same one-stage boundary SEAMS uses today.

The first workflow schema supports:

- Sequential dependencies (`needs`).
- Fan-out/fan-in via multiple nodes sharing dependencies and downstream `needs` joins.
- Conditional nodes (`when`) based on `seams.toml`, state packet fields, and node outputs.
- Agent tasks with task-specific instruction templates.
- Review loops (`loop_until = "approved"`) and bounded revision policies.
- Human gates (`kind = "human_gate"`, `mode = "discuss"`).
- Config updates (`kind = "config_update"`) for `seams.plan` / `seams.done`.
- Checkpoints so reruns resume rather than repeat completed workflow nodes.
- Artifact declarations so the coordinator knows which files a node is expected to produce without reading full bodies.

The current SEAMS flow remains available as predefined workflows:

- `source-plan-first.toml` — no plan exists; create/review/human-approve a source plan, then ship seams.
- `existing-plan-seams.toml` — plan exists; skip source planning and ship seams.
- `ship-one-seam.toml` — one seam loop, reusable as a subworkflow.

## Locked Decisions

- **Use a small custom TOML schema, not BPMN/Argo/GitHub Actions wholesale.** Existing standards are informative, but SEAMS needs agent task messages, adversarial review loops, `/discuss` gates, artifact front matter, and dispatch lifecycle integration. TOML also matches `dispatch.config.toml` and `seams.toml`.
- **Borrow vocabulary from existing workflow systems.** Use familiar `needs`, `when`, `outputs`, `artifacts`, and `checkpoint` concepts so the schema is not surprising.
- **Start by encoding today's workflow, not inventing a generic engine.** The first version should be behavior-preserving and only support node kinds needed by current SEAMS plus obvious review-only/bugfix variants.
- **Keep session-specific values out of workflow templates.** `issue`, `branch_prefix`, `plan`, and `instructions` stay in `.seams/seams.toml`; workflow templates reference them.
- **Copy/render the selected workflow into `.seams/workflow.toml`.** A session's process should be auditable and stable even if template defaults change later.
- **Coordinator remains the only fixed human-facing agent.** Other agents become reusable capabilities selected by workflow nodes and briefed by message payload.
- **Do not remove existing prompts or workflows in the first pass.** The data-driven runner should coexist with current hardcoded coordinator behavior until parity is proven.

## Invariants & Constraints

- `.seams/` remains local tooling and gitignored; workflow state/checkpoints are not committed by default.
- Setup remains idempotent: rerunning must preserve user-edited `.seams/workflow.toml` unless an explicit force/reset flag is used.
- Existing `.seams/seams.toml` sessions must continue to run; migration cannot strand active work.
- The coordinator must stay lean: it interprets workflow state and routes work, but specialist agents still read plans/code/diffs and do heavyweight reasoning.
- Workflow execution must preserve one-stage-per-`seams.sh`-loop semantics unless explicitly changed later.
- Tier gates and human approvals must remain explicit and auditable.
- Workflow definitions must fail fast on invalid references (unknown agent, unknown node dependency, unsupported node kind, invalid condition syntax).
- Review loops must remain bounded and surface blockers rather than spinning indefinitely.
- The initial schema should be hand-editable and diff-friendly.

## Definition of Done (applies to every seam)

- Source-plan acceptance criteria for the slice are satisfied.
- Tests cover new parser/validator/selection/runtime behavior introduced by the slice.
- Existing `template/seams-test.sh` and `tests/seams-skill-scenarios.sh` remain green or are updated with justified expectations.
- Shell scripts pass `bash -n` where applicable.
- Docs and examples reflect the implemented schema and selected workflows.
- Backward compatibility with sessions that only have `seams.toml` is either preserved or explicitly migrated with tests.

## Patterns & Utilities to Reuse

- `setup.sh:link_shared`, `setup_config`, and `setup_dispatch` for idempotent local setup and symlink/copy behavior.
- `setup.sh:read_toml_value` / `upsert_toml_string` and `yq -p toml -o toml` for shell-level TOML manipulation.
- `template/reconstruct-state.sh` as the lean state packet boundary; extend it carefully rather than dumping workflow internals wholesale.
- `template/prompts/shared/front-matter.md` for artifact skim conventions.
- `template/prompts/shared/dispatch-coordinator.md` for dispatch register/listen/start/stop mechanics.
- `tests/seams-skill-scenarios.sh` fixture-copy approach for validating setup outputs against fake projects.
- `template/seams-test.sh` throwaway git repo pattern for end-to-end script tests.

## Functional Requirements

- **FR-1:** Setup must create `.seams/workflow.toml` for new sessions.
- **FR-2:** Setup must choose `source-plan-first` when no valid `seams.plan` is configured.
- **FR-3:** Setup must choose `existing-plan-seams` when a valid `seams.plan` is configured.
- **FR-4:** Setup must preserve user-provided `seams.instructions` and expose it to workflow node task messages that need source-plan guidance.
- **FR-5:** Workflow templates must live in the repo under a predictable path such as `template/workflows/`.
- **FR-6:** Workflow definitions must support node IDs, node kinds, dependencies, conditions, agent references, message templates, expected artifacts, outputs, checkpoints, and review-loop termination criteria.
- **FR-7:** A validator must reject unsupported node kinds, duplicate node IDs, unknown dependencies, missing referenced agents, and malformed condition/checkpoint fields.
- **FR-8:** The coordinator must be able to determine the next runnable workflow node from `.seams/workflow.toml`, `.seams/seams.toml`, and checkpoint state.
- **FR-9:** The coordinator must start and stop dispatch agents according to workflow node references and lifecycle policy, not a hardcoded list in prose.
- **FR-10:** Human gates must remain explicit workflow nodes and must preserve `/discuss` review behavior.
- **FR-11:** Review loops must be represented declaratively enough that source-plan review and seam-plan/report review can share the same runner pattern.
- **FR-12:** The system must record durable checkpoints so rerunning `./seams.sh` does not repeat completed workflow nodes after a coordinator restart.
- **FR-13:** Existing no-workflow sessions must continue using the current prompt-driven coordinator or be migrated automatically to an equivalent default workflow.
- **FR-14:** Tests must cover setup selection for no-plan, existing-plan, instruction-only, and already-setup sessions.
- **FR-15:** Documentation must include the workflow schema, the predefined workflow catalog, and how users can inspect/edit `.seams/workflow.toml`.

## Scope Areas (backlog — NOT seams)

- [ ] **CH-001 — Workflow schema and template catalog are documented and committed.** Acceptance: a schema reference exists; `template/workflows/` contains at least `source-plan-first.toml`, `existing-plan-seams.toml`, and `ship-one-seam.toml`; examples show fan-out/fan-in, checkpoints, review loops, and human gates. Likely touches: `docs/`, `template/workflows/`. (Refs: FR-5, FR-6, FR-10, FR-11, FR-15)
- [ ] **CH-002 — Setup selects and installs a workflow definition.** Acceptance: new sessions get `.seams/workflow.toml`; no-plan setup chooses source-plan-first; existing-plan setup chooses existing-plan-seams; rerun preserves existing workflow unless forced. Likely touches: `setup.sh`, `skill/SKILL.md`, `tests/seams-skill-scenarios.sh`, `template/seams-test.sh`. (Refs: FR-1, FR-2, FR-3, FR-4, FR-13, FR-14)
- [ ] **CH-003 — Workflow validation fails fast.** Acceptance: validator catches duplicate IDs, unknown dependencies, unknown agents, unsupported kinds, and malformed required fields; setup or `seams.sh` reports actionable errors before starting dispatch. Likely touches: new script or Rust/Node helper under `template/`, tests. (Refs: FR-6, FR-7)
- [ ] **CH-004 — Coordinator can read workflow state and choose the next node.** Acceptance: coordinator prompt/runtime instructions shift from hardcoded phase tables toward workflow-node selection; `reconstruct-state.sh` or a helper exposes enough lean workflow state for the coordinator to act without dumping full artifacts. Likely touches: `template/prompts/agents/coordinator.md`, `template/reconstruct-state.sh`, workflow helper scripts. (Refs: FR-8, FR-12, FR-13)
- [ ] **CH-005 — Agent task and review-loop nodes execute through dispatch.** Acceptance: source-plan and seam-plan review loops can be driven from workflow nodes with task-specific messages; lifecycle start/stop remains correct; revision loops are bounded. Likely touches: coordinator prompt, dispatch-coordinator shared prompt, workflow templates. (Refs: FR-9, FR-11, FR-12)
- [ ] **CH-006 — Human gate and config-update nodes preserve current approval semantics.** Acceptance: `/discuss` gates are represented as workflow nodes; accepted source plans update `seams.plan`; completion updates `seams.done`; tests or fixtures cover both updates. Likely touches: coordinator prompt, workflow templates, tests. (Refs: FR-10, FR-12)
- [ ] **CH-007 — Predefined non-default workflows are usable examples.** Acceptance: review-only, bugfix, refactor, docs-only, release-checklist, and security-audit workflows exist as documented templates or stubs with clear unsupported/experimental labels; `/seams` can choose at least one non-default workflow by instruction or explicit config. Likely touches: `template/workflows/`, `skill/SKILL.md`, docs. (Refs: FR-5, FR-15)

> Ordering is a dependency hint (foundational first), not a seam sequence. Do **not** expand these into prescriptive seam steps here — that is the seam planner's job, per seam, against the live code.

## Out of Scope (Non-Goals)

- Replacing dispatch itself with a new workflow engine.
- Implementing full BPMN, Argo, GitHub Actions, Temporal, CWL, or WDL compatibility.
- Building a visual workflow editor.
- Making workflows committed project configuration by default; `.seams/workflow.toml` remains local unless a project deliberately commits templates elsewhere.
- Rewriting every specialist agent into a fully generic agent in the first pass.
- Changing the current artifact formats for seam plans/reports/source plans except where workflow metadata needs small additive fields.
- Changing database provisioning or worktree setup behavior.

## Risks & Open Questions

- **Schema overreach:** A too-general workflow language could delay useful behavior. Mitigation: support only the node kinds needed by current SEAMS first.
- **Coordinator complexity migration:** Moving logic from prose to data may initially increase complexity. Mitigation: keep a compatibility path and encode the existing workflow exactly before adding variants.
- **Condition language safety:** `when` expressions need to be simple and deterministic. Open question: should v1 use a tiny built-in evaluator, `yq` expressions, or named predicates only?
- **Checkpoint location:** Open question: store checkpoints in `.seams/workflow-state.toml`, append them to `seams.toml`, or infer them from artifacts? Preference: separate `.seams/workflow-state.toml` for runtime progress, with artifacts as verification evidence.
- **Template rendering:** Open question: use plain string interpolation, `envsubst`, `yq`, or a small purpose-built renderer for task messages?
- **Agent generalization:** Some current role prompts are deeply specialized. The first workflow runner may still reference current agents before generic planner/reviewer/implementer prompts exist.

## Verification Strategy & Success Metrics

- Unit/script tests validate workflow template selection in no-plan, existing-plan, instruction-only, and already-setup scenarios.
- Validator tests cover invalid graph shapes and missing agents.
- Coordinator dry-run or fixture tests prove next-node selection for source-plan-first and existing-plan workflows.
- Existing `template/seams-test.sh` remains green.
- Existing `tests/seams-skill-scenarios.sh` is extended to assert `.seams/workflow.toml` contents and selected workflow names.
- Manual smoke test: run `/seams` in a throwaway repo with no plan, inspect `.seams/workflow.toml`, run `./seams.sh --once` far enough to confirm the source-plan node is selected.
- Success metric: a user can inspect `.seams/workflow.toml` and understand the process without reading the full coordinator prompt.

## Rollback / Safety

This is local tooling only. Rollback should be straightforward:

- Keep current prompt-driven coordinator behavior as a fallback when `.seams/workflow.toml` is absent or `seams.workflow_mode = "legacy"`.
- Setup should not delete existing `.seams/workflow.toml` unless a force flag is supplied.
- Workflow templates are additive files under `template/workflows/` and can be removed or ignored without affecting existing `.seams/seams.toml` sessions.
- If workflow execution is partially implemented and fails validation, `seams.sh` should stop before launching agents and print a repair path.

## Progress Log

- 2026-06-21 — Draft source plan created from discussion: workflow definitions as data, predefined workflow catalog, coordinator as workflow interpreter, reusable agent pool.
