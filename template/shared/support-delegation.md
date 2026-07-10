## Optional Nested Support

This specialist may use its child-safe `Agent`, `get_subagent_result`, and
`steer_subagent` tools for bounded retrieval by the role-specific support agents
listed below. The runtime enforces that allowlist and a hard depth cap; leaf
support agents cannot launch other agents.

Use at most one batch of three support agents, only during the initial discovery
or review round. Give each a bounded, self-contained retrieval question and say
what you already searched to prevent duplicate work. Launch independent read-only
requests **in parallel by default** with `run_in_background: true`; serialize only
when one request genuinely depends on another. Collect every result, then continue
your own task. A `support-callsite-tracer` accepts either an exact `path:symbol`
or a fuzzy target, so do not create a file-finder → tracer dependency.

Do not delegate judgment, writing, implementation, verification, or decisions you
own. Support output is **raw retrieval evidence, not a conclusion**. Re-read every
citation that materially affects your artifact or verdict. A missing result is
not evidence that a claim is true. Your final result must describe your own
checks, not attribute judgment to a support agent.
