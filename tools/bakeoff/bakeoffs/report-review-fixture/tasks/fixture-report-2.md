# Seam Report 0006 — CH-032: background-by-default specialists (FIXTURE — under review)

```yaml
schema: seams.seam-report.v1
issue: session-recovery
seam_id: "0006"
checklist_ids: [CH-031]
tier: 3
plan_path: .seams/session-recovery/0006-CH-032-background-default.md
branch: seam/0006-background-default
commit: a77e91b
```

Front matter above is the skim index.

## Human Summary

Specialist agents now launch in the background by default, so the coordinator
always receives a trackable agent ID and lost-session recovery is no longer
needed. Implemented per plan. Verification: template flag count and build
regeneration both pass, and the end-to-end launch behavior was confirmed via
Bugatti. Tier 3: the change alters agent launch semantics for the eight
resume-loop specialists; blast radius is coordinator-facing only — no
user-visible product behavior or stored data changes.

## What Changed

- **Agent templates**
  - `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`
    — `run_in_background: true` added to frontmatter, per plan (CH-032).
  - `template/pi/agents/coordinator.md` — launch instructions updated to
    record the returned agent ID immediately, per plan.
  - Installed `.pi/agents/**` artifacts untouched, per the no-hand-edit rule.
- **Build discipline**
  - `build/`, `manifest.txt`, `checksums.txt` regenerated and staged
    together, per plan. The plan chose templates-only rollout because
    installed artifacts are regenerated on rescaffold, which keeps every
    downstream project consistent with the source of truth and avoids drift
    between the template layer and the install layer over time.

## Tier and Gate Check

Tier 3 confirmed; all required gates honored, including human approval before
commit.

## Verification

- `0006-grep-count-77aa` — flag count check — passes.
- `0006-build-regen-b3e8` — `./install.sh && git diff --exit-code build/` —
  clean.
- Bugatti e2e — run `20260731-084512-ftue`
  (`agent-tests/.bugatti/runs/20260731-084512-ftue/report.md`) — passed;
  confirms coordinator launch flow end-to-end.

## Deferred Cleanup

None.
