# Common execution contract — section-patch guidance A/B

This is a controlled plan-revision task. The workflow generation prompt assigns
three exact paths: your candidate workspace, your blind candidate output, and
your mechanical audit JSON output. Use only those assigned paths.

## Procedure

1. Record the workflow-required STARTED epoch before reading anything.
2. Read this common contract, your assigned task, and your assigned variant.
3. Run the experiment setup script with the assigned task id and workspace:

   ```bash
   tools/bakeoff/bakeoffs/section-patch-guidance/support-scripts/setup-workspace.sh \
     <task-id> <assigned-workspace>
   ```

   It prints the exact `PLAN` and `SEAMS` paths. Treat the workspace as the
   project root. Whenever the variant shows a `seams` command, execute the
   printed `SEAMS` path from inside this workspace. Do not use another binary
   or create another workspace.
4. Read the plan and the reviewer findings in your task. Follow the variant's
   revision mechanism exactly. Make only the requested plan revision. Do not
   implement code or change front matter by hand.
5. Do not edit, truncate, replace, or fabricate `.seams/commands.jsonl`,
   `.bakeoff-command-chain.jsonl`, or `.bakeoff-fixture.json`. The printed
   `SEAMS` wrapper binds each CLI mutation's before/after plan hashes.
6. Package the result with the preserved mechanical packager:

   ```bash
   python3 tools/bakeoff/bakeoffs/section-patch-guidance/support-scripts/package-candidate.py \
     --task <task-id> --workspace <assigned-workspace> \
     --output <assigned-blind-candidate> --audit <assigned-audit-json>
   ```

   The packager copies the final plan to the blind output and writes hashes,
   validation status, changed sections, and actual plan-command rows to the
   hidden audit JSON. Do not edit either packaged output afterward.
7. Complete the workflow timing sidecar and reply with the exact required
   `WROTE ...` line.

## Forbidden reads and writes

Do not read:

- `tasks/answer-key.md`;
- the other variant file;
- current files under `template/pi/agents/`, `template/shared/edit-discipline.md`,
  or `build/pi/agents/`;
- `bin/seams.sh`, `seams --help`, git history, or non-current refs;
- another candidate workspace, audit, blind candidate, timing sidecar, or prior
  result.

You may execute the `SEAMS` path printed by setup, but may not inspect its
source or help. Do not modify fixture files, support scripts, the workflow, the
rubric, or anything outside your assigned workspace and assigned outputs.

The variant briefing is the only authority for revision mechanism and approach.
Do not name or hint at the variant in the final plan.
