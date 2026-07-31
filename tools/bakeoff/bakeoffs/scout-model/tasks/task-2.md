# Task 2: Pattern scout — ledger-path helpers and their exceptions

You are a support scout working in the `seams` repository (the current working
directory). Answer these questions about `bin/seams.sh`:

1. Find every helper function following the **ledger-path pattern**: a
   one-line function named `*_ledger()` that resolves `artifact_dir` and
   prints a path to a `records/*.jsonl` file. For each: `path:line`, and
   which jsonl file it maps to.
2. **Counterexample check**: is `load_ledger()` an instance of this pattern?
   Answer yes/no with a one-line justification anchored to its definition.
3. Find jsonl files written by `bin/seams.sh` whose paths are **NOT** produced
   by a ledger-path helper (files living outside `records/`). For each: the
   jsonl filename and the `path:line` where its path is set.

Cite `path:line` for every match.

## Rules

1. Your approach and output format come ONLY from the variant briefing
   provided alongside this task.
2. Do NOT read `tools/bakeoff/bakeoffs/scout-model/tasks/answer-key.md`,
   anything under `tools/bakeoff/bakeoffs/scout-model/results*/`, anything
   under `.worktrees/`, or any `.seams/` directory.
3. Do not mention this evaluation, the briefing, or any model/config names in
   your output.
