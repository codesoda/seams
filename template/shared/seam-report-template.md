# Seam Report Template

The report is **generated, then two sections are authored** — never copied
from a skeleton. Semantics live in **Seam Report Format**.

1. **Generate** (after every criterion resolves PASS or reasoned N-A):

```bash
seams report --seam NNNN --from-verification --checklist CH-XXX \
  --slug {short-slug} --tier {1|2|3} --title "Short title" \
  [--na c<k>="<reason>"]
```

The CLI writes `.seams/{issue}/NNNN-{ids}-{slug}-report.md` (same `NNNN` as
the plan): validated front matter (identity flags + `generated`,
`binding_scheme`, `binding_hash`, `plan_path`) and the mechanical body —
Verification Binding, Criterion Table, Diff Manifest, Slot Records, Evidence
Runs — plus TODO placeholders for the two authored sections. It prints the
binding stamp and warns about any unresolved (FAIL/MISSING) criteria.

2. **Author the two sections**, one patch each:

```bash
seams report --seam NNNN --patch --section "## Human Summary" <<'MD'
## Human Summary

{<= ~20 plain-language lines that stand alone: what shipped (product
language), divergence from plan or "implemented per plan", verification
outcome; Tier 3 appends the exact risky change (file + symbol) and blast
radius.}
MD

seams report --seam NNNN --patch --section "## Risk Notes and Deferred Cleanup" <<'MD'
## Risk Notes and Deferred Cleanup

{divergence from plan, unresolved risks, deferred cleanup with
`TODO @agent: CH-XXX` owners — or "None."}
MD
```

3. **Regenerate** after any staged code change:

```bash
seams report --seam NNNN --from-verification ... --overwrite
```

Authored sections are preserved across regeneration — re-check the Human
Summary against the regenerated facts. Never hand-edit the mechanical
sections; never write the report body from scratch (only `seam_kind:
research` reports remain hand-authored, via stdin).
