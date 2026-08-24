# Seam Report Format

The seam report is **output derived from executed evidence**, not an input that
gets adversarially maintained. After implementation the verifier-reporter
executes the plan's acceptance criteria (per the verification packet's
incremental rule) and then **generates** the report deterministically:

```bash
seams report --seam NNNN --from-verification --checklist CH-XXX --slug {slug} \
  --tier {1|2|3} --title "…" [--na c<k>="<reason>"]
```

The CLI assembles the mechanical sections from the ledger + verification
packet — zero model tokens, byte-reproducible for a given ledger + tree,
stamped with the packet's binding hash (`binding_hash` in front matter). The
model authors exactly **two** sections on top, each patched in with
`seams report --seam NNNN --patch --section "## …"`. One blockers-only
adversarial pass reviews the result before the final commit and any
publication (on a `commit_slots` seam, intermediate slot commits are
local-only pre-publication work products sanctioned by the approved plan;
the pass still precedes the final commit, the push, and the PR).

On a multi-slot seam the report covers the **cumulative diff** — every
recorded slot commit plus the staged final slot (`seams diff <seam-id>`). A
`commit_slots: 1` seam degrades to the ordinary staged diff. One report for
the whole seam; never a report per slot.

## Generated sections (mechanical — never hand-edit)

Everything below `## Verification Binding` is derived fact. There is no
opinion to have about a generated file list — these sections are
**unreviewable by construction**. After any staged code change, regenerate
with `--overwrite` (authored sections are preserved); never edit them by hand.

- **Verification Binding** — the packet's binding scheme/hash, diff mode, plan
  path + digest. The report is current while the reviewable code state still
  hashes to this value; `.seams/` prose is excluded, so authored-section edits
  never flip currency and trigger zero re-verification.
- **Criterion Table** — one row per plan acceptance criterion:
  `criterion | check command | PASS/FAIL/N-A | evidence run-id`. PASS/FAIL
  cite a `current` evidence run (a recorded slot's criterion is satisfied by
  its committed slot record's bound evidence, audited from the ledger, never
  re-run). A FAIL row routes directly to the implementer — no report round. An
  N-A always carries its stated reason (`--na c<k>="<reason>"`); unexplained
  N-A is illegal output and the CLI refuses it.
- **Diff Manifest** — the reviewable range's stat (staged; multi-slot:
  cumulative).
- **Slot Records** — recorded slot SHAs with ancestry.
- **Evidence Runs** — every `seams verify` run with exit code, integrity, and
  currency.

## Authored sections (the model writes exactly these two)

### Human Summary

**Authored at Tier 3 only** (tiers select which stages exist, #63): below t3
the generator stamps the section "(not authored below Tier 3 …)" and no one
writes it — the generated sections are the record. At t3 it is the only
surface the human gate reads. Up to ~20 plain-language lines
that **stand alone** for a reader who will not open the rest of the document
or the diff:

- **What shipped** — product language, no file paths.
- **Divergence from plan** — one line, or "implemented per plan".
- **Verification** — one line: what the criterion table shows and the outcome.
- **Tier 3, appended:** the exact behavior/schema/auth/billing/webhook/
  Temporal/data-state change in the reviewed diff — "migration added non-null
  `users.tier` column", not "touched auth" — the file + symbol carrying it,
  and the blast radius: user-visible behavior or stored data that changes, and
  what is out of scope.

Describe what the diff *actually* did, not what the plan intended. It must
not mislead the human gate — summary accuracy is one of the four review-pass
lenses. If implementation changed the tier or introduced a new tier-driving
surface, stop and route back to the coordinator instead of glossing it here.

### Risk Notes and Deferred Cleanup

Divergence from plan with its rationale; unresolved risks or open questions;
every temporary bridge left inline with its owning `// TODO @agent: CH-XXX`
comment and removal item. When there is nothing to say, state "None." —
never pad.

Everything else the old prose report carried (What Changed narration,
Grounding and Standards, Staged Files, Verification Completed, Manual Review
Guide) is either generated above or read directly from the packet/diff by the
reviewer — do not re-add prose sections to the generated report.

## Required: YAML front matter

The CLI composes it: identity fields from the flags, plus `generated:
from_verification`, `binding_scheme`, `binding_hash`, and `plan_path` from
the packet. Never hand-write it. Its matching seam plan must already be fully
approved and verified in the records ledger; `seams record` refuses report
review/commit records otherwise. Lifecycle state (the review pass verdict,
the Tier 3 human gate, the two-phase commit, handoff) lives in the ledger via
`seams record`, recorded by whoever owns the evidence. A recorded commit
remains in flight until a `complete` handoff record confirms PR/CI/review
handoff.

## File Naming

```
.seams/{issue}/NNNN-{checklist-ids}-{short-slug}-report.md
```

`NNNN` matches the corresponding seam plan. Never overwrite past report files
(regenerating the **current** seam's report with `--overwrite` is the normal
refresh path, not a new file).

Example:
- `.seams/GH-42/0005-CH-011-CH-012-onboarding-migration-report.md`

**No seam reports for PR fixups.** If CI fails or a reviewer requests changes
on an existing PR, fix and push — no new report. Reports are for new logical
seams, not iterating on feedback.

**Research seams are the exception:** a `seam_kind: research` report (burn-up
mode) has no plan, no criteria, and no generated sections — it stays
hand-authored via `seams report ... < draft.md` as before.
