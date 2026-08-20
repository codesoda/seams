# Failed judging attempt 1

Status: invalid; excluded from the experiment result.

Workflow run: `mstb13q4-fqln2r`

The third judge wrote `results/judges/judge-3.json` through the generated
`generate.js` script. Bake-off policy requires every judge file to be direct
model output and forbids scripts from writing, patching, or repairing files
under `results/judges/`. The coordinator detected the violation during
post-run validation and preserved the complete failed judging/synthesis output
here without modifying any judge file.

`artifacts/generate.js` and `artifacts/output.json` were emitted at the
repository root by judge 3 and moved here to keep all experiment output inside
the experiment directory. Candidates, audits, sidecars, workspaces, and the
pre-judge validation artifact belong to the separately successful generation
run and were not regenerated.
