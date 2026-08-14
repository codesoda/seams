# Rubric: Revised seam-plan quality

Judges see only the final plan. They do not see workspaces, command logs,
mechanical audits, timings, or the variant. Score every criterion 1-5.

## finding_coverage

Use the answer key's task-specific eight-obligation ladder exactly. A keyed
obligation counts only when the plan states the required contract, not when it
uses vague nearby language. In notes, report `task-N: X/8` and name every missed
or weak obligation.

## decision_integrity

Does the revised plan pin one executable, internally coherent design with no
implementation decision left open? Deduct for contradictory retry counts,
status mappings, file/symbol anchors, migration order, public-type ambiguity,
or verification commands that cannot establish the stated outcome. A blocker
contradiction caps this criterion at 2.

## consistency

Do Human Summary, boundary, decisions, code changes, tests, and risks describe
the same post-review design? Deduct for stale pre-revision statements, especially
fail-open auth, three-retry behavior, local-cache deployment coordination, or
other mixed old/new contracts.

## clarity

Could a cold engineer implement and review the revised plan without re-reading
or guessing? Deduct for undefined actors, ambiguous sequencing, unclear error
ownership, or references whose target is not named.

## slop

5 means concise, direct, and proportional to risk. Deduct for repeated rationale,
narrating the review process, decorative prose, hedging, marketing adjectives,
or restating unchanged sections without adding a decision. Do not reward extra
length.
