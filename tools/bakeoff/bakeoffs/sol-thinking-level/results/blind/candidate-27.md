REQUEST_CHANGES — The plan contradicts the required agent scope and runtime semantics, violates the template-only rule, and omits required coordinator, distribution, and runtime verification work.

1. **blocker — Design Decision 1 / `template/pi/agents/{seam-verifier,seam-e2e-verifier,seam-fixer,seam-scoper}.md`:** Applying the setting to all twelve top-level specialist templates violates the exact eight-file allowlist and necessarily includes both verifier templates; the acceptance contract permits only master-planner, master-plan-reviewer, seam-planner, seam-plan-reviewer, seam-implementer, seam-reporter, seam-report-reviewer, and seam-github.

2. **blocker — Design Decision 3 and Files Touched / `.pi/agents/*.md`:** The proposed rollout hand-edits installed `.pi/agents/**` artifacts, which the acceptance contract expressly forbids because rescaffolding clobbers them.

3. **major — Design Decision 1 and Risks / agent `run_in_background` precedence:** The claimed per-call `run_in_background: false` escape hatch does not exist: frontmatter takes precedence over the call parameter, so every wrongly included single-shot agent would remain backgrounded.

4. **major — Design Decision 2 / resume path:** The plan claims resumes return an agent ID immediately, but the authoritative runtime contract says resume returns its result inline before the background branch. The proposed unified fresh-launch/resume handling therefore specifies the wrong coordinator behavior.

5. **major — Files Touched / `template/pi/agents/coordinator.md`, “Foreground vs background” and “Keep the agent IDs”:** The plan omits the required coordinator edit, leaving the stale instruction to pass `run_in_background: true` for concurrent launches and adding no instruction to record a fresh launch's returned agent ID immediately.

6. **major — Files Touched and Verification / `install.sh`, `build/pi/agents/*.md`, `manifest.txt`, `checksums.txt`:** The plan names none of the generated distribution files that must be committed with the template changes. `install.sh` runs `build.sh`, regenerates `manifest.txt`, and regenerates `checksums.txt`, so saying only that it regenerates `build/` cleanly does not establish the required committed artifact set.

7. **major — Files Touched and Verification / `template/pi/agents/`:** Both implementation and grep target the nonexistent `template/agents/` path. The asserted count of 12 also contradicts the required count of eight, and a positive aggregate count would not prove absence from verifiers, support scouts, the coordinator, or other non-allowlisted templates.

8. **major — Verification / fresh launch and resume behavior:** No verification launches a fresh affected specialist to demonstrate an immediate agent ID, and no verification resumes that ID to demonstrate an inline result. Both runtime observations are explicit acceptance requirements.
