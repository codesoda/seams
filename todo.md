# TODO: Consolidate SEAMS durable-state commands

> **Superseded (2026-07-21):** the consolidation described below is
> substantially shipped (`seams record`, single routing function, demoted
> front matter, ledger-derived progress). The audited residual items (R1–R4)
> and their closure plan live in
> `docs/plans/2026-07-21-hybrid-seams-commit-slots.md` — see "Residual
> todo.md items" and CH-001 there. This file is retained for backstory until
> R1–R3 close, then retired per R4.

## Status

**Do not merge draft PR #3 unchanged.** It demonstrates receipt-backed approval gates, but its public `seams gate` namespace adds a second mutation model beside the uncommitted `seams transition` checkpoint work. Consolidate the user-facing interface before continuing.

**Update (2026-07-13, after deep review of `cmd_transition` and the PR #3 diff):** consolidation is not just preferable — it is forced. The two designs are mechanically incompatible: `seams transition` stores state by mutating artifact front matter, while PR #3 binds gate receipts to the SHA-256 of the whole artifact file. Any front-matter transition after an approval would invalidate that approval's receipt. One model must own durable state; digest-bound records win, and front matter is demoted (see "Design decisions" below).

## Backstory: the false approval problem

A prior SEAMS coordinator session accepted checkmarks in a GitHub PR description as proof that two required gates had happened:

- a `master-plan-reviewer` approval; and
- a human `/discuss` approval.

Those checkmarks were self-reported prose, not verifiable SEAMS evidence. The coordinator then skipped both gates and proceeded with the work. Later in the same session, a Tier-3 `/discuss` gate failed to start three times; the cancelled Monitor launches were not durably recorded and the session had no actionable blocked state.

The system therefore needs to distinguish a real, current approval from a narrative claim about one. GitHub descriptions/checklists, chat statements, agent summaries, and artifact front matter must never be sufficient proof by themselves.

## Required safety properties

1. Approval is backed by a structured receipt, not free text.
2. A receipt is tied to the canonical artifact path and its current content digest.
3. Editing the artifact makes prior approval stale and routes it back to review.
4. Human approval is tied to an explicit completed `/discuss` verdict/source.
5. A cancelled or failed `/discuss` attempt never advances the artifact; it produces a durable blocked state with a diagnostic next action.
6. A restarted coordinator can determine what remains without trusting its own memory or a PR description.
7. Existing legacy projects must not acquire approval merely because PR prose says they were reviewed.

## The command-surface problem

Two partially overlapping designs now exist:

- Draft PR #3 adds `seams gate approve|fail|digest|check` for receipt-backed gates.
- Separate uncommitted WIP adds `seams transition <artifact> <event> [value]` for reviewer/human approval plus implementation, verification, commit, and handoff checkpoints.

Shipping both would make the workflow needlessly difficult for agents:

- Which command records an approval?
- Which command records a failed human review?
- Is an implementation boundary a gate or a transition?
- When must `gate check` be called versus `state`?

The subtle distinction is dangerous because agents will either select the wrong command or need long, brittle prompt instructions to decide. The command model should not be the source of workflow complexity.

Neither half suffices alone:

- **`transition` alone does not solve the trust problem.** `seams transition <plan> review-approved` takes zero evidence — no source, no session id. Any agent (including a coordinator trusting PR prose) can call it, or simply edit the front matter directly. It provides restart-safe checkpoints and ordering enforcement (its `commit-recorded` SHA validation via `rev-parse` + ancestor checks is worth keeping), but a false approval remains one command away, and it has no durable failed/cancelled `/discuss` state — the exact backstory failure.
- **`gate` alone covers only approvals.** It has no `started`/`verified`/`committed`/`handoff` checkpoints, so operational resume still depends on front matter (see incompatibility above). Its `seams set plan` ordering is also wrong: it demands receipts before recording the plan path, while `state`'s `master_plan_unrecorded` flow correctly says record the draft first, then review.

## Consolidation decision

Expose **one mutating command**: `seams record`.

Keep `seams state` and `seams progress` as the normal read commands. Do not expose public `gate`, `checkpoint`, or raw `transition` command families.

```bash
# Always inspect the durable route first.
seams state

# Record the outcome required by that route.
seams record <artifact> --outcome <value> --source <structured-evidence>
```

`seams state` is authoritative. Its `next_action` must include the exact copyable `seams record ...` command shape required at the current stage, so the coordinator does not have to classify an operation as a gate versus checkpoint.

At genuinely branched stages there is more than one legal next record (see "Design decisions" #5); `state` must list all of them, each with a one-line "use when".

### Examples

```bash
# Reviewer approval is next.
seams record docs/plans/2026-...md \
  --outcome approved --source agent-session:<reviewer-session-id>

# Human /discuss approval is next.
seams record .seams/GH-123/0001-plan.md \
  --outcome approved --source discuss-session:<completed-session-id>

# The Monitor launch/session failed or was cancelled.
seams record .seams/GH-123/0001-plan.md \
  --outcome cancelled --source monitor:<monitor-id>

# Verification or handoff is the next durable boundary.
seams record .seams/GH-123/0001-plan.md \
  --outcome verified --source verifier-session:<session-id>
```

The CLI infers the expected record type from the artifact and its current state. It rejects an outcome/source combination that is not legal at that point.

## Design decisions (resolved 2026-07-13)

### 1. Post-approval edits vs. digest staleness — progress state lives outside the plan document

The current process requires editing the master plan after every seam (progress notes, checkbox ticks, traceability). Under strict digest binding, every such edit would invalidate the master plan's approval and force a full re-review each seam. That collision is resolved by separating the two kinds of content:

- **The approved plan document becomes immutable after approval.** Any hand edit legitimately invalidates approval and routes back to review — that is the safety property working as intended, and it now only fires on real content changes.
- **Checklist/progress state and all state transitions live in the append-only records ledger, not in the plan document.** Checklist rollup is *derived*: each seam plan's static `checklist_ids` metadata plus the ledger's `committed`/`complete` records tell `seams progress` exactly which checklist items shipped, in which seam, at which commit. No document editing required.
- **Not `seams.toml`.** The toml was considered as the home for checklist state, but it is a read-modify-write config file: a poor fit for append-only history, easy to clobber, and it would create a second mutable state store beside the ledger. `seams.toml` stays config-only (`issue`, `branch_prefix`, `plan`, `done`).
- **Git durability escape hatch:** the ledger is gitignored, but the master plan is committed. If cross-clone traceability in the committed plan is still wanted, provide a CLI-mediated sync (e.g. at commit/handoff boundaries, `seams record` regenerates a marked traceability section in the plan and re-baselines the digest in the same atomic operation). Hand edits still invalidate; only CLI-mediated sanctioned updates re-baseline.

### 2. Front matter is demoted to static descriptive metadata

Front matter keeps only identity fields written at creation time: `artifact`, `issue`, `seam_id`, `title`, `tier`, `tier_rationale`, `checklist_ids`, `seam_kind`, `requires_human_approval`, `depends_on`, `created_by`, `created_at`. All lifecycle fields (`status`, `review_verdict`, `human_approval`, `implementation_status`, `commit`, `handoff_status`, `revision_target`) move to the ledger. `seams progress`, `seams summary`, and `seams matter` consumers must read lifecycle truth from the ledger. Note the dirty WIP moved `template/shared/front-matter.md` in the opposite direction; that documentation must be rewritten, not merged.

### 3. The outcome vocabulary is the full `cmd_transition` state machine, not the summary table below

The WIP's `cmd_transition` encodes semantics the table omits and which must be ported behind `seams record`:

- `approve_with_notes` as a distinct approval value;
- report `changes_requested` with a required target (`--target implementation|report`) that routes to different next stages;
- `superseded` as a terminal outcome (rejected once handoff is complete);
- review reset (`review-pending` equivalent) when an artifact re-enters review;
- two-phase commit (`commit-started` intent → `commit-recorded` reconcile) with SHA validation via `git rev-parse` + `merge-base --is-ancestor`;
- `plan_only` seam kind with its distinct commit/handoff path;
- the report/plan coupling rules (`report_plan_ready`, "an active report owns the lifecycle").

None of this complexity disappears — it moves inside the CLI, which is the point: agents copy commands from `state`; they never carry the state machine in prompts.

### 4. Provenance: evidence owners record their own outcomes

Receipts validate structure, not truth — a coordinator could still type a fabricated `--source`. The design mitigation is that recording is pushed to the evidence owner wherever possible: reviewer/verifier subagents have bash, so **they run `seams record` as the final act of their own session**, rather than reporting a verdict for the coordinator to transcribe. Agent prompt rework must reflect this. (Full cryptographic provenance is out of scope for a shell CLI; the goal is that a false approval requires deliberate fabrication, never an accident of trusting prose.)

### 5. One routing function feeds every surface

Implement a single internal `legal_records_for(artifact, state)` function that emits every legal `seams record ...` invocation (with a one-line "use when") for the current stage. It powers:

- `seams state` — primary `next_action` plus the full legal-alternatives block at branched stages (post-approval: `started` vs `superseded`; post-report-review: `changes_requested --target implementation` vs `--target report` vs `approved`; failed `/discuss`: retry vs `cancelled`);
- `seams progress` — the per-seam next-record command on each in-flight row;
- `seams state --expect <stage>` for scripts such as the GitHub handoff agent;
- `seams record` rejection messages — an illegal record fails by printing the commands that *are* legal right now.

One function, several read surfaces: no divergence, and agents never compose a record command from memory.

## Internal model (not agent-facing)

`seams record` may use an append-only receipt/checkpoint ledger under `.seams/<issue>/gates/` or a renamed neutral directory such as `.seams/<issue>/records/`.

Each record should include at least:

- canonical project-relative artifact path;
- SHA-256 digest of the artifact at recording time;
- inferred record type and expected actor role;
- outcome/verdict;
- structured source identifier;
- timestamp and SEAMS issue identifier.

The CLI computes the digest itself. Agents should not need a separate `digest` command or a manually copied digest flag. `seams state` validates current records automatically, so a separate public `check` command should not be necessary. An optional `seams state --expect <stage>` may be useful for scripts such as the GitHub handoff agent.

The ledger can represent both governance and operational facts (summary — the authoritative event semantics are Design decision #3):

| Current concept | Consolidated record outcome |
| --- | --- |
| reviewer approval | `approved` (or `approved_with_notes`), with `agent-session:` evidence |
| human `/discuss` approval | `approved`, with `discuss-session:` evidence |
| cancelled/failed human review | `cancelled` or `failed`, with `monitor:` evidence |
| reviewer changes requested | `changes_requested` (reports: `--target implementation\|report`) |
| implementation began | `started` |
| verification completed | `verified`, with verifier evidence |
| commit recorded | `committed`, with commit SHA/evidence |
| PR/CI handoff complete | `complete`, with PR/handoff evidence |
| artifact abandoned | `superseded` (rejected after handoff completes) |

Source prefixes and artifact state determine what is accepted. In particular, a PR URL, checkbox string, chat sentence, or front-matter field must fail validation where structured reviewer or discuss evidence is required.

## Migration / cleanup work

1. Rework draft PR #3 from `seams gate ...` to `seams record ...` before review.
2. Do **not** merge the pre-existing dirty `seams transition` WIP wholesale.
3. Port the restart-safe lifecycle pieces of that WIP behind `seams record` per Design decision #3 (including the commit SHA validation); remove the raw `review-approved` and `human-approved` events entirely.
4. Remove every agent, template, generated-agent, documentation, help text, and test reference to public `seams gate`, `seams checkpoint`, or `seams transition` APIs.
5. Rewrite `template/shared/front-matter.md` (and dependent templates) for the demoted static-metadata role per Design decision #2 — do not merge the WIP's expansion of lifecycle front matter.
6. Point `seams progress`, `seams summary`, and any `seams matter`-based catch-up flows at the ledger for lifecycle truth; derive checklist rollup from `checklist_ids` + records per Design decision #1.
7. Update `docs/seams-process.md` ("plan document updated with progress notes") and related docs to the immutable-post-approval plan + ledger-derived progress model, including the CLI-mediated traceability sync if adopted.
8. Rework agent prompts so reviewers/verifiers record their own outcomes in-session (Design decision #4).
9. Fix `seams set plan` ordering: recording the draft path comes first; review receipts come after (reverse PR #3's gating).
10. Rebuild `build/pi/agents/` from templates after the source prompt changes.
11. Keep existing commands such as `seams state`, `seams progress`, `seams info`, and `seams set plan`; they serve distinct read/setup roles and are not part of this mutation-command consolidation.

## Acceptance tests

- A coordinator cannot record approval from PR prose, a checkbox, arbitrary free text, or front matter.
- Invalid actor role, source, artifact path, outcome, or stale digest is rejected.
- Editing an approved artifact invalidates its approval and routes `seams state` back to review.
- Ticking a checklist item / recording seam progress requires **no** edit to an approved master plan, and its approval receipt stays current across an entire multi-seam session.
- If the CLI-mediated traceability sync is adopted: a CLI sync keeps the approval current; the byte-identical edit made by hand invalidates it.
- A cancelled/failed `/discuss` record yields a visible blocked state and never a ready state.
- A normal reviewer -> human -> implementation -> verification -> commit -> handoff sequence can be resumed after a fresh session using only `seams state` and `seams record`.
- `seams state` prints a correct, copyable next `seams record` command at every incomplete stage; at every branched stage it lists **all** legal record commands and only those, and the same set is what `seams record` enforces (shared routing function).
- Report revision targets route correctly: `changes_requested --target implementation` reopens implementation; `--target report` reopens only the report.
- `commit-recorded`-equivalent records reject SHAs that are not commits in the repository or not reachable from HEAD.
- `seams progress` derives checklist/seam rollup from the ledger without reading lifecycle front matter.
- Grep-based tests confirm that baked agent prompts contain no obsolete public mutation commands.
- Shell syntax, scenario tests, build, and diff checks pass.
