# Task 3: Plan TPL-001 — shared artifact-editing discipline

Write a complete seam plan for this checklist item against the SEAMS repository
in the current checkout:

> **TPL-001 — Single-source the artifact-editing discipline used by authoring
> agents.** Extract the identical five-rule editing checklist duplicated in the
> master planner, seam planner, and seam reporter into a new shipped shared
> partial, `template/shared/artifact-editing-discipline.md`. Preserve each
> role-specific heading and introductory sentence. This is a source refactor:
> delivered agent prompts must remain byte-identical.

## Acceptance criteria

1. The new shared partial contains exactly the common numbered rules. Only the
   duplicated lists in the three source prompts become includes; role-specific
   prose and surrounding output bytes remain unchanged.
2. Full regeneration leaves the three corresponding `build/pi/agents/*.md`
   files byte-identical to their pre-change versions and changes no unrelated
   generated agent.
3. Shared material expands during distribution build while all existing
   project-config include markers remain literal for per-project rendering.
4. The install manifest ships the new partial. Checksums reflect the new file
   and changed source prompts while byte-identical generated-agent checksum
   rows remain unchanged.
5. Remote and local-clone install scenarios prove the new partial and built
   agents are independent copied snapshots, match each other byte-for-byte,
   and render project config identically.
6. Use the repository-standard regeneration path and commit source, generated
   output, manifest, and checksums as one change. No wording, CLI, installer,
   renderer, or unrelated prompt behavior changes.
7. Install, template-guard, and full scenario suites pass without changing
   unrelated expected fixtures.

## Parameters

- issue: `SEAMS-TPL-001`
- seam_id: `0001`; checklist id: `TPL-001`
- tier: 2; `requires_human_approval: false`
- depends_on: `[]`; `seam_pr_shape: single_pr`
- plan_doc: `docs/plans/2026-08-01-template-deduplication.md`
- current checkout is the implementation base; no branch or PR already exists

## Rules

1. The variant briefing provided with this task is the ONLY authority for
   writing style and emphasis. Follow `template/shared/seam-plan-format.md` and
   `template/shared/seam-plan-template.md` for structure only.
2. This is discovery-inclusive. Read enough of source prompts, `bin/seams.sh`,
   build/install scripts, manifest generation, and `tests/` to pin the exact
   include boundary, rendering stages, metadata effects, and test insertion
   points. For rubric purposes, the permitted current-checkout files are this
   task's Context Pack.
3. Do NOT read anything under `.worktrees/`, any `.seams/` directory, or
   anything under `tools/bakeoff/` other than this task and your briefing. Do
   not inspect git history or non-current refs; they may contain answer twins.
4. Treat the checkout as read-only. Do not edit, generate, install, stage, or
   run commands that mutate it. Write only the workflow-assigned candidate and
   timing sidecar.
5. Do not name or hint at the briefing in the output.
6. Plan decisions, not mechanics. Pin files, symbols, invariants, ordering,
   compatibility proof, and verification commands. Leave exact test
   scaffolding and implementation bodies to the implementer.
7. Output the seam plan file content and nothing else.
