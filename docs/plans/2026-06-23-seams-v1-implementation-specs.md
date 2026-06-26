# SEAMS V1 Implementation Spec Set

- **Date:** 2026-06-23
- **Status:** draft
- **Parent plan:** `docs/plans/2026-06-21-seams-meta-agent-runtime-consolidation.md`
- **Purpose:** Break the near-term implementation into small specs that produce a usable SEAMS runtime for real SEAMS-driven work before the full master plan is complete.

## V1 Target

A user can run `seams` from a project directory that already has a plan, complete guided setup if needed, start the SEAMS harness, copy a printed coordinator launch command into a second terminal, have that coordinator attach via `seams listen`, and use the monitor to observe runtime state.

V1 intentionally avoids automatic new-terminal launching, full workflow DAG execution, and complete multi-agent fan-out. Those are later layers on top of the same harness/listen contract.

## Spec Dependency Order

1. **SPEC-001 — V1 harness, setup, and coordinator-start contract**
2. **SPEC-002 — Native setup and custom TOML lifecycle hooks**
3. **SPEC-003 — In-repo Dispatch runtime and monitor import**
4. **SPEC-004 — Adapter-based coordinator launch command generation**
5. **SPEC-005 — `seams listen` worker attach contract**
6. **SPEC-006 — Special `pi-rpc` bidirectional worker runtime**
7. **SPEC-007 — README clean-start operating guide**

`SPEC-001` is the vertical slice definition. `SPEC-002` through `SPEC-005` are required for the first real usable loop. `SPEC-006` can follow once listen-based coordination works. `SPEC-007` lands when the implemented commands match the documented happy path.

---

## SPEC-001 — V1 harness, setup, and coordinator-start contract

### Objective

Implement the minimum vertical product flow: `seams` runs as the project setup/runtime harness, ensures the project is initialized, starts local runtime services, registers a coordinator worker, and prints the exact command the user should run in another terminal.

### User flow

```sh
cd ~/projects/my-project
seams
```

If not initialized:

1. `seams` reports setup is required.
2. User confirms setup.
3. User chooses default config or custom config.
4. Setup completes.

Then:

1. `seams` starts the harness/runtime server.
2. `seams` registers a coordinator worker ID.
3. `seams` prints a coordinator launch command.
4. User runs that command in another terminal.
5. Coordinator attaches by running `seams listen`.

### Requirements

- `seams` with no subcommand is the guided default entrypoint.
- The harness process remains running after setup.
- No agent starts automatically in V1.
- Coordinator startup is manual via printed command.
- The printed command must include `SEAMS_WORKER_ID`.
- The runtime must persist enough state for `seams listen` to find the active harness from the same project.
- If setup fails, do not start the harness.
- If harness startup fails, print a clear repair path.

### Out of scope

- Automatic new tab/window launch.
- Full workflow runner.
- `pi-rpc` worker pools.
- Perfect monitor feature parity.

### Verification

- Clean temp repo: `seams` prompts for setup and completes.
- Already initialized repo: `seams` skips setup and starts harness.
- Harness writes active runtime metadata.
- Coordinator worker ID is registered before the command is printed.
- Printed command is deterministic enough to assert in tests while allowing generated IDs.

---

## SPEC-002 — Native setup and custom TOML lifecycle hooks

### Objective

Move setup behavior into the `seams` binary and replace custom `setup.sh` assumptions with declarative TOML lifecycle hooks.

### Requirements

- Native setup creates/updates `.seams/` without shelling to the repo-level `setup.sh` as the default path.
- Setup can use built-in default templates/prompts/config.
- Setup can use a custom SEAMS config directory.
- Custom config is defined by TOML, not by assuming a script named `setup.sh`.
- Supported V1 hooks:
  - `pre-setup`
  - `post-setup`
  - `pre-seam`
  - `post-seam`
- Hook schema should allow future hooks without breaking compatibility.
- Hook commands run from the project root unless explicitly configured otherwise.
- Hook stdout is captured, stored, and made available to coordinator context.
- Hook stderr and non-zero exits are handled predictably and surfaced to the user.
- Hooks must not run unless defined in the selected config.

### Suggested TOML shape

```toml
[hooks]
pre_setup = "./scripts/pre-setup"
post_setup = "./scripts/post-setup"
pre_seam = "./scripts/pre-seam"
post_seam = "./scripts/post-seam"
```

or, if richer control is needed:

```toml
[[hooks.pre_setup]]
command = "./scripts/pre-setup"
cwd = "."
required = true
```

### Verification

- Default setup works with no custom config.
- Custom config path is accepted and validated.
- Missing custom config fails before modifying `.seams/`.
- `pre-setup` stdout is captured.
- `post-setup` stdout is captured.
- Hook stdout appears in the coordinator startup context.
- Failing required hook prevents setup and prints the failing command.
- Existing `.seams/seams.toml` compatibility behavior is preserved.

---

## SPEC-003 — In-repo Dispatch runtime and monitor import

### Objective

Copy/adapt the required Dispatch runtime and web monitor from `~/projects/dispatch-cli` into this repo so SEAMS owns the harness, IPC, state, and monitor UI.

### Requirements

- Dispatch runtime code is copied into this repo under SEAMS/internal naming.
- Local socket/server or equivalent IPC starts from the `seams` harness.
- Runtime supports worker registration, message queues, events, and basic status.
- Monitor web UI lives in this repo and is launched/opened by SEAMS.
- Monitor is allowed to be minimally rebranded in the first import, but must not depend on the external `dispatch-cli` checkout.
- Preserve tests from Dispatch where practical before redesigning semantics.
- Preserve prompt/body redaction posture; do not log full sensitive prompt bodies by default.

### Verification

- Harness starts and binds IPC endpoint.
- Runtime metadata records endpoint/path/port.
- Worker can register against the running harness.
- Event log records harness start, worker registration, and listen events.
- Monitor endpoint/page loads from this repo.
- Imported runtime tests pass or are explicitly mapped to new SEAMS equivalents.

---

## SPEC-004 — Adapter-based coordinator launch command generation

### Objective

Represent the coordinator as a role backed by a configurable adapter and generate the correct manual launch command for that adapter.

### Requirements

- Coordinator config supports at least:
  - role/name
  - adapter
  - model
  - prompt/system prompt files
  - optional environment variables
- V1 listen-based adapters include `pi`, `claude`, and `codex` command generation.
- Generated command always includes `SEAMS_WORKER_ID=<id>`.
- Generated command instructs the agent to run `seams listen`.
- The coordinator is not hardcoded to Pi.
- Adapter definitions expose capabilities, including whether they are listen-based or bidirectional.

### Example config

```toml
[coordinator]
adapter = "pi"
model = "anthropic/claude-sonnet-4-5"
system_prompt_file = ".seams/prompts/agents/coordinator.md"
```

### Verification

- `pi` coordinator command is generated correctly.
- `claude` coordinator command is generated correctly.
- `codex` coordinator command is generated correctly.
- Unknown adapter fails validation before harness start.
- Worker ID in command matches registered coordinator worker.
- Command generation does not require launching the agent.

---

## SPEC-005 — `seams listen` worker attach contract

### Objective

Implement the common pull-based worker communication contract used by coordinator and non-RPC agents.

### Requirements

- `seams listen` reads `SEAMS_WORKER_ID` from the environment unless explicitly passed.
- It discovers the active harness for the current project.
- It validates the worker ID and role.
- It registers or attaches the worker session.
- It returns the next message/prompt/context assigned to that worker.
- For the coordinator, the first listen returns the full coordinator startup context:
  - plan path/content summary as configured
  - setup state
  - selected config source
  - lifecycle hook outputs
  - adapter/capability instructions
  - how to request workers
  - expected SEAMS process rules
- Listen events are logged.
- Missing/invalid worker ID produces a clear error.
- No active harness produces a clear error.

### Open decision for this spec

Decide whether V1 `seams listen` is one-shot, long-polling, or streaming. The recommended first implementation is one-shot or long-polling with explicit timeout because it is easiest to test and works across CLI agents.

### Verification

- Missing `SEAMS_WORKER_ID` fails clearly.
- Unknown worker ID fails clearly.
- Valid coordinator worker receives coordinator prompt/context.
- Repeated listen either returns the next queued message or a documented no-message response.
- Hook outputs are present in coordinator context.
- Listen action creates observable events for the monitor.

---

## SPEC-006 — Special `pi-rpc` bidirectional worker runtime

### Objective

Add managed `pi-rpc` workers with live bidirectional communication, distinct from listen-based adapters.

### Requirements

- `pi-rpc` workers are launched and supervised by SEAMS.
- Runtime starts `pi --mode rpc` or the configured equivalent.
- Runtime sends JSONL commands to stdin.
- Runtime parses JSONL events from stdout.
- `agent_end` marks the worker idle.
- Runtime supports prompt, follow-up/steer where supported, abort, terminate, and restart.
- `pi-rpc` workers do not need to call `seams listen`.
- Agent definitions can include keep-alive policy.
- Agent definitions can request long cache retention; SEAMS sets `PI_CACHE_RETENTION=long` for those workers.
- Keep-alives must reuse the relevant stable session/prompt prefix; arbitrary heartbeat prompts are not considered sufficient cache warmers.

### Suggested config

```toml
[[agents]]
name = "research-worker"
adapter = "pi-rpc"
model = "anthropic/claude-sonnet-4-5"

[agents.keepalive]
enabled = true
interval = "45m"
cache_retention = "long"
```

### Verification

- Stub `pi-rpc` process receives JSONL prompt and emits events.
- Runtime parses events and stores them.
- `agent_end` changes worker state to idle.
- Abort command reaches busy stub worker.
- Termination stops idle worker.
- Keep-alive schedule is computed correctly.
- `PI_CACHE_RETENTION=long` is present when configured.
- Tests do not require real Pi or model access.

---

## SPEC-007 — README clean-start operating guide

### Objective

Update `README.md` so a user can go from a clean repo with an existing plan to a running SEAMS project.

### Requirements

Document:

1. Installing/building the `seams` binary.
2. Entering the target project directory.
3. Running `seams`.
4. Setup detection and confirmation.
5. Default templates/prompts/config vs custom config.
6. Custom TOML lifecycle hooks at a high level.
7. Starting the harness.
8. Copying the printed coordinator command into another terminal.
9. Coordinator calling `seams listen`.
10. Opening/launching the SEAMS monitor.
11. What to expect once the coordinator is attached.
12. Basic troubleshooting:
    - no active harness
    - missing `SEAMS_WORKER_ID`
    - setup failed
    - monitor not reachable

### Verification

- README commands match actual CLI behavior.
- Happy-path guide works in a temp repo or documented fixture.
- Troubleshooting messages correspond to real error output.

---

## Cross-Spec Definition of Done

- Existing behavior is preserved unless this spec explicitly replaces it.
- Tests use temp dirs and stub workers where possible.
- Real model access is not required for automated tests.
- Prompt bodies are not logged by default.
- Errors include repair paths.
- The monitor can observe every important state transition introduced by the slice.
- Documentation changes land with the user-facing behavior they describe.

## First Usable Milestone

The first milestone is complete when SPEC-001 through SPEC-005 are implemented and tested. At that point SEAMS is usable for real work with a manually launched coordinator and listen-based communication.

SPEC-006 then improves automation and runtime quality for managed `pi-rpc` worker agents. SPEC-007 makes the implemented flow discoverable and repeatable for users.
