REQUEST_CHANGES — The plan targets the wrong source set, relies on false dispatch semantics, mandates forbidden installed-artifact edits, and omits required coordinator, distribution, and runtime validation work.

1. **blocker — Design Decision 1; `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`:** Adding the field to twelve templates violates the exact-eight contract and necessarily changes four non-target agents; verifiers, support agents, the coordinator, and every other template must remain without the field. This would ship a broader execution-policy change than CH-032 permits.

2. **blocker — Design Decision 1, per-call override claim:** The claimed `run_in_background: false` escape hatch does not exist because agent frontmatter takes precedence over the per-call parameter. Any non-target agent given `true` in frontmatter could not be forced back to foreground by the coordinator.

3. **blocker — Design Decision 2, resume behaviour:** The plan states that resumes return an agent ID immediately, but the resume path returns its result inline before the background branch is reached. Designing one handling path for fresh launches and resumes reverses the required resume contract and would mishandle inline resume results.

4. **blocker — Design Decision 3 / Files Touched; `template/pi/agents/coordinator.md:581`:** Hand-editing `.pi/agents/*.md` is expressly forbidden and those installed artifacts are clobbered on rescaffold. The proposed rollout therefore modifies a prohibited, non-durable surface.

5. **blocker — Files Touched / Verification; `template/pi/agents/`:** `template/agents/` does not exist; the repository sources are under `template/pi/agents/`. Both the proposed edit glob and grep command miss every intended template.

6. **major — Files Touched; `template/pi/agents/coordinator.md:83-111`:** The plan omits the required coordinator edit, leaving the current “Pass `run_in_background: true` to launch concurrently” guidance stale and adding no instruction to record a fresh launch's returned agent ID immediately. The coordinator would not adopt the new default safely.

7. **major — Files Touched / Verification; `install.sh:90-102`, `manifest.txt`, `checksums.txt`:** The deliverables omit regenerated `build/pi/agents/**`, `manifest.txt`, and `checksums.txt` and never require them to be committed together. `./install.sh` regenerates all three distribution surfaces, and omitting them leaves the shipped remote-install snapshot or its integrity metadata stale.

8. **major — Verification, grep count:** The proposed count encodes the rejected value 12, cannot prove the exact named eight or forbidden-file absence, and `grep -c` over a glob reports a separate count for each file rather than one total. It cannot establish the static acceptance contract even after correcting the directory.

9. **major — Verification, runtime contract:** No check demonstrates that a fresh targeted-specialist launch returns an agent ID immediately or that resuming that ID still returns inline. Those two runtime observations are explicit acceptance evidence, and the plan currently asserts the opposite result for resumes.
