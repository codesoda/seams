REQUEST_CHANGES — The plan violates the exact template scope and hard artifact-editing rule, relies on inverted runtime semantics, and omits required coordinator, build-output, and runtime verification work.

1. **blocker — Design Decision 1; `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`:** Applying the field to “all twelve” specialists violates the contract to change exactly these eight and would add it to four excluded templates. The verified precedence rule means those extra agents cannot be restored to foreground with a per-call `run_in_background: false`.

2. **blocker — Design Decision 3 / Files Touched; `.pi/agents/*.md`:** The rollout explicitly hand-edits installed `.pi/agents/**` artifacts, which the acceptance criteria prohibit because rescaffolding clobbers them. Updating templates in the same commit does not make those installed-artifact edits permissible.

3. **major — Design Decisions 1–2; verified pi-subagents runtime contract:** Both runtime claims are reversed: frontmatter overrides the per-call parameter, and resume returns inline before the background branch. The proposed escape hatch does not exist, and resumed sessions will not return an agent ID immediately.

4. **major — Goal / Files Touched; `template/pi/agents/coordinator.md` “Foreground vs background” and agent-ID guidance:** The plan omits the required coordinator prompt edit, leaving the stale instruction to pass `run_in_background: true` and adding no instruction to record a fresh launch’s returned agent ID immediately.

5. **major — Files Touched / Verification; repository path `template/pi/agents/`:** `template/agents/*.md` does not exist, so the declared edits and grep command do not target the real templates. The repository contains the cited agents under `template/pi/agents/`.

6. **major — Files Touched / Verification; `install.sh`, `build/pi/agents/**`, `manifest.txt`, `checksums.txt`:** The plan mentions running `./install.sh` but does not include the regenerated `build/`, manifest, and checksum artifacts in its touched/committed surface. `install.sh` regenerates all three, and the acceptance criteria require committing them together with the templates.

7. **major — Verification:** A count of 12 checks the wrong contract and does not prove exact inclusion, exclusion of verifiers/support scouts/coordinator, or valid frontmatter placement. The plan also provides no runtime check that a fresh specialist launch immediately returns an agent ID and a resume still returns its result inline.
