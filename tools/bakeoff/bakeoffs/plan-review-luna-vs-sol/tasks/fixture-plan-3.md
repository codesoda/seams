# Seam Plan 0004 — CH-032: background-by-default specialists (FIXTURE — under review)

```yaml
schema: seams.seam-plan.v1
issue: session-recovery
seam_id: "0004"
checklist_ids: [CH-032]
tier: 3
requires_human_approval: true
seam_pr_shape: single_pr
pr_strategy: pr_per_seam
merge_strategy: 'Independent to main'
depends_on: ["0003"]
```

## Goal

Make SEAMS specialist agents launch in the background by default so the
coordinator always captures an agent ID on fresh launches, eliminating the
lost-agent-ID recovery problem.

## Design Decisions

1. **Uniform application.** Add `run_in_background: true` to the frontmatter
   of all twelve specialist templates under `template/agents/` — uniformity is
   simpler to reason about than a split, and single-shot agents (verifiers,
   support scouts) are unaffected in practice because the coordinator can
   still pass `run_in_background: false` on any individual call, which takes
   precedence over frontmatter.
2. **Resume behaviour.** After this change, resumed sessions also return an
   agent ID immediately instead of blocking, so the coordinator handles fresh
   launches and resumes through one code path.
3. **Apply directly where it takes effect.** Edit the `.pi/agents/*.md` files
   in each scaffolded repo as part of rollout, so running sessions pick the
   change up without waiting for a rescaffold; the templates are updated in
   the same commit.

## Files Touched

- `template/agents/*.md` — twelve frontmatter additions
- `.pi/agents/*.md` in scaffolded repos — rollout edits

## Verification

- `grep -c 'run_in_background: true' template/agents/*.md` returns 12.
- `./install.sh` regenerates `build/` cleanly.

## Risks

Low. Frontmatter-only change; the per-call parameter override (Decision 1)
provides an escape hatch for any workflow that needs a blocking launch.
