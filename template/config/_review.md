# Review Process

How seam plans and reports are reviewed for the cadence project.

## Review Tool

The reviewer is a separate subagent the coordinator launches with the artifact path; it reads the artifact alongside relevant context and returns its verdict.

## What the Reviewer Receives

### For Plan Reviews

The reviewer reads:
1. The seam plan file.
2. The plan document (to understand the checklist item's scope and intent).
3. Prior seam plans and reports in sequence (to understand what has already been done).
4. `git log --oneline -20` (to see recent commits).

### For Report Reviews

The reviewer reads:
1. The seam report file.
2. The corresponding seam plan (to understand what was intended).
3. The seam's verification packet (`seams diff <seam-id> --packet`) — the ledger-resolved reviewed diff (staged; on a multi-slot seam, cumulative: every recorded slot commit plus the staged final slot) together with its binding hash, slot records, and every verification run's computed currency flag. The packet is the single reviewed-diff input; evidence marked `current` is verified without re-execution, evidence marked `stale`/`tampered`/absent is unverified regardless of the report's prose.
4. The plan document.
5. Prior seam plans and reports in sequence.

## Review Depth by Tier

Tiers are defined in **Approval Tiers**; this section sets review depth per tier, not the risk categories themselves.

### Tier 1 -- Light Review

Focus on:
- Is the tier classification correct? (Could this actually be Tier 2 or 3?)
- Does the scope match the checklist items claimed?
- Are there any obvious errors in the plan or report?

Typical duration: one pass, 1-2 minutes.

### Tier 2 -- Standard Review

Everything in Tier 1, plus:
- Verify claims against the actual diff (for reports).
- Check that the approach is sound and doesn't introduce unnecessary risk (for plans).
- Confirm deferred cleanup markers exist and point to valid checklist items.
- Spot-check code quality in the diff.
- Verify bugatti was considered and appropriate tests were run or planned.

Typical duration: one pass, sometimes a follow-up round. 3-5 minutes.

### Tier 3 -- Deep Review

Everything in Tier 2, plus:
- Trace downstream assumptions through the code that runs after changed blocks.
- Verify transaction and loop consistency (same txn handle for reads/writes, dedup in loops).
- Check for contract changes in API route handlers, Temporal workflow/activity payloads, and webhook handlers (additive vs breaking).
- Validate the risk matrix covers all material scenarios.
- Confirm the test plan is proportionate to the risk.
- Read every changed line in the diff, not just spot-check.
- Verify bugatti tests were updated or extended if runtime behavior changed.

Typical duration: one or two passes with findings. 5-10 minutes.

## Default Review Criteria

These apply to all reviews regardless of tier:

- **Claims accuracy** -- does the artifact say things that are verifiable and true?
- **Scope discipline** -- does the seam stay within its claimed checklist items?
- **Tier classification** -- is the tier correct for what this seam does?
- **Deferred cleanup** -- are all `// TODO @agent: CH-XXX` markers present and valid?
- **No fabrication** -- are verification results real, not guessed?
- **Slot-evidence audit** (multi-slot seams) -- via `seams record --show` on the seam plan: every intermediate slot carries its two-phase `committing`/`committed` records, and each `committed` binds `commit:<sha>` and a resolvable `seams verify` run-id as evidence. Each record's `slot_row` snapshot is the authority for what that commit was made against; where it diverges from the plan's current table the seam report explains the re-cut, and the divergence itself is not a finding.
- **Bugatti coverage** -- did the seam consider bugatti? Were runs cited with run IDs and evidence paths?
- **Ownership boundaries** -- responsibilities sit in the right layer (provider-specific derivations in backend/API read models not frontend; tenant scoping in repository/bootstrap primitives not ad hoc route SQL; identity semantics behind backend contracts not UI inference). Apply the repair-or-defer rule in the **Boundary Drift Rules**.

## Project-Specific Invariants

These checks must be performed on every review:

- Every database query must use `TenantScope` or an explicitly documented scope-bootstrap method. Flag any unscoped query. If the seam introduces a new unscoped query or scope-bootstrap method, it must be documented and justified in the seam report.
- Do not hand-edit the `.sqlx` cache. It is generated and must be regenerated via the proper tooling.
- Temporal workflow and activity payloads must be backward-compatible (additive only). Breaking changes to payloads require all callers updated in the same seam or tracked with a checklist ID.
- Schema migrations must use sequential numbering. Verify the new migration number does not collide with existing migrations.
- Schema migrations must be reversible (include both `.up.sql` and `.down.sql`).
- All new error paths must log to Sentry. Verify new error handling complies with the project's observability rules.
- Before changing code in a new area, the implementer must have consulted `AGENTS.md` and any relevant docs in `docs/agents/`. The seam plan/report must cite what was consulted.
- Query patterns should use targeted repo primitives. Flag queries that load unnecessary data when a more targeted method exists.
- Read/write consistency across transaction boundaries -- pool reads cannot see uncommitted transaction writes.
- Provider/integration-specific display derivations belong in backend/API read models (e.g. frontend consumes API `avatar_url`, not constructed GitHub URLs). See the **Boundary Drift Rules**.

## Review Verdict Format

The reviewer reports using this structure:

1. **Tier classification** -- which tier and why.
2. **Claims verified** -- key claims checked and confirmed.
3. **Issues found** -- specific findings with file, line, and description. Numbered for easy reference.
4. **Deferred cleanup check** -- pass or fail with details.
5. **Bugatti check** -- pass or fail with details.
6. **Verification check** -- pass or fail with details (report reviews only).
7. **Verdict** -- one of:
   - **Request changes** -- any check above failed. A failed check is a blocker, not a note. E2E/Bugatti coverage does not substitute for missing unit/integration test coverage on individual branches.
   - **Approve** -- every check passed with no observations.
   - **Approve with notes** -- every check passed, but observations that do not violate any check (e.g., optional style suggestions, future considerations).

## Review Efficiency (the bar comes first)

A correctness, scope, test-coverage, or claims-accuracy problem is **always** a blocker -- never downgrade to a note or wave through to save a round. The adversarial catch is the point of review.

Given that, avoid *avoidable* rounds:

- **Review completely in one pass.** List every finding the first time; do not drip-feed issues you could have surfaced together. Most extra rounds trace to a finding round 1 should have caught.
- **Cosmetic-only ⇒ note, not bounce.** If the *only* thing left is genuinely cosmetic (a typo, a wrong doc citation, a stale sentence), prefer `Approve with notes` over another full revision round. Anything touching behavior, scope, or tests stays a blocker.
- **Boundary ownership drift is not cosmetic.** Require the natural boundary repair per the **Boundary Drift Rules** (a requirements/code-organization issue, not a style note), even when the drift predates the change, unless a concrete evidence-backed deferral is given.
- **On revision rounds, re-verify prior findings and still raise any real blocker** -- newly introduced or missed earlier. Do not re-raise resolved findings or invent fresh cosmetic nitpicks.

## User Reviews

When the coordinator presents work for human review (Tier 3 approval, or informational for Tier 1/2), use `discuss` for both markdown narrative artifacts and code diffs.

### Launching Discuss

Always launch `discuss` through a monitor-type background tool, or an equivalent long-lived background primitive that streams stdout events back to the agent. Keep it running for the whole review and watch its newline-delimited JSON stdout in real time; post a take when the user opens a thread or adds a substantive reply. Do not launch it with a blocking shell call that prevents the agent from receiving events.

The monitor command must start with the literal executable name, for example `discuss file.md` or `discuss diff`. Commands that start with `discuss` are auto-approved; prefixing with `cd`, environment assignments, or an upstream pipe forces the user to approve the launch. Use the monitor's existing working directory and pass relative or absolute paths instead. Never pass `--no-open`: the browser must open so the user can see and participate in the review.

### Presenting for Review

**Seam plans and reports** (markdown narrative):
```bash
discuss \
  --verdict-options 'approved:Approve:positive|changes_requested:Request changes:negative!' \
  --verdict-prompt 'Approve this SEAMS artifact?' \
  {absolute_path_to_seam_plan_or_report}
```

**Staged code diffs**:
```bash
discuss \
  --verdict-options 'approved:Approve:positive|changes_requested:Request changes:negative!' \
  --verdict-prompt 'Approve this staged code diff?' \
  diff
```

The user opens line-anchored threads and the coordinator participates by posting takes. Always configure verdict options; they must appear before the `diff` subcommand. When the session ends, read `session.done.payload.verdict` and use the completed transcript as the feedback record.

### Processing Feedback

Do not ask for another decision in the agent console. An `approved` verdict completes the human decision. A `changes_requested` verdict must include feedback; combine it with unresolved thread findings and relay that durable result to the implementer or reviewer.

## Iteration Limit

If a seam needs more than three review rounds (plan or report), the reviewer flags this to the coordinator: the seam may be too large or the approach may need rethinking. A guideline, not a hard stop -- some complex seams legitimately need extra rounds.
