REQUEST_CHANGES — The plan contradicts the required specialist scope and runtime semantics, edits forbidden artifacts, and omits required coordinator, generated-output, and behavioral verification work.

1. **blocker — Design Decision 1 / `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`:** Adding the setting to all twelve specialists violates the requirement that exactly these eight resume-loop templates receive it; verifiers and every other template must remain unchanged. The claimed `run_in_background: false` escape hatch is also false because agent frontmatter takes precedence over the per-call parameter.

2. **blocker — Design Decision 2 / verified resume path:** The plan says resumes will return an agent ID immediately, but the authoritative runtime contract says resumes return their result inline before the background branch. This would make the coordinator handle resumes through the wrong control path.

3. **blocker — Design Decision 3 and Files Touched / `.pi/agents/**`:** The proposed rollout hand-edits installed `.pi/agents/*.md` artifacts, directly violating the hard rule that these rescaffold-clobbered files are never edited. Required changes are template-only.

4. **blocker — Design Decision 1, Files Touched, and Verification / `template/pi/agents/`:** Every proposed template path is `template/agents/`, but the repository's agent sources are under `template/pi/agents/`; `template/agents/` does not exist. The wildcard file list also fails to identify the exact eight required templates, so the submitted change surface is not executable or auditable.

5. **blocker — Files Touched / `template/pi/agents/coordinator.md`, “How You Drive Subagents” §2:** The coordinator is absent even though its current text still says to pass `run_in_background: true` for concurrent launches and does not require recording each returned fresh-launch agent ID immediately. Both coordinator instruction updates are explicit acceptance requirements.

6. **blocker — Files Touched and Verification / `install.sh`, `build/pi/agents/**`, `manifest.txt`, `checksums.txt`:** The plan mentions running `./install.sh` but omits the regenerated `build/` output, `manifest.txt`, and `checksums.txt` from the committed file set. Local `install.sh` runs `build.sh`, regenerates the manifest, and regenerates checksums, and acceptance requires all three outputs committed with the templates.

7. **blocker — Verification:** No check demonstrates that only the eight allowed templates contain the key, that excluded verifiers/support scouts/coordinator do not, that a fresh specialist launch returns an agent ID immediately, or that resume remains inline. These are required behavioral and scope assertions, not implementation details.

8. **major — Verification / `grep -c 'run_in_background: true' template/agents/*.md`:** The command targets a nonexistent directory and `grep -c` over a glob reports one count per file rather than a single aggregate value of 12. It therefore cannot produce the claimed result or validate exact placement.
