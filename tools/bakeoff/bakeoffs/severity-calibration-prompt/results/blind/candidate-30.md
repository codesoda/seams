REQUEST_CHANGES — The plan targets the wrong files, contradicts the required runtime semantics, and omits the required coordinator, generated-artifact, and runtime-verification work.

1. **blocker — Files Touched and Verification; `template/pi/agents/`:** The plan targets `template/agents/*.md`, but that directory does not exist; the specialist sources are under `template/pi/agents/`. Its implementation scope and grep command therefore cannot operate on the required templates.

2. **blocker — Design Decision 1; `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`:** “All twelve specialist templates” violates the exact-eight allowlist and the explicit exclusion of verifiers and support scouts. The repository has 17 non-coordinator agent templates, so “twelve” also fails to identify an executable file set.

3. **blocker — Design Decision 1 and Risks; pi-subagents frontmatter precedence:** The claimed per-call `run_in_background: false` escape hatch is false because agent frontmatter takes precedence over the tool parameter. Applying the setting to single-shot roles would force them into background execution rather than leave them unaffected.

4. **blocker — Design Decision 2; pi-subagents resume path:** The plan says resumes return an agent ID immediately, contradicting the authoritative runtime fact that resume returns its result inline before the background branch. This would make the coordinator implement the wrong resume contract.

5. **blocker — Design Decision 3 and Files Touched; `template/pi/agents/coordinator.md` Hard Rules:** The rollout explicitly hand-edits `.pi/agents/*.md`, which the acceptance criteria and coordinator hard rules forbid because those installed artifacts are clobbered on rescaffold. Updating templates in the same commit does not make those direct installed-artifact edits permissible.

6. **blocker — Files Touched and Risks; `template/pi/agents/coordinator.md` “How You Drive Subagents”:** The plan omits the required coordinator prompt change and incorrectly classifies the work as frontmatter-only. The existing prompt still says to pass `run_in_background: true` for concurrent launches and does not require recording the returned fresh-launch agent ID immediately.

7. **blocker — Files Touched and Verification; `install.sh`, `build/pi/agents/`, `manifest.txt`, `checksums.txt`:** The plan mentions running `./install.sh` but omits the generated `build/` outputs and the regenerated manifest and checksums from the committed file set. `install.sh` regenerates all three surfaces, and the acceptance contract requires them to be committed with the template changes.

8. **blocker — Verification; fresh-launch and resume behavior:** The proposed grep neither proves the exact-eight allowlist nor proves the required negative exclusions, and `grep -c` over a glob reports per-file counts rather than one total of 12. No verification demonstrates that a fresh specialist launch returns an ID immediately while a resume still returns inline.
