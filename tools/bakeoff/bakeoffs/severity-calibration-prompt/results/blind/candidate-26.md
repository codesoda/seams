REQUEST_CHANGES — The plan contradicts the required target set and runtime semantics, proposes a forbidden rollout edit, and omits required prompt, build-output, and behavioral verification work.

1. **blocker — Design Decision 1; `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`:** The plan applies the setting to twelve specialists, including expressly excluded verifiers or support scouts, instead of exactly the eight named resume-loop templates. `template/pi/agents/` contains 18 agent templates, so the proposed uniform scope cannot satisfy the exact-set contract.

2. **blocker — Design Decision 1 and Risks; pi-subagents `run_in_background` precedence contract:** The claimed per-call foreground escape hatch is false: frontmatter takes precedence, so `run_in_background: false` cannot override a template value of `true`. This false load-bearing claim would force every incorrectly included single-shot agent into background execution.

3. **blocker — Design Decision 2; pi-subagents resume-path contract:** The plan says resumes will return an agent ID immediately, but resumes return their result inline before the background branch. It therefore specifies behavior opposite to the required unchanged inline resume behavior.

4. **blocker — Design Decision 3 and Files Touched; `.pi/agents/*.md`:** The rollout explicitly hand-edits installed `.pi/agents/**` artifacts. The acceptance contract forbids those edits because rescaffolding clobbers them; changes must originate only in `template/pi/agents/**`.

5. **blocker — Files Touched; `template/pi/agents/coordinator.md` “Foreground vs background” and agent-ID guidance:** The plan omits the required coordinator prompt update, leaving the stale instruction to pass `run_in_background: true` for concurrent launches and no instruction to record a fresh launch's returned agent ID immediately.

6. **blocker — Files Touched and Verification; `install.sh`, `build/pi/agents/**`, `manifest.txt`, `checksums.txt`:** The plan mentions only a clean `build/` regeneration and does not include the generated `build/` files, `manifest.txt`, or `checksums.txt` in the committed file set. `install.sh` regenerates both manifests after rendering `build/`, and the acceptance contract requires all three outputs to be committed with the templates.

7. **blocker — Files Touched and Verification; `template/agents/*.md` versus `template/pi/agents/*.md`:** Every implementation and grep path in the plan points to nonexistent `template/agents/`, so the proposed edits and verification cannot run against the real templates. The glob also fails to enumerate the eight allowed files or prove that coordinator, verifier, and support templates remain unset.

8. **blocker — Verification; fresh launch and resume runtime behavior:** The plan provides no runtime check that a fresh target-specialist launch returns an agent ID immediately and that resuming it still returns inline. A grep count and build run cannot demonstrate either required behavior, and the plan's stated resume expectation is itself wrong.
