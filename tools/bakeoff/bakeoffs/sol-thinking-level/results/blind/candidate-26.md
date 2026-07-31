REQUEST_CHANGES — The plan contradicts the required specialist scope and runtime semantics, edits forbidden artifacts, and omits required coordinator and verification work.

1. **blocker — Design Decision 1 / `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`:** Applying the setting to “all twelve” specialists violates the requirement that exactly these eight resume-loop templates receive it and that verifiers and support scouts do not.

2. **blocker — Design Decision 3 and Files Touched / `.pi/agents/**`:** The rollout explicitly hand-edits installed `.pi/agents/*.md` artifacts, contrary to the hard template-only rule; those edits are clobbered on rescaffold.

3. **blocker — Files Touched / `template/pi/agents/coordinator.md` (“Foreground vs background” and “Keep the agent IDs”):** The plan omits the coordinator entirely, leaving its stale instruction to pass `run_in_background: true` and adding no instruction to record the returned ID immediately.

4. **major — Design Decision 1 and Risks / agent `run_in_background` precedence:** The claimed per-call foreground escape hatch is false: frontmatter takes precedence, so a template set to `true` cannot be overridden with `run_in_background: false`.

5. **major — Design Decision 2 / resume path:** The plan says resumes become background and return an ID, but resumes return their result inline before the background branch and are unaffected by this frontmatter.

6. **major — Design Decision 1, Files Touched, and Verification / `template/pi/agents/`:** Every proposed source path uses nonexistent `template/agents/`; the repository’s agent templates are under `template/pi/agents/`, so the stated edits and grep command cannot operate on the real files.

7. **major — Files Touched and Verification / `install.sh`, `build/`, `manifest.txt`, `checksums.txt`:** Although `./install.sh` regenerates all three distribution surfaces, the plan neither includes them in the committed file set nor verifies that generated output, manifest, and checksums are committed together and current.

8. **major — Verification / fresh launch and resume behavior:** The plan provides no runtime check that a fresh specialist launch immediately returns an agent ID or that a resume still returns inline, both explicit acceptance requirements.

9. **minor — Verification / `template/pi/agents/*.md` frontmatter:** A count-only grep would not prove one frontmatter addition in each required template or prove absence from the coordinator, verifiers, scoper/fixer, and support scouts; as written, `grep -c` also reports per-file counts rather than a single total of twelve.
