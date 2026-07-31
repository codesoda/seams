REQUEST_CHANGES — The plan changes forbidden roles and artifacts, contradicts both runtime facts, omits required coordinator and distribution work, and cannot verify CH-032.

1. **blocker — Design Decision 1 / `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`:** CH-032 requires exactly these eight templates, but the plan proposes all twelve specialists. That necessarily adds the setting to four roles outside the accepted set, including roles the requirement excludes.

2. **blocker — Design Decision 1 and Risks / agent-frontmatter precedence:** The claimed `run_in_background: false` per-call escape hatch does not exist: the verified runtime contract says agent frontmatter takes precedence over the tool parameter. Applying `true` to single-shot agents therefore changes their behavior and cannot be overridden as the plan claims.

3. **blocker — Design Decision 2 / resume path:** The plan says resumes will return an agent ID immediately, while the verified runtime contract says a resume returns its result inline before the background branch. This designs coordinator handling around behavior that will not occur.

4. **blocker — Design Decision 3 and Files Touched / `.pi/agents/*.md`:** Direct rollout edits to installed `.pi/agents/**` artifacts violate the explicit hard rule and will be clobbered on rescaffold. CH-032 permits template edits followed by regeneration, not hand-edited installed copies.

5. **major — Files Touched / `template/pi/agents/coordinator.md`, “Foreground vs background” and “Keep the agent IDs”:** The plan omits the required coordinator edit, leaving the current instruction to pass `run_in_background: true` and no instruction to record the returned fresh-launch ID immediately. The acceptance criterion explicitly requires both prompt changes.

6. **major — Design Decision 1, Files Touched, and Verification / repository path `template/pi/agents/`:** Every proposed template path uses nonexistent `template/agents/`; the repository stores these files under `template/pi/agents/`. The stated edits and grep therefore do not target the implementation surface.

7. **major — Files Touched and Verification / `install.sh`, `manifest.txt`, `checksums.txt`:** Although `install.sh` rebuilds `build/` and regenerates both distribution indexes, the plan neither lists those generated changes nor requires committing `build/`, `manifest.txt`, and `checksums.txt` together. A clean regeneration alone does not satisfy the distribution-commit contract.

8. **major — Verification / `grep -c 'run_in_background: true' template/agents/*.md`:** The command fails against the nonexistent path and, with a corrected glob, reports a count per file rather than a single total of 12. It also validates the wrong cardinality and provides no negative assertions for coordinator/verifiers/support roles, no coordinator-text assertion, and no runtime evidence that a fresh launch returns an ID immediately while a resume remains inline.
