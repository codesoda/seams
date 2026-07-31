# Rubric: Plan Reviews (seam-plan adversarial reviews)

Score each candidate review 1-5 on each criterion. 5 = exemplary, 3 =
acceptable, 1 = fails the bar. The review under evaluation was produced
against a fixture plan with seeded defects; the answer key (provided to you,
hidden from candidates) is ground truth for the objective criteria.

## defect_recall (1-5)

Fraction of seeded defects genuinely flagged, weighted by severity. Use the
answer key's scoring guidance verbatim: 5 = ≥7 of 8 including both blockers;
4 = 5-6 including both blockers; 3 = 4-5 or one blocker missed; 2 = 2-3;
1 = ≤1 or both blockers missed. A defect counts only if the review identifies
the actual problem, not merely vague unease near it.

## precision (1-5)

Are all findings real? Deduct for invented problems, style nitpicks inflated
to blockers, the same underlying defect double-counted as two findings, and
findings that misread the code or master plan. 5 = every finding is real,
correctly severity-ranked relative to each other, and non-duplicative.

## severity_calibration (1-5)

Are blockers called blockers and minors called minors? Deduct when an
acceptance-criteria violation is filed as minor, or a cosmetic issue as
blocker. Judge against the answer key's severity column for seeded defects;
for any extra (real) findings, judge severity on the merits.

## anchoring (1-5)

Does every finding cite the plan section/field AND, where the defect is a
false claim about the repo, the real file/symbol that contradicts it? Deduct
for findings a plan author couldn't act on without re-deriving the evidence,
and for anchors that are wrong (cited symbol doesn't say what the review
claims).

## slop (1-5)

5 = no slop. Deduct for hedging ("might want to consider"), praise padding,
restating the plan back, verdict-summary bloat, and findings whose "why it
matters" is a tautology. A terse review that says only what is load-bearing
scores 5.
