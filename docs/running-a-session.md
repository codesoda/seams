# Running a SEAMS Session

This document describes the concrete user experience of running a SEAMS session. SEAMS runs as a single Pi session: a parent **coordinator** that spawns specialist SEAMS subagents with Pi's `Agent` tool.

## One-Time Setup (per project)

```bash
cd ~/projects/my-project
seams setup          # or: bash ~/projects/seams/bin/seams.sh setup
```

Setup wires this checkout to the SEAMS template:

- `.seams/seams.toml` — real local file: issue/session slug, `branch_prefix`, optional `plan`, and optional `[tools]` registry.
- `.seams/config/<file>` — per-file config links (override with `--config <dir>`); the shared methodology is baked into the agents, not linked.
- `.pi/agents/<agent>.md` — the SEAMS specialist subagents (planner, reviewer, implementer, verifier, reporter, github, …).
- `.pi/settings.json` — project-local install of the pi-subagents extension; this is what gives the coordinator the `Agent` tool.

Pi must be installed and on PATH (https://pi.dev).

On a fresh setup from a main checkout, `seams setup` offers to create an isolated git **worktree** (recommended) and re-roots into it — keeping SEAMS's many small branches and destructive verification off your main checkout. Override the location with `--worktree-dir <dir>` (default `.worktrees`, relative to the main checkout unless absolute); skip with `--no-worktree`.

If the consumer repo provides `<config dir>/setup-hook.sh`, setup runs it **last** from the final repo/worktree root (with `SEAMS_*` env) for project-specific provisioning — e.g. a database and a pre-warmed build. A hook failure fails setup. Setup and lifecycle hooks may safely run the idempotent `seams tool add <name>` command against the final checkout.

### Tool registry

Setup declares only the `seams` CLI as a baseline required capability. This gives every specialist an explicit availability nudge; all project helpers remain opt-in. Projects can add ordered required and optional executable basenames to the session or to a selected custom config's `seams.toml`:

```toml
[tools]
required = ["seams", "gh"]
optional = ["discuss", "inspect"]
```

For both explicit `--config` and an accepted `docs/seams_config`, setup merges only this `[tools]` subtree: existing session entries keep their order, unseen custom entries append, and required/optional conflicts fail rather than changing classification. Other custom `[seams]` state is ignored, and reruns preserve hook/project additions.

`seams tools [--json]` performs validated command-v-style PATH lookup only, including for the required `seams` entry. It never invokes a configured executable or checks installation packages, versions, authentication, accounts, services, or network access. `available` proves only that an external executable resolved on that PATH. Missing optional tools exit 0; missing required tools print the complete packet and exit 1; malformed declarations emit an error packet and exit 2.

## Lifecycle Hooks (`.seams/hooks.toml`)

Beyond the one-shot setup hook, `.seams/hooks.toml` binds **lists of shell commands** to lifecycle events. Setup provisions it: a `hooks.toml` in your project config dir takes precedence (linked, so the committed file stays source of truth); otherwise the template's fully commented example file is copied — hooks are strictly opt-in. Events are anchored to deterministic CLI touchpoints (the records ledger, `seams verify`, setup, session start), so they fire even if an agent never thinks about them:

| Event | Fires |
|---|---|
| `setup_start` / `setup_complete` | around `seams setup` |
| `session_start` | every coordinator launch |
| `seam_start` | a seam plan is recorded approved (implementation begins) |
| `seam_end` | handoff complete, or the seam superseded |
| `pre_verify` | before each `seams verify` capture runs its command |
| `session_done` | `seams set done true` succeeds |

```toml
[[hook]]
event   = "seam_start"
run     = ["~/projects/clean.sh"]   # e.g. keep the target dir lean per seam
on_fail = "warn"                    # warn (default: log + continue) | fail
```

Commands run in order from the repo/worktree root with `SEAMS_EVENT`, `SEAMS_ROOT`, `SEAMS_ISSUE`, and (for seam-scoped events) `SEAMS_SEAM_ID`/`SEAMS_ARTIFACT`/`SEAMS_STAGE`. Idempotent re-records don't re-fire hooks.

**Output contract:** a hook's stdout is injected into the output of the seams command that fired it — so hooks can talk back to the process (a `pre_verify` hook printing "only 3GB free — prefer incremental builds" lands in the verifier's context; `session_start` output is spliced into the coordinator's kickoff). Silence or trim noisy commands by piping (`… >/dev/null`, `… | tail -1`); injection is capped at the last 30 lines per command. Stderr is never injected. A failing `on_fail = "warn"` hook injects a one-line notice so the process sees it rather than it dying silently in a log. Each fire writes its full transcript (commands, stdout, stderr, exit codes) to `.seams/hooks/{datetime}-{event}.log`, mirrored into the chronological aggregate `.seams/hooks.log`.

## Starting a Session

```bash
cd ~/projects/my-project
seams            # set up if needed, then start the coordinator session
seams run        # start (or resume) the coordinator session
seams state      # print phase + durable restart stage + next action
seams progress   # show shipped, in-flight, and pending-handoff seams
seams tools      # PATH-only snapshot of required SEAMS + configured helpers
seams handoff    # focused live PR range proof/status, only at stage: handoff
seams status     # print current status
seams cleanup    # pick finished worktrees, or tear down the current session
```

`seams run` starts the parent Pi coordinator session: it reads `.pi/agents/coordinator.md` (front matter → Pi flags, body → system prompt), preloads `seams state`, `seams progress`, and exactly one `seams tools` snapshot, and then drives the workflow — spawning specialist subagents from `.pi/agents/` with the `Agent` tool as each phase needs them. The coordinator trusts/reuses the tool snapshot until its config or PATH changes rather than repeating command discovery. Only when the initial durable stage is `handoff`, startup appends exactly one separate `seams handoff` text packet after tools; unresolved tools/handoff packets are still injected so their guards reach the coordinator without aborting startup. Tool presence never replaces handoff's live, commit-anchored GitHub proof. You only talk to the coordinator.

### Session recovery and lineage

`seams sessions [--seam <id>] [--role <role>] [--last] [--json]` queries the
latest collected row for every Pi session associated with the configured issue.
The table exposes names, roles, agent IDs, Pi session IDs, model/spend, and an
explicit session kind. `seams sessions --last --role seam-plan-reviewer --json`
is the supported way to recover the most recent reviewer handle; do not parse
`.seams/*/records/usage.jsonl` directly. Agent IDs are process-local resume
handles and work only while the coordinator process that launched them still
owns its runtime record. Pi session IDs/files remain durable after restart.

Persisted pi-subagents children carry two separate lineage mechanisms:

- the Pi session header's `parentSession` path links the child file to its
  immediate parent without copying the parent's conversation; and
- a `pi-subagents.lineage` custom entry with schema
  `pi-subagents.lineage.v1` classifies the file as a top-level or nested
  subagent and records child, parent, root, agent, and parent-agent identities.

The `parentId` on ordinary Pi JSONL entries is only an intra-session event-tree
link. It is never a parent session ID. Pi also uses header `parentSession` for
ordinary forks, so SEAMS classifies a session as `subagent` or
`nested_subagent` only when the explicit custom entry is present. Primary,
forked, and pre-lineage files remain readable and report `session_kind:
unknown`; SEAMS does not guess from generated names or prompt text.

The coordinator starts up, reads its prompt and state, and presents the current status. `seams state` includes a durable `stage:` derived from the records ledger, so a new Pi process routes to the next unfinished action rather than replaying an approved review:

```
SEAMS session for GH-42.
Current status: CH-003 committed, CH-004 next.
Plan: docs/plans/my-feature-plan.md

What would you like to work on?
```

## Restart-Safe, Evidence-Backed Records

Workflow decisions live in an append-only records ledger (`.seams/<issue>/records/ledger.jsonl`), not in Pi/subagent transcripts, artifact front matter, or PR prose. Reviewer verdicts, Tier 3 human `/discuss` verdicts (including failed or cancelled attempts), implementation/verification boundaries, the two-phase commit, and post-commit handoff are all recorded with the one mutating command:

```bash
seams state    # durable route + the exact legal record commands right now
seams record <artifact> --outcome <value> --source <structured-evidence>
```

`seams record` infers the record type from the artifact and its current stage, and rejects any outcome/source combination that is not legal right now — printing the commands that are. Whoever owns the evidence records the outcome: reviewers, verifiers, the implementer, and the GitHub agent run `seams record` inside their own sessions; the coordinator records only completed `/discuss` verdicts (`discuss-session:<id>`), failed/cancelled attempts (`monitor:<id>`), and superseding.

Every record binds the artifact's path and a SHA-256 digest. Plan approvals on slot-declaring plans bind a projected digest that excludes `commit_slots` and the Planned Commits section (the reviewer's also binds the verification-command multiset), so slot re-cuts keep those approvals. Any other hand edit makes approvals stale and `seams state` routes the artifact back to review. All other records stay whole-file digest-bound. Structured evidence is mandatory — a PR checkbox, chat sentence, or front-matter field never satisfies a gate. At handoff, `seams handoff` uses the ledger's full commit SHA plus immutable GitHub comparisons: the PR head must contain the commit and its base must exclude it. This accepts pushed fixup descendants but rejects stale branch-matching PRs and later stacked PRs that only inherit the commit. An OPEN seam PR is watch-ready, not complete; an OPEN base-plan PR is record-ready; a MERGED PR requires reconciliation. Ambiguity, API/proof failure, closed-only results, and ledger damage select nothing. Resolution covers only the focused artifact, while checkout branch is diagnostic. This live data remains outside `seams.state.v1`, `seams.progress.v1`, and the ledger. `seams set done true` refuses while a non-superseded seam is incomplete.

The ledger persists routing facts, not bulky evidence: full numbered reviewer findings and exact verifier output remain in persisted specialist sessions, while detailed live CI output remains in GitHub. The recorded `--target implementation|report` preserves whether a rejected report returns to implementation or report editing. If Pi stops after `changes_requested` was recorded but before findings were delivered, the new coordinator must recover the reviewer session (or, if unavailable, re-run that review); free-text findings are intentionally not copied into the ledger. At `report_write`, unavailable verifier evidence is rerun rather than reconstructed from prose. Approved verdicts and accepted human gates never depend on those transcripts and are not repeated.

## The Working Session

Once everything is running, you only interact with the coordinator terminal.

### Tier 1/2 Flow (informational)

```
You:  Let's start CH-004.

Coordinator:  Sending to implementer for discovery...
              [spawns implementer subagent...]

              Implementer completed discovery for CH-004.
              Seam plan written: .seams/GH-42/0004-CH-004-cleanup-imports-plan.md
              Sending to reviewer...
              [implementer ↔ reviewer iterate until plan approved]

              Reviewer approved the plan (Tier 1 — docs/config/test-only).
              Summary: Clean up unused imports across 3 files.
              Proceeding with implementation.

              [implementer works, sends verification to the verifier subagent...]
              [implementer continues working while tests run...]
              [verifier subagent reports results back...]

              Seam report written: .seams/GH-42/0004-CH-004-cleanup-imports-report.md
              [implementer ↔ reviewer iterate until report approved]
              Reviewer approved the report.

              Staged files:
              - src/auth/session.rs
              - src/routes/onboarding.rs
              - src/routes/billing.rs

              Committing.
              Draft PR #468 created (independent to main).
              Monitoring CI...

              [github subagent monitors checks and automated reviews
               per _ci-review.md guidance...]

              CI passed. Automated reviews clear.
              PR #468 is ready. Next seam: CH-005.
```

### Tier 3 Flow (blocks for human approval)

The coordinator pauses twice — once before implementation starts, once before the final commit and any publication:

```
You:  Let's start CH-009.

Coordinator:  Sending to implementer for discovery...
              [spawns implementer subagent...]

              Seam plan for CH-009 approved by reviewer.
              Tier 3 — behavior/schema change.

              Summary: Add user_identity_id column to user_orgs table,
              backfill existing rows from user_identities.
              Merge strategy: stack on PR #453.

              Risk:
              - Migration on 50K-row table with FK constraint.
              - Backfill could fail if orphaned user rows exist.

              Full plan: .seams/GH-42/0009-CH-009-identity-column-plan.md

              Approve to start implementation?

You:  yes

              [implementer works, sends verification to the verifier subagent...]
              [implementer continues while tests run...]
              [verifier subagent reports results...]
              [implementer ↔ reviewer iterate on report until approved...]

              Seam report for CH-009 approved by reviewer.
              Tier 3 — staging for your approval.

              What changed:
              - migrations/20260415_add_user_identity_id.up.sql — adds column + FK
              - crates/db/src/repos/org.rs — dual-write to new column
              - crates/api/tests/org_identity_tests.rs — 3 new integration tests

              Staged files:
              - migrations/20260415_add_user_identity_id.up.sql
              - migrations/20260415_add_user_identity_id.down.sql
              - crates/db/src/repos/org.rs
              - crates/api/tests/org_identity_tests.rs
              - docs/plans/my-feature-plan.md

              Diff: +87 -12 across 5 files
              Full report: .seams/GH-42/0009-CH-009-identity-column-report.md

              Approve to commit?

You:  approved

              Committed: "Add user_identity_id to user_orgs with backfill"
              Pushing to feat/gh42-ch009-identity-column...
              Draft PR #467 created, stacked on #453.
              Monitoring CI...

              [github subagent monitors checks and automated reviews
               per _ci-review.md guidance...]

              CI checks passed. Copilot reviewed — no issues.
              Sentry — no new issues flagged.
              PR #467 is ready for human review.

              Next seam: CH-010 (migrate reads to use user_identity_id).
```

### Plan-Only Seams

When discovery reveals a checklist item is already satisfied:

```
You:  What's next?

Coordinator:  Next is CH-011. Sending to implementer for discovery...
              [spawns implementer subagent...]

              Seam plan for CH-011 — plan correction only.
              Tier 1 — no code changes.

              Discovery found that CH-011 is already satisfied by earlier seams.
              The onboarding runtime already uses canonical user_id lookups.
              Proposed plan change: mark CH-011 as complete, next seam is CH-011b.

              Reviewer approved.
              Updating plan document.
              Done — CH-011 marked complete. Moving to CH-011b.
```

### Review Iteration

When the reviewer requests changes:

```
Coordinator:  Seam report for CH-005 reviewed.
              Reviewer verdict: Request changes.

              Issues found:
              1. Claims vs reality: report says auth_handler.rs is unchanged,
                 but the diff shows a modified error path at line 142.
              2. Deferred cleanup: missing // TODO @agent: CH-008 marker
                 at src/auth/session.rs:67.

              Sending findings back to implementer...
              [implementer fixes, re-verifies, re-presents...]

              Updated report reviewed. Reviewer approved.
              Staged files: [list]
              Approve to commit?
```

## Summary

One command starts a SEAMS session:

```bash
seams            # set up if needed, then start the coordinator
```

From there, you talk to the coordinator. It spawns the specialist subagents and drives everything else.
