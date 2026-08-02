REQUEST_CHANGES — The plan targets the wrong agents and paths, relies on false runtime behavior, violates the artifact rule, and omits required coordinator, build, and runtime verification work.

1. **blocker — Design Decision 1; `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`:** The proposed uniform change expressly includes verifiers and support scouts instead of limiting frontmatter changes to exactly these eight resume-loop templates. This would violate both the required cardinality and the explicit exclusions.

2. **blocker — Design Decision 1 and Risks; pi-subagents frontmatter precedence:** The claimed per-call `run_in_background: false` escape hatch is false because agent frontmatter takes precedence over the tool argument. Applying the setting to single-shot agents would therefore force them into the background rather than leave them “unaffected.”

3. **blocker — Design Decision 2; pi-subagents resume path:** The plan claims resumes will return an agent ID immediately, but resumes return their result inline before the background branch. Its proposed unified fresh-launch/resume control flow contradicts the required runtime contract.

4. **blocker — Design Decision 3 and Files Touched; `.pi/agents/*.md`:** Direct rollout edits to installed `.pi/agents/**` artifacts violate the hard template-only rule and will be clobbered on rescaffold. The plan therefore mandates forbidden work rather than merely omitting a safeguard.

5. **major — Files Touched and Verification; `template/pi/agents/`:** The plan names `template/agents/*.md`, but that directory does not exist; the real sources are under `template/pi/agents/`. Consequently, both the implementation surface and the proposed `grep` verification command are non-executable as written.

6. **major — Files Touched; `template/pi/agents/coordinator.md` “Foreground vs background”:** The coordinator is absent even though its instruction to “Pass `run_in_background: true` to launch concurrently” becomes stale under background-by-default frontmatter. The plan also contains no coordinator instruction to record each returned fresh-launch agent ID immediately.

7. **major — Files Touched and Verification; `install.sh`, `manifest.txt`, and `checksums.txt`:** The plan mentions only clean `build/` regeneration and does not include the generated `build/pi/agents/**`, `manifest.txt`, or `checksums.txt` in the committed surface. `install.sh` regenerates all three distribution surfaces, which the acceptance contract requires to be committed together.

8. **major — Verification:** Counting twelve positive matches neither proves the exact eight-agent allowlist nor proves absence from verifiers, support scouts, and the coordinator. The plan also omits the required runtime evidence that a fresh specialist launch returns an ID immediately while a resume returns inline.
