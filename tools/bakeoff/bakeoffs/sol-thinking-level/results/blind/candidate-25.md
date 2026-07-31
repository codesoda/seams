REQUEST_CHANGES — The plan violates the required role boundary and runtime semantics, edits forbidden installed artifacts, and omits required coordinator, build, and behavioral verification work.

1. **blocker — Design Decisions 1 and 3 / `template/pi/agents/*.md`:** The plan applies the setting to “all twelve” specialists, while CH-032 permits exactly master-planner, master-plan-reviewer, seam-planner, seam-plan-reviewer, seam-implementer, seam-reporter, seam-report-reviewer, and seam-github and forbids verifiers and support scouts. Its claimed per-call foreground escape hatch is also false because frontmatter takes precedence over the call parameter.

2. **blocker — Design Decision 2 / pi-subagents resume contract:** The plan says resumes will return an agent ID immediately, but the authoritative runtime behavior returns resumed results inline before the background branch. The proposed single coordinator code path therefore encodes the opposite of the required resume behavior.

3. **blocker — Design Decision 3 and Files Touched / `.pi/agents/*.md`:** The rollout explicitly hand-edits installed `.pi/agents/**` files. CH-032 makes this a hard prohibition because those artifacts are clobbered on rescaffold.

4. **major — Files Touched / `template/pi/agents/coordinator.md` (“Foreground vs background” and agent-ID guidance):** The coordinator is absent from the change surface, so its stale instruction to pass `run_in_background: true` remains and no instruction requires recording the returned fresh-launch agent ID immediately. Both coordinator changes are explicit acceptance requirements.

5. **major — Files Touched and Verification / `template/pi/agents/`:** The plan names `template/agents/*.md`, which does not exist; the repository has 18 agent templates under `template/pi/agents/`. As submitted, both the edits and grep verification target the wrong path.

6. **major — Files Touched and Verification / `install.sh`, `manifest.txt`, and `checksums.txt`:** The plan mentions only regenerated `build/` output and does not include `build/pi/agents/**`, `manifest.txt`, or `checksums.txt` in the committed surface. Local `./install.sh` regenerates all three distribution surfaces, and CH-032 requires them to be committed together with the templates.

7. **major — Verification / fresh launch and resume behavior:** No runtime check demonstrates that a fresh affected specialist returns an agent ID immediately or that resuming it still returns inline. Those are required behavioral acceptance checks and cannot be established by grep or a clean build.

8. **major — Verification / exact-role assertions:** `grep -c 'run_in_background: true' template/agents/*.md` would fail on the nonexistent path and, with a corrected glob, reports a count per file rather than one total. It also cannot prove that all eight required templates have the key exactly once while the coordinator, verifiers, support scouts, seam-scoper, and seam-fixer do not.
