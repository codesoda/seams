REQUEST_CHANGES — The plan implements the wrong agent set and relies on runtime behavior that the authoritative contract explicitly rules out.

1. **blocker — Design Decisions 1 / `template/pi/agents/{seam-verifier,seam-e2e-verifier,seam-scoper,seam-fixer}.md`:** Applying the field to twelve top-level specialists violates the requirement to change exactly the eight named resume-loop templates; the two verifiers are expressly excluded, and the scoper and fixer are outside the exact target set. Because frontmatter takes precedence, the claimed per-call `run_in_background: false` escape hatch cannot prevent these unintended agents from running in the background.

2. **blocker — Design Decision 3 and Files Touched / `.pi/agents/*.md`:** The proposed rollout hand-edits installed `.pi/agents/**` artifacts, directly violating the hard rule that changes are template-only and installed artifacts are clobbered on rescaffold.

3. **blocker — Design Decision 2 / pi-subagents resume path:** The plan claims resumes will return an agent ID immediately, but the authoritative runtime fact says resume returns its result inline before the background branch. This would make the coordinator's proposed unified fresh-launch/resume control flow incorrect.

4. **major — Files Touched / `template/pi/agents/coordinator.md` “Foreground vs background” and agent-ID guidance:** The coordinator is omitted even though its instruction that `run_in_background: true` must be passed for an immediate ID becomes stale, and the plan adds no instruction to record the returned ID immediately. The current generic “Keep the agent IDs” text does not establish the required immediate capture on fresh launch.

5. **major — Design Decision 1, Files Touched, and Verification / `template/pi/agents/`:** Every proposed template path and the grep command use nonexistent `template/agents/` rather than the repository's actual `template/pi/agents/` directory. As written, the edits and count check cannot operate on the files under review.

6. **major — Files Touched and Verification / `install.sh`, `build/`, `manifest.txt`, `checksums.txt`:** Although `./install.sh` regenerates the distribution, the plan does not include the generated `build/` files, `manifest.txt`, or `checksums.txt` in the committed file set and does not verify their synchronization. This violates the required source/build/install artifact discipline.

7. **major — Verification / fresh launch and resume behavior:** The plan omits the required runtime demonstration that a fresh target-specialist launch returns an agent ID immediately and that a resume still returns inline. Its count-only grep also cannot prove that all and only the eight required templates contain the field or that the coordinator, verifiers, and support scouts do not.
