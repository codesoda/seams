# Seam Plan Format

A seam plan is written **before implementation** and reviewed by the seam plan reviewer (and the human for Tier 3 seams) before any code is touched.

**Write it per Writing Style:** terse prose, depth proportional to tier.
Tier 1 — Discovery and Design Decisions 1-3 lines each, skip options-considered
when one approach is obvious, risk matrix may be "None material." Tier 2 — short
Discovery, Design Decisions only for the one real choice. Tier 3 — full rigor plus
the Tier 3 Callout. Across all tiers the body must still leave **zero architecture
decisions for the implementer**: keep every exact file, symbol, signature, data
shape, error mapping, and verification command.

State each thing once. Scope lives in **Seam Boundary** (the slice + non-scope);
tier evidence and gates live in **Tier Rationale and Gates**. Don't re-state scope
in the tier section or re-state front-matter fields in the body.

## Required: YAML front matter

Every seam plan **must** begin with the YAML front-matter block defined in **Seam Front Matter** — it is the skim index other agents and the coordinator read to catch up without opening the full body. Copy **Seam Plan Template** as the skeleton, fill in the front matter, then complete the body sections below. The body does not restate identifying fields in a header — they live only in the front matter.

## File Naming

```
.seams/{issue}/NNNN-{checklist-ids}-{short-slug}-plan.md
```

Examples:
- `.seams/GH-42/0001-CH-001-auth-session-cleanup-plan.md`
- `.seams/GH-42/0005-CH-011-CH-012-onboarding-migration-plan.md`

The sequence number (`NNNN`) is shared with the corresponding seam report. Never overwrite past plan files -- increment the sequence number for new seams.

## Identifying Fields Live in Front Matter

There is no separate header section in the body. Issue, branch, checklist IDs, tier, `pr_strategy`, `seam_pr_shape`, `merge_strategy`, and `plan_doc` all live in the YAML front matter (**Seam Front Matter**) and are not restated below it. The body opens with the title line, a one-line note that the front matter is the skim index, then the reviewable sections.

**`merge_strategy`** (front matter) determines how the PR is created after commit:
- **Independent to main** -- branch from `origin/main`, PR targets `main`.
- **Stack on PR #NNN** -- branch from the named PR's branch, PR targets that branch (or `main` if the base has already merged). Reference the stack in the plan body where relevant.

The reviewer should validate the merge strategy choice against **Branching Strategy** and the plan's stacking decisions.

## Required Sections

### Tier 3 Callout (Tier 3 only)

For **Tier 3 seams only**, place a short callout at the top of the body — before Discovery Summary — so the high-risk element is the first thing the reviewer and human see. Omit this section entirely for Tier 1/2 seams.

State in a few lines:

- **What makes this Tier 3** — the exact behavior/schema/auth/billing/webhook/Temporal/data-state change driving the tier, not just the general area. "Migration adds non-null `users.tier` column" is useful; "touches auth" is not.
- **Where it lives** — the entry under Proposed Code Changes (file + symbol) that carries the risky change.
- **Blast radius** — what user-visible behavior or stored data changes after this seam, and what is explicitly out of scope.

The full tier evidence and gate requirements still live in the `Tier Rationale and Gates` section below; this callout is the up-front summary that makes a Tier 3 plan fast to review.

### Discovery Summary

What was investigated and what was found. Include:

- Which files and functions were read.
- What is already in place vs what needs to change.
- Any surprises -- things that differ from what the plan assumed.

Be concrete. "The auth handler already uses canonical user_id lookups" is useful. "I looked at the auth code" is not.

### Design Decisions

For each non-trivial architecture or approach choice made during discovery:

- **Options considered** — what alternatives were viable.
- **Approach chosen** — what was selected and a one-line description of it.
- **Rationale** — why this option over the others. Be specific: cite constraints, existing patterns, risk trade-offs, or evidence from the codebase.

This section is not optional. If there was only one reasonable approach, say so and say why the others were ruled out. Vague justifications like "this seemed cleaner" are not acceptable.

Examples of decisions that belong here:
- Cache stored per-struct vs created per-call.
- Error type mapped to `Ok(None)` vs a dedicated `NotFound` variant.
- Timeout implemented via `tokio::time::timeout` wrapper vs `reqwest::RequestBuilder::timeout`.
- Trait impl on struct A vs struct B.
- New file vs extending an existing file.

The reviewer uses this section to assess whether the right alternatives were explored and whether the rationale holds. The implementer uses it to understand intent when the code diverges unexpectedly.

### Proposed Code Changes

For each file or module that will change:

- The file path (relative to repo root).
- The specific functions, types, routes, or components affected.
- What will change and why.
- Which checklist item the change advances.

Group changes by domain (e.g., schema, auth, API routes, tests) when a seam spans multiple areas.

### Proposed Plan Changes

If this seam requires modifications to the plan document itself:

- What will change in the plan and why.
- Evidence supporting the change (e.g., "PR1A-011 is already satisfied -- the runtime already uses canonical lookups").
- Impact on other checklist items.

If no plan changes are needed, state "None" explicitly.

### Test Plan

- What tests will be written or updated.
- What verification will be run (referencing **Verification Policy**).
- What the expected outcomes are.
- Whether slow-path verification is recommended for this seam and why.

### Identified Risks

A risk matrix for the proposed changes:

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| {scenario} | {what happens} | {decision level} | {Addressed / Deferred to CH-XXX / Open question} |

Decision levels:
- `Agent may decide` -- low-risk, clear guidance exists.
- `Agent must check instructions` -- touches a known theme with local guidance.
- `Agent must confirm with user` -- alters visible behavior, scope, or cost.
- `Agent must ask user what to do` -- ambiguous, conflicting guidance, or competing approaches.

### Deferred Cleanup

If this seam will introduce temporary or transitional code:

- Where it will live (file, function).
- Why it is needed now.
- Which checklist item will remove it.

Every deferred cleanup point will need a `// TODO @agent: CH-XXX will remove this` comment in the code. If no deferred cleanup is expected, state "None" explicitly.

### Dependencies

What must be true before this seam can start:

- Prior seams that must be committed.
- External conditions (e.g., "migration X must have run").
- Files or state the seam depends on.

If no dependencies beyond the plan ordering, state "None" explicitly.
