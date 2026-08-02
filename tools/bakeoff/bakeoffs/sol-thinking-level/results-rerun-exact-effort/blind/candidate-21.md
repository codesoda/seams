REQUEST_CHANGES — The plan targets the wrong agents and artifacts, contradicts both runtime facts, omits the coordinator contract change, and cannot verify CH-032.

1. **blocker — Design Decision 1 / `template/pi/agents/*.md`:** CH-032 permits frontmatter changes on exactly master-planner, master-plan-reviewer, seam-planner, seam-plan-reviewer, seam-implementer, seam-reporter, seam-report-reviewer, and seam-github; applying the setting to “all twelve” specialists necessarily exceeds that allowlist. This would force fresh verifier, scoper, or fixer launches into the background even though those templates are outside the accepted scope.

2. **blocker — Design Decision 1 and Risks / pi-subagents `run_in_background` precedence:** The claimed per-call `run_in_background: false` escape hatch does not exist because agent frontmatter takes precedence over the tool parameter. The plan therefore bases its expanded target set and “Low” risk rating on behavior that the runtime explicitly does not provide.

3. **blocker — Design Decision 2 / pi-subagents resume path:** Resumes return their result inline before the background branch, contrary to the claim that they return an agent ID immediately. A coordinator built around the proposed unified background-result path would mishandle every resume and violate the required inline-resume behavior.

4. **blocker — Design Decision 3 and Files Touched / `.pi/agents/*.md`:** The rollout explicitly hand-edits installed `.pi/agents` artifacts, which CH-032 forbids and rescaffolding clobbers. The accepted change boundary is templates plus regenerated distribution artifacts, not per-project installed files.

5. **major — Files Touched and Verification / `template/pi/agents/`:** `template/agents/` does not exist; the repository contains the templates under `template/pi/agents/`. Both the proposed edit glob and the grep command are therefore non-executable against the stated target.

6. **major — Files Touched / `template/pi/agents/coordinator.md` “Foreground vs background”:** The plan omits the required coordinator prompt edit, leaving the stale instruction at line 87 to pass `run_in_background: true` for concurrent launches and providing no instruction to record a fresh launch’s returned agent ID immediately. It also leaves the resume-specific `run_in_background: true` guidance at line 413 inconsistent with the inline resume contract.

7. **major — Files Touched and Verification / `install.sh`, `manifest.txt`, `checksums.txt`:** `install.sh` regenerates shared-rendered `build/`, `manifest.txt`, and `checksums.txt`, but the plan names none of those tracked outputs and only asserts that `build/` is regenerated “cleanly.” It does not require the generated distribution, manifest, and checksums to be reviewed and committed together as CH-032 requires.

8. **major — Verification / `grep -c 'run_in_background: true' template/agents/*.md`:** Even with the directory corrected, `grep -c` over a glob emits one count per file rather than a single total of 12, and 12 is the wrong acceptance count. The check proves neither the exact eight-file allowlist nor absence from verifiers, support scouts, and the coordinator.

9. **major — Verification / fresh launch and resume behavior:** No runtime check demonstrates that a fresh affected specialist returns an agent ID immediately or that resuming the same specialist still returns inline. Those are explicit behavioral acceptance criteria and are especially necessary because both runtime assertions in the design are wrong.

10. **major — Tier 3 review surface / `template/shared/seam-plan-template.md`:** This Tier 3 plan has no Human Summary or Tier Rationale and Gates section, despite the repository format requiring the risky change, carrying file/symbol, blast radius, and both human gates. The submitted artifact therefore lacks the required surface for its pre-implementation human approval.
