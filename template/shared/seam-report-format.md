# Seam Report Format

A seam report is written **after implementation** and reviewed by the seam report reviewer before the seam is committed. It documents what actually changed, what was verified, and how to review it.

**Write it per Writing Style:** terse, depth proportional to tier. The report is a **delta against the approved plan**, not a re-description of it. State what the diff actually did and anything that diverged; for unchanged rationale, reference the plan path rather than repeating it. Tier 1/2 reports stay short; Tier 3 keeps full verification detail plus the Tier 3 Callout.

## Required: YAML front matter

Every seam report **must** begin with the YAML front-matter block defined in **Seam Front Matter** — it is the skim index other agents and the coordinator read to catch up without opening the full body, and the `commit:` field records the seam's SHA so the coordinator can see at a glance which seams have shipped. Copy **Seam Report Template** as the skeleton. Update `review_verdict`, `status`, and `commit` as the report moves through review and commit.

## File Naming

```
.seams/{issue}/NNNN-{checklist-ids}-{short-slug}-report.md
```

The sequence number (`NNNN`) matches the corresponding seam plan. Never overwrite past report files.

Examples:
- `.seams/GH-42/0001-CH-001-auth-session-cleanup-report.md`
- `.seams/GH-42/0005-CH-011-CH-012-onboarding-migration-report.md`

**Seam reports are not written for PR fixups.** If CI fails or a reviewer requests changes on an existing PR, fix the issue and push. No new seam report. Reports are for new logical seams, not for iterating on feedback.

## Identifying Fields Live in Front Matter

There is no separate header section in the body. The seam plan path (`plan_path`), issue, branch, checklist IDs, tier, `pr_strategy`, `seam_pr_shape`, `merge_strategy`, `plan_doc`, and `commit` SHA all live in the YAML front matter (**Seam Front Matter**) and are not restated below it. The body opens with the title line, a one-line note that the front matter is the skim index, then the reviewable sections.

## Required Sections

### Tier 3 Callout (Tier 3 only)

For **Tier 3 seams only**, place a short callout at the top of the body — before What Changed — so the high-risk work that actually shipped is the first thing the reviewer and human see. Omit this section entirely for Tier 1/2 seams.

State in a few lines:

- **What Tier 3 change shipped** — the exact behavior/schema/auth/billing/webhook/Temporal/data-state change present in the staged diff, not just the general area. "Migration added non-null `users.tier` column" is useful; "touched auth" is not.
- **Where it lives** — the What Changed entry (file + symbol) that carries the risky change.
- **Blast radius** — the user-visible behavior or stored data that changes after this seam, and what is explicitly out of scope.

This callout must describe what the diff *actually* did, not what the plan intended. If implementation changed the tier or introduced a new tier-driving surface, that belongs in `Tier and Gate Check` as a stop-and-route-back, not glossed here. The full tier evidence and gate status still live in `Tier and Gate Check` below; this callout is the up-front summary that makes a Tier 3 report fast to review.

### What Changed

Group related changes under short category labels:

- **Schema or index contract**
  - `path/to/migration.up.sql` — adds `removed_at` column and partial unique index for active rows.
- **Auth or session behavior**
  - `path/to/auth.rs:fn resolve_session` — switched from legacy user lookup to canonical identity resolution.
- **API routes**
  - `path/to/routes.rs:fn get_status` — now returns provider-neutral org list.
- **Tests**
  - `path/to/tests.rs:fn test_canonical_login` — new integration test for the updated auth path.

For each entry: file path, the symbol/route/component changed, what changed, which checklist item it advances, what standard it followed. Where the plan already gave the rationale and the diff matched it, say "per plan" and don't repeat the design.

Call out schema, auth, state, session, routing, or data-model implications explicitly. Mention risky or subtle logic separately.

### Grounding and Standards

For each material change group:
- The checklist ID it advances.
- The local grounding source(s) consulted (AGENTS.md, ADRs, architecture docs, code comments).
- The standard or agreement followed.

If no existing standard was found:
```
No known practices or standards; best intent used: {one-line intent statement}
```

### Staged Files

List every file staged for this seam, relative to repo root.

### Verification Completed

List every command or test run and its result:

```markdown
- `npm run lint` — passed, no warnings
- `npm test -- --grep "auth"` — 12 tests passed
- `git diff --check` — no whitespace errors
- `git diff --cached --check` — clean
```

If verification was scoped rather than full, state exactly what was and was not covered. If something could not be run, explain why. Never claim a command ran without actually running it.

### Risk Matrix

Only changes or new risks vs the plan's matrix; if nothing changed, state "Unchanged from plan."

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| {scenario} | {what happens} | {level} | {Addressed in this seam / Deferred to CH-XXX / Open question} |

Decision levels:
- `Agent may decide`
- `Agent must check instructions`
- `Agent must confirm with user`
- `Agent must ask user what to do`

### Deferred Cleanup

If this seam leaves temporary, transitional, or legacy code inline, list every instance:

- The file and function where it lives.
- Why it still exists in this seam.
- Which checklist item will remove it.

Every instance must also have a `// TODO @agent: CH-XXX will remove this` comment in the code. If the seam has no deferred cleanup, state "None" explicitly.

### Manual Review Guide

Tell the reviewer exactly how to verify this seam. Group by review activity:

- **Read closely**
  - `path/to/file.rs:fn name` — the conflict resolution clause.
  - `path/to/handler.rs:fn name` — the new error path.
- **Local verification**
  - Start from a clean state. Run {commands}. Expect {outcome}.
- **Browser / UI verification** (if applicable)
  - Open {URL}. Click {action}. Expect {result}.
  - Check browser console for {specific things}.
- **Database verification** (if applicable)
  - Run {query}. Expect {rows/state}.

### If Approved

- The proposed commit message.
- The next logical checklist item and the likely scope of the next seam plan.
