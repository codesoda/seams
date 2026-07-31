REQUEST_CHANGES — The plan targets the wrong files and agents, contradicts both authoritative runtime facts, and omits required coordinator, build-output, and runtime verification work.

1. **blocker — Design Decision 1 / `template/pi/agents/*.md`:** CH-032 names exactly eight resume-loop templates, but the plan proposes “all twelve” and explicitly includes verifiers and support scouts, which the acceptance criteria exclude. The repository contains 18 agent templates, so “all twelve specialist templates” is also not a determinate target set.

2. **blocker — Design Decision 3 and Files Touched / `.pi/agents/*.md`:** The rollout requires hand-editing installed `.pi/agents` artifacts. CH-032 makes that a hard prohibition because those files are generated and clobbered on rescaffold.

3. **blocker — Files Touched and Verification / `template/pi/agents/`:** Every source path in the plan is `template/agents/*.md`, but that directory does not exist; the real sources are under `template/pi/agents/`. As submitted, the stated edits and grep command cannot operate on the required templates.

4. **major — Design Decision 1 / pi-subagents frontmatter precedence:** The claimed per-call `run_in_background: false` escape hatch is false: agent frontmatter takes precedence over the call parameter. Applying the setting to excluded single-shot roles would therefore force them into background execution.

5. **major — Design Decision 2 / pi-subagents resume path:** The plan says resumes will return an agent ID immediately, contradicting the verified fact that resume returns its result inline before the background branch. This would encode the wrong coordinator control flow and fails the required inline-resume contract.

6. **major — Files Touched / `template/pi/agents/coordinator.md` lines 84–91 and 111:** The plan omits the coordinator entirely, leaving the stale instruction to pass `run_in_background: true` for concurrent launches. It also does not add the required instruction to record a fresh launch’s returned agent ID immediately.

7. **major — Files Touched and Verification / `install.sh`, `build/`, `manifest.txt`, `checksums.txt`:** The plan only says `./install.sh` regenerates `build/` cleanly and does not include `build/`, `manifest.txt`, or `checksums.txt` in the committed file set. Local `install.sh` runs `build.sh` and regenerates both manifest and checksums, so omitting those generated artifacts violates the required source/distribution commit discipline.

8. **major — Verification / fresh launch and resume behavior:** No verification launches a fresh configured specialist to prove that the call returns an agent ID immediately, and no resume proves that the result still returns inline. Running the installer cannot demonstrate either required runtime behavior.

9. **major — Verification / exact-role selection:** Even with the path corrected, counting matches does not prove that all and only the eight named templates contain the setting or that the coordinator, verifiers, scoper/fixer, and support scouts remain unchanged. `grep -c` over a glob also emits a separate count per file rather than the asserted single total of 12.
