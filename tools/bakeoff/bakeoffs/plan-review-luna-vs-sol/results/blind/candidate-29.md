REQUEST_CHANGES — The plan violates the required role boundary, runtime semantics, source-of-truth rule, coordinator update, build discipline, and behavioral verification.

1. **blocker — Design Decision 1; `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`:** Applying the setting to “all twelve” specialists violates the exact-eight scope and explicitly includes prohibited verifier and support roles. Its claimed per-call `false` escape hatch is invalid because frontmatter takes precedence over the tool parameter.

2. **blocker — Design Decision 3 and Files Touched; `.pi/agents/*.md`:** Direct rollout edits to installed `.pi/agents/**` artifacts violate the hard templates-only rule. Those files are generated per-project artifacts and are clobbered on rescaffold.

3. **blocker — Design Decision 2; pi-subagents resume path:** The plan says resumes return an agent ID immediately, but resumes return their result inline before background dispatch. This designs the coordinator around a runtime behavior the change cannot produce.

4. **major — Files Touched; `template/pi/agents/coordinator.md`, “Foreground vs background”:** The coordinator template is absent from scope even though its current instruction says to pass `run_in_background: true` for concurrent launches and the acceptance contract requires that stale guidance to change. The plan also contains no coordinator instruction to record a fresh launch’s returned agent ID immediately.

5. **major — Design Decision 1, Files Touched, and Verification; `template/agents/*.md`:** `template/agents/` does not exist; the repository’s agent sources are under `template/pi/agents/`. Both the proposed edits and the grep command therefore target no source templates.

6. **major — Files Touched and Verification; `install.sh`, `build/`, `manifest.txt`, `checksums.txt`:** The plan omits the generated `build/` files and regenerated `manifest.txt` and `checksums.txt` from the committed file set. `install.sh` regenerates all three surfaces, so merely stating that it rebuilds `build/` does not satisfy the required synchronized commit.

7. **major — Verification:** No check demonstrates that a fresh launch returns an agent ID immediately or that a resume still returns inline. The proposed count also cannot prove that exactly the named eight templates changed while coordinator, verifiers, support scouts, and every other template remained unset.

8. **minor — Risks:** “Low” and “frontmatter-only” rely on the nonexistent override escape hatch and contradict the required coordinator prompt and generated-artifact changes. The risk assessment therefore masks the plan’s non-overridable effect on every wrongly included role.
