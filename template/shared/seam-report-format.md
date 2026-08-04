# Seam Report Format

Written **after implementation**, reviewed by the seam report reviewer before the final commit and any publication (on a `commit_slots` seam, intermediate slot commits are local-only pre-publication work products sanctioned by the approved plan; review still precedes the final commit, the push, and the PR). Documents what actually changed, what was verified, how to review it.

On a multi-slot seam with a recorded intermediate slot the report covers the **cumulative diff** -- every recorded slot commit plus the staged final slot (`seams diff <seam-id>` renders `<first-slot-sha>^` through the final state). A `commit_slots: 1` seam records no intermediate slot, so its reviewed diff degrades to the ordinary staged diff -- identical to a legacy single-commit seam. One report for the whole seam; never a report per slot.

**Write per Writing Style:** terse, depth proportional to tier. The report is a **delta against the approved plan**, not a re-description. State what the diff did and anything that diverged; for unchanged rationale, reference the plan path instead of repeating it. Tier 1/2 stay short; Tier 3 keeps full verification detail plus the Tier 3 lines of the Human Summary.

**The diff is the evidence.** The reviewer reads the reviewed diff (staged; multi-slot: cumulative via `seams diff <seam-id>`) alongside the report — never paste hunks or re-narrate code the diff already shows. Cite `file:symbol` and state the effect; verification is cited by run-id/evidence path, not pasted output.

**A no-divergence report is short.** When the diff matched the plan: What Changed is one line per file ending "per plan"; Grounding and Standards is "Per plan Discovery — no new sources"; Risk Matrix, Deferred Cleanup, and Production Deploy Safety are one line each. Spend prose only on divergences, surprises, and verification evidence — those are the only things the plan doesn't already say.

## Required: YAML front matter

Every seam report **must** begin with the static YAML front-matter block defined in **Seam Front Matter** — the skim index other agents and the coordinator read without opening the body. Copy **Seam Report Template** as skeleton. Its matching seam plan must already be fully approved and verified in the records ledger; `seams record` refuses report review/commit records otherwise. Lifecycle state (review verdicts with `--target implementation|report`, the Tier 3 human gate, the two-phase commit, handoff) lives in the ledger via `seams record`, recorded by whoever owns the evidence. A recorded commit remains in flight until a `complete` handoff record confirms PR/CI/review handoff.

## File Naming

```
.seams/{issue}/NNNN-{checklist-ids}-{short-slug}-report.md
```

`NNNN` matches the corresponding seam plan. Never overwrite past report files.

Example:
- `.seams/GH-42/0005-CH-011-CH-012-onboarding-migration-report.md`

**No seam reports for PR fixups.** If CI fails or a reviewer requests changes on an existing PR, fix and push — no new report. Reports are for new logical seams, not iterating on feedback.

## Identifying Fields Live in Front Matter

No separate header section in the body. Seam plan path (`plan_path`), issue, branch, checklist IDs, tier, `pr_strategy`, `seam_pr_shape`, `merge_strategy`, `plan_doc`, and `commit` SHA all live in the YAML front matter (**Seam Front Matter**), not restated below. The body opens with the title line, a one-line note that the front matter is the skim index, then the reviewable sections.

## Required Sections

**Omission means None.** `Grounding and Standards` (when nothing was consulted
beyond the plan's citations), `Risk Matrix` (when unchanged from the plan), and
`Deferred Cleanup` (when none) may be **omitted entirely** — an absent section
reads as "per plan / unchanged / none" and is never a review finding. Don't
write ceremony to say nothing.

### Human Summary

**All tiers. First section of the body.** 3-6 plain-language lines — this is
the surface the human reads at the Tier 3 pre-commit gate, so write it for a
reader who will **not** open the rest of the document or the diff:

- **What shipped** — one sentence in product language, no file paths.
- **Divergence from plan** — one line, or "implemented per plan".
- **Verification** — one line: what ran and the outcome.
- **Tier 3 only, appended:** the exact behavior/schema/auth/billing/webhook/
  Temporal/data-state change in the reviewed diff (staged diff; multi-slot:
  cumulative diff) — "migration added non-null `users.tier` column", not
  "touched auth" — the What Changed entry (file + symbol) carrying it, and the
  blast radius — user-visible behavior or stored data that changes, and what
  is out of scope.

Describe what the diff *actually* did, not what the plan intended. If
implementation changed the tier or introduced a new tier-driving surface, that
belongs in `Tier and Gate Check` as a stop-and-route-back, not glossed here.
Full tier evidence and gate status live in `Tier and Gate Check` below.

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

Per entry: file path, symbol/route/component changed, what changed, which checklist item it advances, what standard it followed. Where the plan gave the rationale and the diff matched, say "per plan" — don't repeat the design.

Call out schema, auth, state, session, routing, or data-model implications explicitly. Mention risky or subtle logic separately.

### Grounding and Standards

For each material change group:
- Checklist ID it advances.
- Local grounding source(s) consulted (AGENTS.md, ADRs, architecture docs, code comments).
- Standard or agreement followed.

If no existing standard was found:
```
No known practices or standards; best intent used: {one-line intent statement}
```

Omit the whole section when nothing was consulted beyond the plan's citations
(absence reads as "per plan Discovery — no new sources").

### Staged Files

Every file staged for this seam, relative to repo root.

Multi-slot seams: list the final slot's staged files; earlier slots are already committed -- the review scope is still the cumulative diff.

Where the implementer re-cut unrecorded slots, state the **as-built**: what each slot actually landed against what its planned row said, its churn (`git show --stat <sha>`), and why the slicing changed. The ledger's `slot_row` snapshot is the record of what each commit was made against; a divergence between it and the plan's current table is expected and explained here, never repaired by editing history.

### Verification Completed

Every command or test run and its result:

```markdown
- `npm run lint` — passed, no warnings
- `npm test -- --grep "auth"` — 12 tests passed
- `git diff --check` — no whitespace errors
- `git diff --cached --check` — clean
```

If verification was scoped rather than full, state exactly what was and was not covered. If something could not run, explain why. Never claim a command ran without running it.

Multi-slot seams: cite each recorded slot's evidence run-id (bound to its `committed --slot` record) alongside the extended verification run -- per-slot evidence is auditable from the ledger, not re-run.

### Risk Matrix

Only changes or new risks vs the plan's matrix; **omit the section when nothing
changed** (absence reads as "Unchanged from plan").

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

- File and function where it lives.
- Why it still exists in this seam.
- Which checklist item removes it.

Every instance needs a `// TODO @agent: CH-XXX will remove this` comment in the code. Omit the section when there are none.

### Manual Review Guide

Only the non-obvious review steps — the subtle clause worth reading closely, the verification a reviewer wouldn't think to run. Do not restate the staged-file list or narrate the diff a second time. Cite verification by its recorded run-id/evidence path rather than hand-deriving equivalent commands (a hand-written command that mismatches the evidence is a review bounce). Group by review activity:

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

- Proposed commit message.
- Next logical checklist item and likely scope of the next seam plan.
