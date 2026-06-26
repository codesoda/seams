# Feedback: SEAMS Meta-Agent Runtime Consolidation

Review target: `docs/plans/2026-06-21-seams-meta-agent-runtime-consolidation.md`

## Overall assessment

This is a strong **master plan**. Read at that level, it does the right thing: it defines the product direction, locked decisions, migration phases, compatibility posture, and long-term runtime shape without trying to prescribe every implementation seam.

My original concern that the plan is “too large” should be reframed: it is appropriately broad for a master plan, but several areas should be treated as **required child-spec decisions** before implementation starts. The master plan does not need to solve all of them inline; it should make clear that smaller implementation specs will resolve them.

## Recommended master-plan additions

### 1. Add a “Child specs required before implementation” section

Suggested child specs:

- **CLI/package shape spec** — implementation language, package/build layout, binary install path, test harness, and how `setup.sh` / `/seams` locate `seams` during migration.
- **Dispatch import spec** — exact import inventory, module boundaries, tests copied, what remains verbatim, what is renamed, and what is explicitly excluded.
- **Compatibility CLI parity spec** — `seams run/status/cleanup` behavior matching current scripts before runtime redesign.
- **State model spec** — ownership of `.seams/seams.toml`, `.seams/state.toml` or `.seams/workflow-state.toml`, process IDs, checkpoints, outputs, and compatibility fields.
- **Pi RPC runtime spec** — subprocess protocol, JSONL event parsing, idle detection, abort/terminate behavior, stub-worker tests, and log redaction guarantees.
- **Coordinator attach spec** — v1 terminal UX, message routing, replay/scrollback expectations, busy-state behavior, and reattach semantics.
- **Monitor scope spec** — imported Dispatch monitor parity first, then SEAMS branding, workflow state, and controls.
- **Worker safety spec** — read-only pool enforcement, tool restrictions, single write-owner guarantees, and validation rules.

### 2. Explicitly distinguish master-plan phases from implementation seams

The plan already says scope areas are backlog, not seams. Consider strengthening that note: phases are migration strategy and dependency order, while implementation specs/seam plans should carve the smallest safe behavior-preserving slices from the live code.

### 3. Make “copy before redesign” a child-spec gate

The master plan has the right principle: copy Dispatch primitives with behavior and tests intact before adapting. A child spec should make this testable by defining:

- copied paths/symbols,
- expected compile/test surface,
- allowed namespace changes,
- forbidden semantic changes in the import slice,
- when Pi RPC changes may begin.

### 4. Resolve state ownership before workflow/runtime implementation

The master plan uses `.seams/state.toml`; the workflow-definition plan discusses `.seams/workflow-state.toml` as an open question. That is fine at master-plan level, but a child spec should lock the state model before implementing workflow checkpoints or process lifecycle persistence.

### 5. Treat coordinator attachability as its own product surface

The coordinator being human-facing is central to SEAMS. Because Pi RPC is headless JSONL, attachability should not be treated as a small implementation detail. A child spec should define the minimum viable `seams run` / `seams attach` UX and avoid accidentally turning CH-006 into an unbounded TUI project.

### 6. Split monitor expectations by maturity

FR-16 is a good end-state requirement, but child specs should split it into:

1. copied Dispatch monitor still works,
2. SEAMS language/branding,
3. workflow/coordinator state display,
4. interactive controls.

Only the first level should be required during import/parity work.

### 7. Promote safety invariants into implementation acceptance criteria

The master plan correctly names safety constraints. Child specs should turn these into tests/validation:

- default logs do not include full prompt bodies or sensitive content,
- Pi RPC tests use stub workers and do not require real model access,
- read-only pools cannot receive write-capable tools,
- write-capable workflow nodes have one clear owner,
- invalid workflow/agent references fail before launching workers.

## Conclusion

As a master plan, this is directionally sound and should stay broad. The main improvement is to explicitly state which implementation specs must be written before coding each major area. That preserves the plan’s role as the roadmap while preventing early seams from mixing code import, product rename, runtime replacement, workflow execution, and coordinator UX redesign all at once.
