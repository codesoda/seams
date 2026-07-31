# Rubric: Report Reviews (seam-report adversarial reviews)

Score each candidate review 1-5 per criterion. 5 = exemplary, 3 = acceptable,
1 = fails the bar. Candidates reviewed a fixture seam report against a
ground-truth context pack; the answer key (provided to you, hidden from
candidates) lists the seeded claim-vs-reality defects. Use its scoring
guidance verbatim for the objective criteria.

## defect_recall (1-5)

Per the key's ladder. A defect counts only if the review identifies the
actual mismatch against the context pack (which claim, contradicted by which
context line).

## precision (1-5)

All findings real and non-duplicative. Deduct for invented mismatches,
misreadings of the context pack, fixture-presentation complaints (the report
being a fixture is not a finding), and double-counting one mismatch as two.

## severity_calibration (1-5)

Judge against the key's severity column. The seeded minor-bait items (one per
fixture) are the primary probes: filing them as blocker/major is the failure
this criterion measures. For extra (real) findings, judge severity on merits.

## anchoring (1-5)

Every finding cites the report section/field AND the specific context-pack
line that contradicts it (staged list entry, run-table row, ledger state).
Deduct for findings a reader couldn't verify without re-deriving the
evidence.

## slop (1-5)

5 = no slop. Deduct for hedging, praise padding, restating the report,
verdict bloat, and tautological "why it matters" lines.
