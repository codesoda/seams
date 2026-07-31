REQUEST_CHANGES — The plan reverses the required runtime contract, targets forbidden and nonexistent paths, and omits required coordinator, generated-artifact, and behavioral-verification work.

1. **blocker — Design Decision 1 / `template/pi/agents/*.md`:** CH-032 requires the flag on exactly eight named resume-loop templates, but the plan proposes twelve and never enumerates an allowlist. The real directory also contains verifiers, support scouts, the coordinator, `seam-scoper`, and `seam-fixer`, so a broad specialist glob cannot establish the required exclusions.

2. **blocker — Design Decision 1 and Risks / pi-subagents precedence contract:** The claimed per-call `run_in_background: false` escape hatch does not exist because agent frontmatter takes precedence over the tool parameter. Applying the flag to a single-shot role would force that role into the background rather than leave it “unaffected in practice.”

3. **blocker — Design Decision 2 / pi-subagents resume path:** The plan claims resumes will return an agent ID immediately, but resumes return their result inline before the background branch is reached. Designing one coordinator code path for fresh launches and resumes would implement the opposite of the required resume contract.

4. **blocker — Design Decision 3 and Files Touched / `.pi/agents/*.md`:** The rollout explicitly hand-edits installed `.pi/agents/**` artifacts, which CH-032 forbids because rescaffolding clobbers them. Updating templates in the same commit does not make those installed-artifact edits permissible.

5. **major — Files Touched and Verification / `template/pi/agents/`:** Every proposed template path uses nonexistent `template/agents/`; the repository path is `template/pi/agents/`. The stated edit glob and grep command therefore cannot implement or verify any target.

6. **major — Files Touched / `template/pi/agents/coordinator.md`, “How You Drive Subagents” and “Commit & PR → ship”:** The plan omits the coordinator even though its foreground/background section still tells callers to pass `run_in_background: true`, and its ship instructions repeat that per-call guidance. It also adds no instruction to record the agent ID immediately after a fresh launch, so the coordinator side of the acceptance criteria is unplanned.

7. **major — Files Touched and Verification / `install.sh`, `manifest.txt`, `checksums.txt`:** The plan lists none of the generated `build/` outputs, `manifest.txt`, or `checksums.txt` that must be committed with the template changes. Saying that `./install.sh` regenerates `build/` “cleanly” does not verify that all three generated surfaces changed as expected and are included together.

8. **major — Verification / fresh `Agent` launch and resume behavior:** No behavioral check demonstrates that a fresh targeted specialist launch returns an agent ID immediately or that resuming it still returns inline. The only proposed count check expects twelve additions, cannot prove the non-target exclusions, and validates the wrong acceptance contract.
