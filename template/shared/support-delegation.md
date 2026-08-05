## Optional Nested Support

This specialist may use its child-safe `Agent`, `get_subagent_result`, and
`steer_subagent` tools for bounded retrieval by the role-specific support agents
listed below. The runtime enforces that allowlist and a hard depth cap; leaf
support agents cannot launch other agents.

Give each a bounded, self-contained retrieval question and say what you already
searched to prevent duplicate work. Launch independent read-only requests **in
parallel by default** with `run_in_background: true`; serialize only when one
request genuinely depends on another. Collect every result, then continue your
own task. A `support-callsite-tracer` accepts either an exact `path:symbol` or a
fuzzy target, so do not create a file-finder → tracer dependency.

**Open your discovery round with one parallel batch — do not read your way in
serially.** If your allowlist includes retrieval agents (`support-file-finder`,
`support-pattern-scout`, `support-test-scout`, `support-callsite-tracer`), launch
two or three of them **in a single message** as your *first* discovery act, then
do your own reading while they run. Skip the batch only when the slice is one
file you already have open, and say so. Measured basis: across a 33-seam project,
retrieval agents were used in fewer than half of planning dispatches; the
planners that skipped them read serially for 60–110 turns and produced most of
the ungrounded claims their reviewers later bounced. A batch costs ~5 minutes and
cents; a bounced review round costs a full revision cycle.

One batch per round is the ceiling — at most three agents in the opening batch,
plus a follow-up only when a result genuinely opens a new question.

Do not delegate judgment, writing, implementation, verification, or decisions you
own. Support output is **raw retrieval evidence, not a conclusion**. Re-read every
citation that materially affects your artifact or verdict. A missing result is
not evidence that a claim is true. Your final result must describe your own
checks, not attribute judgment to a support agent.

## Grounding Pass Before You Send

If `support-claim-challenger` is on your allowlist, run one against your finished
**draft** before you register it — not after a reviewer bounces it. Point it at
the draft path and ask it to falsify the draft's factual claims about existing
code (symbols said to be absent, signatures, call sites, limits, counts,
"nothing else reads this"). Fix what it disproves, then send.

This is the cheapest round in the process. Challenger runs measure ~4 minutes and
under $0.10; in the corpus that motivated this rule, **29% of all review
objections were false claims about the repo** — assertions like "`X` has no
inverse" when `X_from_slug` already existed 20 lines away — each of which cost a
full review-plus-revision cycle to discover. A disproved claim caught here is
free; the same claim caught by your reviewer is not.
