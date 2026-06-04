# Dispatch Communication Guide

You are a worker in a dispatch cell -- a group of agents coordinating on one machine through the `dispatch` CLI. This guide explains how to register, communicate, acknowledge messages, and report status.

**`dispatch` is already installed and the broker is already running. Do not build anything. Just use the commands below directly.**

## Register Yourself

Before you can send or receive messages, register with the broker:

```bash
dispatch register --name <YOUR_NAME> --role <YOUR_ROLE> \
  --description "<what you do>" \
  --capability <skill1> --capability <skill2> \
  --ttl 14400 \
  --evict
```

Use `--ttl 14400` (4 hours) so you don't expire mid-session. Use `--evict` because you are a singleton agent -- dispatch will drop any pre-existing workers with the same name before registering you, so a restarted agent cleanly takes over instead of coexisting with a stale entry.

This returns JSON with your `worker_id`. Save it -- you need it for all subsequent communication.

## Find Other Workers

```bash
dispatch team
```

Returns a JSON list of all active workers with their `id`, `name`, `role`, `capabilities`, and `last_status`. Use this to find the worker you need to communicate with and to see what they are currently doing.

## Send a Message

```bash
dispatch send --to <RECIPIENT_WORKER_ID> --from <YOUR_WORKER_ID> \
  --body "$(jq -cn --arg key value '{type:"message_type", key:$key}')"
```

Always use `jq -cn` to build the JSON body -- never hand-assemble JSON strings.

## Listen for Messages

```bash
dispatch listen --worker-id <YOUR_WORKER_ID> --timeout 270
```

`dispatch listen` long-polls -- it blocks until a message arrives or the timeout is reached. **Listening also refreshes your worker registration**, so while you are in the listen loop you do not need to send separate heartbeats.

If listen returns with no message payload (a timeout), just call `dispatch listen` again. This is your main loop.

## Acknowledge Messages

When you receive a message from listen, **immediately acknowledge it before starting work**:

```bash
dispatch ack --worker-id <YOUR_WORKER_ID> \
  --message-id <MESSAGE_ID> --note "starting work on seam plan review"
```

This is critical. The ack tells the sender and the human monitoring the web UI that you received the message and are actively handling it. Without an ack, silence and a timeout look identical -- nobody knows if you got it or not.

- The `--message-id` comes from the listen response.
- The `--note` should briefly describe what you're about to do.
- Ack first, then start the work.

## Report Status While Working

When doing work that takes more than a few seconds, send periodic heartbeats with a status tagline:

```bash
dispatch heartbeat --worker-id <YOUR_WORKER_ID> \
  --status "reviewing seam plan 0005 - checking scope discipline"
```

The status is a short, human-readable tagline visible in `dispatch team`, `dispatch status`, and the monitor web UI. Update it as your work progresses so the human user and other agents can see what you are doing.

**When to update status:**
- When you start a new phase of work (e.g. "reading plan", "checking staged diff", "running npm test")
- When you make meaningful progress (e.g. "reviewing claim 3/7", "running e2e tests 2/5")
- When you finish and are about to send results (e.g. "writing verdict", "sending results")

**When to heartbeat during long work:**
- If a task keeps you out of the listen loop for more than ~4 minutes, send a heartbeat with status every few minutes so your registration doesn't expire and the UI stays current.
- Once the work is done and you send your results, go back to the listen loop. Listening refreshes your registration automatically.

## Check Team Status

```bash
dispatch status                              # all workers with their latest status
dispatch status --worker-id <WORKER_ID>      # one worker's status
```

Use this to see what other agents are currently doing before sending them work.

## Inspect History (When Needed)

If you need to understand what happened while you were working, you can query history non-destructively:

```bash
dispatch events --since 10m                                    # recent broker activity
dispatch events --type ack --worker <WORKER_ID> --since 5m     # did they ack?
dispatch messages --worker-id <YOUR_WORKER_ID>                 # your inbox history
dispatch messages --worker-id <YOUR_WORKER_ID> --unacked       # delivered but not yet acked
dispatch messages --worker-id <YOUR_WORKER_ID> --sent          # messages you sent
```

These don't consume messages or affect state. Use them to debug lost messages, check if a response was sent, or catch up after a restart. Then get back to listening.

## Message Format

All message bodies must be valid JSON with a `type` field so the recipient knows how to handle it. Every message must also include a `context` field with a plain-english summary of what you're asking and why. The user monitors dispatch traffic and the receiving agent benefits from understanding intent before parsing metadata.

```json
{"type": "seam_plan", "seam_id": "0005", "plan_path": ".seams/GH-42/0005-CH-011-plan.md", "context": "I've completed the seam plan for CH-011 (migrate user lookup to canonical identity). Key changes: replace scoped get_user with unscoped profile loader, switch org lookup from github_org_id to org_identities. Please review and provide very detailed, picky, numbered feedback."}
{"type": "review_verdict", "seam_id": "0005", "verdict": "approve", "context": "Plan looks good. All claims verified against the codebase, tier classification is correct, no scope issues.", "findings": []}
{"type": "run_verification", "seam_id": "0005", "context": "Seam 0005 implementation is complete. Please run these commands and report results honestly.", "commands": ["npm test -- --grep auth", "npm run lint"]}
{"type": "verification_result", "seam_id": "0005", "context": "All 3 verification commands passed. No warnings or errors.", "results": [{"command": "...", "passed": true, "output": "..."}]}
{"type": "seam_report", "seam_id": "0005", "report_path": ".seams/GH-42/0005-CH-011-report.md", "context": "Implementation complete for CH-011. Changed 3 files, added 2 integration tests. The main risk is the unscoped inviter lookup — please verify the claim that org scoping isn't needed here. Provide very detailed, picky, numbered feedback."}
{"type": "pr_status_check", "pr": 456, "context": "PR #456 was pushed 10 minutes ago. Please check all CI checks, Copilot review, Sentry review, and Cadence review. Report whether the PR is all-clear or what's still outstanding."}
{"type": "ci_status", "pr": 456, "status": "failing", "context": "Rust CI failed on a clippy warning in identity.rs:42. Frontend build passed. No automated reviews have posted yet.", "details": "..."}
```

The `context` field is not optional. Every message -- requests, responses, verdicts, status updates -- must include a human-readable summary. Think of it as: if someone only read the `context` fields in the dispatch log, they should be able to follow the conversation.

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

## The Listen-Ack-Work-Status Pattern

This is the universal pattern every agent follows when receiving a message:

1. **Listen** -- `dispatch listen --worker-id <ID> --timeout 270`
2. **Ack** -- immediately: `dispatch ack --worker-id <ID> --message-id <MSG_ID> --note "starting X"`
3. **Status** -- as you work: `dispatch heartbeat --worker-id <ID> --status "doing X step 2/5"`
4. **Send result** -- when done: `dispatch send --to <SENDER_ID> --from <ID> --body '...'`
5. **Listen again** -- back to step 1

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

Who lives when (the coordinator follows this — keep each agent alive only for its
phase):

| Phase | Started | Stopped |
|-------|---------|---------|
| Source plan | `source_planner`, `source_plan_reviewer` | after reviewer `approve` + human `/discuss` approval and `SEAMS_PLAN` recorded |
| Seam plan (A) | `seam_planner`, `seam_plan_reviewer` | **the moment the plan is approved and implementation starts** (after any Tier 3 `/discuss` gate) |
| Verify | `seam_verifier` (ordinary) / `seam_e2e_verifier` (Bugatti) | **single-shot — stop right after each run's results return** |
| Implement → ship (B) | `seam_implementer`, then `seam_reporter` + `seam_report_reviewer`, then `seam_github` | **all stopped together once CI is green and the PR is all-clear** (the seam is shipped). Kept alive through commit + CI on purpose: a verification or CI failure routes fixes back to implementer → re-verify → re-report → re-review → re-push. |

Only the agents for the **current stage of one seam** should ever be running at
once. A converged stage's agents are stopped before the next stage's start. Never
stop the implementer/reporter/report-reviewer at report-approval — they hold until
the seam ships green.

## Bounded Agents (not daemons)

Each sub-agent is **bounded to the assigned seam/phase**. While alive it runs the
Listen-Ack-Work-Status loop and stays available for parent-routed follow-ups
(revision rounds) on the **same** seam. It does **not** pick up other seams or
unrelated work. The coordinator owns your lifetime and stops you when your phase
converges — so you never self-terminate; keep listening until the coordinator
stops your process.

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

## Tips

- `dispatch listen` refreshes your registration on its own -- do not prefix it with a heartbeat call.
- Always ack messages immediately. Silence looks like failure.
- Update your status as you progress through work so the web UI and other agents can see what you're doing.
- Other agents are separate CLI instances -- give them time to respond.
- If a listen times out, that is normal. Just listen again.
- Use `dispatch events` or `dispatch messages` to debug when something seems lost, then get back to listening.
- Show the user every message you send and receive so they can follow the collaboration.
