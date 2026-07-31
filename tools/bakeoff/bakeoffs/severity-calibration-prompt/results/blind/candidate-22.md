REQUEST_CHANGES — The plan reverses the required runtime contract, targets the wrong files, and omits required prompt, build-artifact, and runtime verification work.

1. **blocker — Design Decisions 1 / `template/pi/agents/*.md`:** The plan adds the setting to twelve specialists instead of exactly `master-planner`, `master-plan-reviewer`, `seam-planner`, `seam-plan-reviewer`, `seam-implementer`, `seam-reporter`, `seam-report-reviewer`, and `seam-github`. The actual directory also contains verifiers, support scouts, `seam-scoper`, and `seam-fixer`; changing twelve templates violates the exact-eight boundary and the explicit verifier/support/coordinator exclusions.

2. **blocker — Design Decision 1 / pi-subagents precedence contract:** The claimed per-call `run_in_background: false` escape hatch is false: agent frontmatter takes precedence over the tool parameter. This design would make every mistakenly modified single-shot specialist impossible to force foreground.

3. **blocker — Design Decision 2 / pi-subagents resume path:** The claim that resumes return an agent ID immediately is the opposite of the verified runtime behavior; resume returns its result inline before the background branch. The proposed unified coordinator code path would mishandle every resumed specialist.

4. **blocker — Design Decision 3 and Files Touched / `.pi/agents/**`:** The rollout explicitly hand-edits installed `.pi/agents/*.md` artifacts. Those files are forbidden edit targets and are clobbered on rescaffold; the required source-only workflow changes templates and then runs `./install.sh`.

5. **blocker — Files Touched and Verification / `template/pi/agents/`:** Both sections use `template/agents/*.md`, but that directory does not exist; the repository source directory is `template/pi/agents/`. The stated edits and grep command therefore cannot implement or verify the change.

6. **blocker — Files Touched / `template/pi/agents/coordinator.md` (“Foreground vs background”):** The required coordinator update is absent. Its current text still says to pass `run_in_background: true` for concurrent launches, and the plan does not add an instruction to record the fresh-launch agent ID immediately.

7. **blocker — Files Touched and Verification / `install.sh`, `build/`, `manifest.txt`, `checksums.txt`:** The plan lists none of the generated `build/pi/agents/*.md`, `manifest.txt`, or `checksums.txt` outputs that acceptance requires committing together. `install.sh` regenerates all three surfaces, so saying only that it regenerates `build/` cleanly does not verify the committed artifact set.

8. **blocker — Verification / exact template boundary:** Counting twelve positive matches cannot prove the required contract. Verification must prove positives on exactly the eight named templates and absence on the coordinator, both verifiers, all support scouts, and every other non-target template.

9. **blocker — Verification / fresh launch and resume behavior:** The plan contains no runtime check that a fresh target-specialist launch returns an agent ID immediately or that a resume still returns inline. Both behaviors are explicit acceptance requirements, and the plan's own resume expectation is false.
