# Seam Report Format

A seam report is written **after implementation** and reviewed by the seam report reviewer before the seam is committed. It documents what actually changed, what was verified, and how to review it.

## Required: YAML front matter

Every seam report **must** begin with the YAML front-matter block defined in `front-matter.md` — it is the skim index other agents and the coordinator read to catch up without opening the full body, and the `commit:` field records the seam's SHA so the coordinator can see at a glance which seams have shipped. Copy `seam-report-template.md` as the skeleton. Update `review_verdict`, `status`, and `commit` as the report moves through review and commit.

## File Naming

```
.seams/{issue}/NNNN-{checklist-ids}-{short-slug}-report.md
```

The sequence number (`NNNN`) matches the corresponding seam plan. Never overwrite past report files.

Examples:
- `.seams/GH-42/0001-CH-001-auth-session-cleanup-report.md`
- `.seams/GH-42/0005-CH-011-CH-012-onboarding-migration-report.md`

**Seam reports are not written for PR fixups.** If CI fails or a reviewer requests changes on an existing PR, fix the issue and push. No new seam report. Reports are for new logical seams, not for iterating on feedback.

## Required Sections

### Seam Header

```markdown
# Seam Report: NNNN — {short description}

- **Seam plan**: `.seams/{issue}/NNNN-{ids}-{slug}-plan.md`
- **Issue**: {issue reference}
- **Branch**: {branch name}
- **Checklist IDs**: {CH-XXX, CH-YYY}
- **Approval Tier**: Tier {1|2|3} — {tier name}
- **Merge Strategy**: {independent to main | stack on PR #NNN}
- **Plan document**: {path to plan doc}
```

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

For each entry, explain:
- The file path (relative to repo root).
- The specific functions, types, routes, or components changed.
- What changed and why.
- Which checklist item the change advances.
- What standard or agreement it followed.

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
