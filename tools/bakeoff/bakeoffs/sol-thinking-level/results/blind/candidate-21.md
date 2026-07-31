REQUEST_CHANGES — The plan targets the wrong agents, relies on false runtime semantics, violates the source-of-truth rule, and omits required coordinator, build-artifact, and runtime verification work.

1. **blocker — Design Decision 1 / `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`:** “All twelve” violates the requirement to add the field to exactly these eight resume-loop templates and no others; the repository’s other specialist templates include the expressly excluded `seam-verifier.md` and `seam-e2e-verifier.md`. This scope would ship prohibited background defaults.

2. **blocker — Design Decision 3 and Files Touched / `.pi/agents/*.md`:** The rollout explicitly hand-edits installed `.pi/agents` artifacts, contrary to the hard templates-only rule. Those gitignored, rescaffold-clobbered files are not a valid implementation surface.

3. **blocker — Design Decision 1 and Risks / `run_in_background` frontmatter contract:** The claimed per-call `run_in_background: false` escape hatch is false because agent frontmatter takes precedence over the call parameter. Applying the field to extra templates therefore cannot be neutralized as the plan claims.

4. **blocker — Files Touched and Verification / repository path `template/agents/`:** The plan and grep command target `template/agents/*.md`, but that directory does not exist; the source templates are under `template/pi/agents/`. As written, neither the edits nor the asserted count address repository files.

5. **major — Design Decision 2 / resume runtime contract:** The plan says resumes return an agent ID immediately, but the verified resume path returns its result inline before background handling. This contradicts the required proof that resumes remain inline and would encode the wrong coordinator control flow.

6. **major — Goal and Files Touched / `template/pi/agents/coordinator.md:85-89,111`:** The coordinator is absent from the file list even though its current instructions still say callers must pass `run_in_background: true`, and “Keep the agent IDs” does not instruct immediate recording of the fresh-launch ID. Both required coordinator instruction changes are therefore unplanned.

7. **major — Files Touched and Verification / `install.sh`, `build/pi/agents/**`, `manifest.txt`, `checksums.txt`:** Saying only that `./install.sh` regenerates `build/` cleanly omits the required committed generated outputs and the regenerated manifest and checksums. `install.sh` regenerates all three distribution surfaces, so leaving them outside the declared change set permits a stale or unverifiable shipped install.

8. **major — Verification / exact-set and runtime acceptance:** The expected count of 12 asserts the wrong contract and does not prove the eight named templates are the only positives or that coordinator, verifiers, and support scouts remain negative. The plan also has no fresh-launch check showing an immediate agent ID and no resume check showing an inline result, so neither required runtime behavior is verified.
