# fixture-drive results corpus

Append-only. One JSON line per drive in `results.jsonl`, produced by
`../collect.sh --append` — never hand-edited, never rewritten.

Row schema (v1):

```
label            drive label (drive-t2-<utc>, relaunch, ...)
recorded_at      completion breadcrumb timestamp (truth, not harness clock)
seams_sha        seams commit under test ("-dirty" suffix if the checkout was)
fixture_version  fixture series (rows are only comparable within a version)
workflow         seam-t1 | seam-t2
run_id           workflow run id (joins breadcrumb <-> artifact <-> usage)
status           gate-ready | escalation | budget-blown | aborted
phases_completed / phases_skipped / divergence
review_rounds    changes_requested records in the fixture ledger
escalation       escalation reason if status == escalation
advisory_count   t1 micro-audit findings (advisory only)
wall_clock       [start, end] UTC from the drive label's times file
tokens / cost    from the pi workflow run record
```

Comparability rules: same `fixture_version`, same workflow, N≥2 rows before
trend claims. A seams regression looks like: cost/tokens up, or
`review_rounds` up, or `status` degrading, at a later `seams_sha` on the
same fixture version.
