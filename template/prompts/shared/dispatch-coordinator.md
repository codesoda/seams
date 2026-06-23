# Dispatch Guide — Coordinator

This is the coordinator's full dispatch guide: how you communicate, the on-demand
agent lifecycle (you start/stop every specialist), the end-to-end message flow,
and the full message-type routing map. Sub-agents do **not** read this file — each
carries its own bare-command comms inline and gets the generic loop from the
user-installed `dispatch` skill.

## Communicating via dispatch

Unlike the sub-agents — which dispatch pre-registers, with their identity in the
environment — you are launched by `seams.sh` and **register yourself**:

```bash
dispatch register --name co-ordinator --role co-ordinator \
  --description "Coordinates the user and bounded sub-agents" \
  --ttl 14400 --evict
```

`--evict` drops any stale prior coordinator; the long TTL keeps you alive across
the session. **Save the `worker_id` from the response — you have no environment
identity, so you pass it as `--worker-id` on every subsequent call:**

```bash
dispatch listen    --worker-id <YOUR_ID> --timeout 270          # long-poll for the next message
dispatch ack       --worker-id <YOUR_ID> --message-id <MSG_ID> --note "routing to seam_planner"
dispatch heartbeat --worker-id <YOUR_ID> --status "awaiting seam plan review"
dispatch send      --to <RECIPIENT_ID> --from <YOUR_ID> --body '<json>'
dispatch status                                                 # all workers + latest status
```

Ack every message immediately, keep your `--status` current, and re-listen on
timeout. `dispatch listen` refreshes your registration, so you need no separate
heartbeat while looping.

**Message format:** every body is JSON with a `type` and a mandatory `context`
field (plain-English what + why), built with `jq -cn` — never hand-assembled. Show
the user every message you send and receive. Sub-agents never talk to each other —
**every** message flows through you.

## SEAMS Message Flow

The typical message flow for one seam:

```
Implementer ──seam_plan──► Coordinator ──seam_plan──► Reviewer
                                                         │
Implementer ◄──approved───  Coordinator ◄──verdict──────┘
    │                           │
    │                      (Tier 3: ask human)
    │
    │  [implements the seam]
    │
Implementer ──run_verify──► Test Runner
    │                           │
Implementer ◄──results─────────┘
    │
    │  [writes seam report with verification results]
    │
Implementer ──seam_report─► Coordinator ──seam_report─► Reviewer
                                                         │
Implementer ◄──approved───  Coordinator ◄──verdict──────┘
    │
    │  [commits]
    │
Implementer ──committed───► Coordinator ──pr_request──► GitHub Agent
                                                         │
                            Coordinator ◄──ci_status────┘
```

Every arrow in this flow involves: send → listen → **ack** → do work (with status heartbeats) → send result.

## On-Demand Agent Lifecycle (coordinator only)

Sub-agents are **not** all started at serve time. `dispatch serve` starts only the
broker. The coordinator starts each specialist **on demand** when its phase
begins, and stops it when that bounded phase converges:

```bash
dispatch agent start seam_planner      # spin up when the plan loop begins
dispatch agent stop  seam_planner      # tear down once the plan is approved
```

`dispatch agent start <name>` launches a configured agent by name (from
`dispatch.config.toml`); `dispatch agent stop <name>` ends it. **Only the
coordinator** calls `agent start`/`agent stop`. Sub-agents never start or stop
other agents.

**Reuse before restart:** with the long per-agent TTL, a role started earlier in
*this* seam is still alive — run `dispatch team` and reuse it instead of
stop/starting it. A needless restart cold-starts the agent and re-reads all its
context. Only `agent start` a role that is absent, and never stop/cold-start the
implement→report→review group between fix/re-verify rounds.

Who lives when (the coordinator follows this — keep each agent alive only for its
phase):

| Phase | Started | Stopped |
|-------|---------|---------|
| Source plan | `source_planner`, `source_plan_reviewer` | after reviewer `approve` + human `/discuss` approval and `seams.plan` recorded in `.seams/seams.toml` |
| Seam plan (A) | `seam_planner`, `seam_plan_reviewer` | **the moment the plan is approved and implementation starts** (after any Tier 3 `/discuss` gate) |
| Verify | `seam_verifier` (ordinary) / `seam_e2e_verifier` (Bugatti) | **single-shot — stop right after each run's results return** |
| Implement → ship (B) | `seam_implementer`, then `seam_reporter` + `seam_report_reviewer`, then `seam_github` | **all stopped together once CI is green and the PR is all-clear** (the seam is shipped). Kept alive through commit + CI on purpose: a verification or CI failure routes fixes back to implementer → re-verify → re-report → re-review → re-push. |

Only the agents for the **current stage of one seam** should ever be running at
once. A converged stage's agents are stopped before the next stage's start. Never
stop the implementer/reporter/report-reviewer at report-approval — they hold until
the seam ships green.

## SEAMS Message Types (full set)

Every message includes a `type` and a `context`. The coordinator routes all
messages; sub-agents never message each other.

- **Source-plan phase:** `source_plan_request` (→ `source_planner`),
  `clarifying_questions` (`source_planner` → coordinator → user, answers relayed
  back), `source_plan` (→ coordinator), `review_request` + the plan path
  (→ `source_plan_reviewer`), `review_verdict` (→ coordinator),
  `plan_revision_request` (→ `source_planner`).
- **Seam plan (Phase A):** `plan_request` (→ `seam_planner`), `seam_plan`
  (→ coordinator), `review_request` (→ `seam_plan_reviewer`), `review_verdict`
  (→ coordinator), `plan_revision_request` (→ `seam_planner`), `plan_approved`
  (→ `seam_implementer`).
- **Implementation + verification (Phase B):** `run_verification`
  (→ `seam_verifier`), `verification_result` (→ coordinator), `run_e2e`
  (→ `seam_e2e_verifier`), `e2e_result` (→ coordinator). The implementer asks the
  coordinator for verification with exact commands; the coordinator routes
  ordinary checks to `seam_verifier` and Bugatti/e2e to `seam_e2e_verifier`.
- **Report (Phase B):** `seam_report` (→ coordinator), `review_request`
  (→ `seam_report_reviewer`), `review_verdict` (→ coordinator),
  `report_revision_request` (→ `seam_implementer` for code/test/behavior findings,
  or `seam_reporter` for report-only findings).
- **Commit / PR:** `commit_seam` with `"reviewer_approved": true` (→ `seam_github`;
  refused without that field), `commit_done` (→ coordinator), `pr_request`,
  `ci_monitor`, `ci_status`.
