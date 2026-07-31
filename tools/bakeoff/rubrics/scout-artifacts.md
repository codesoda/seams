# Rubric: Scout Artifacts (support-scout lookups)

Score each candidate 1-5 per criterion. 5 = exemplary, 3 = acceptable, 1 =
fails the bar. Candidates answered repo-lookup questions with a hidden
ground-truth answer key (provided to you): score recall and precision
strictly against it, per its scoring guidance.

## recall (1-5)

Completeness against the answer key, all questions counted. Use the key's
ladder verbatim. An answer that hedges ("there may be more") instead of
finding them is a miss, not a hedge credit.

## precision (1-5)

No invented or wrong matches. Deduct per false positive: comment lines cited
as code sites, near-miss functions claimed as pattern instances, files that
don't exist, wrong enclosing functions. 5 = zero false positives.

## anchoring (1-5)

Every claim carries `path:line` (small line drift vs the key is fine — the
key predates possible edits); definitions labeled distinctly from call sites
where asked; each answer states the search pattern used so it can be re-run.
Deduct for unanchored claims and missing completeness claims.

## slop (1-5)

5 = no slop. Scouts report; they do not narrate. Deduct for summaries,
recommendations, restated task text, per-question preambles, and hedging.
A bare, complete, correctly-anchored list scores 5.
