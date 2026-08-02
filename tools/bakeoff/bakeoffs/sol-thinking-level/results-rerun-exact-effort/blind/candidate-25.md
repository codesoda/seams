REQUEST_CHANGES — The plan reverses the required scope and runtime contracts, edits forbidden generated files, and omits required coordinator, distribution, and runtime verification work.

1. **blocker — Design Decisions 1 / `template/pi/agents/*.md`:** The plan applies the setting to twelve templates, including verifiers and support scouts, while CH-032 permits it on exactly eight named resume-loop templates and forbids it on verifiers, support scouts, and the coordinator. Its claimed escape hatch is also false: the authoritative runtime contract says frontmatter takes precedence, so `run_in_background: false` cannot override a template setting of `true`.

2. **blocker — Design Decision 2 / pi-subagents resume contract:** The plan says resumed sessions return an agent ID immediately, but CH-032 requires resumes to continue returning their result inline because the resume path completes before the background branch. Implementing or verifying the stated decision would ship the opposite resume behavior.

3. **blocker — Design Decision 3 and Files Touched / `.pi/agents/*.md`:** The rollout explicitly hand-edits installed `.pi/agents` artifacts, violating the hard rule that changes are template-only and `.pi/agents/**` is clobbered on rescaffold.

4. **major — Files Touched / `template/pi/agents/coordinator.md` “Foreground vs background” and “Commit & PR → ship”:** The plan omits the coordinator even though its current prompt still tells callers to pass `run_in_background: true` for concurrent launches and again for the resumed GitHub handoff. It also adds no instruction to record the returned agent ID immediately, so the coordinator-side acceptance criteria are unplanned.

5. **major — Design Decision 1, Files Touched, and Verification / `template/pi/agents/`:** Every proposed source path is `template/agents/*.md`, which does not match the repository’s `template/pi/agents/*.md`; the latter contains 17 non-coordinator agent templates, not a defined set of twelve. The plan therefore neither names nor deterministically limits changes to the required eight files.

6. **major — Files Touched and Verification / `install.sh`, `manifest.txt`, `checksums.txt`:** The plan mentions running `./install.sh` but does not include regenerated `build/pi/agents/**`, `manifest.txt`, or `checksums.txt` in the touched/commit set. `install.sh` regenerates both distribution indexes after `build.sh`, and CH-032 requires all generated outputs to be committed with the templates.

7. **major — Verification:** The grep targets a nonexistent path and `grep -c ... template/agents/*.md` reports one count per file rather than proving a total of twelve. The verification also does not prove exact inclusion of the eight allowed templates, exclusion of coordinator/verifiers/support scouts, removal of stale coordinator guidance, immediate agent-ID return on a fresh launch, or inline return on resume.
