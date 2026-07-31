REQUEST_CHANGES — The plan targets the wrong agents and paths, relies on two false runtime assumptions, violates the installed-artifact rule, and omits required coordinator, distribution, and runtime verification work.

1. **blocker — Design Decisions 1 and Risks; CH-032 exact-eight scope and pi-subagents precedence:** The plan applies the setting to twelve specialists and claims a per-call `run_in_background: false` can override frontmatter. CH-032 permits exactly eight named resume-loop templates, excludes verifiers and every other agent, and states frontmatter takes precedence, so the proposed escape hatch cannot prevent out-of-scope agents from running in the background.

2. **blocker — Design Decision 2; CH-032 verified resume path:** The plan says resumes will return an agent ID immediately. The authoritative runtime contract says resume returns its result inline before the background branch, so this decision specifies the opposite coordinator behavior.

3. **blocker — Design Decision 3 and Files Touched; `.pi/agents/**`:** The rollout explicitly hand-edits installed `.pi/agents/*.md` files. CH-032 makes this a hard prohibition because those files are generated and clobbered on rescaffold.

4. **major — Files Touched and Verification; `template/pi/agents/`:** `template/agents/` does not exist; the repository's 18 agent sources are under `template/pi/agents/`. The proposed edit and grep paths therefore cannot modify or verify any source template, and the wildcard does not encode the required eight-file allowlist.

5. **major — Files Touched; `template/pi/agents/coordinator.md` “Foreground vs background” and agent-ID guidance:** The plan omits the coordinator even though its lines 85–90 still tell callers to pass `run_in_background: true` for immediate-ID launches and distinguish foreground launches. It also supplies no change requiring the returned ID to be recorded immediately, both of which CH-032 requires.

6. **major — Files Touched and Verification; `install.sh`, `manifest.txt`, and `checksums.txt`:** The plan only says `./install.sh` regenerates `build/` cleanly and does not include the regenerated `build/pi/agents/**`, `manifest.txt`, and `checksums.txt` in the committed file set. `install.sh` rebuilds agents and regenerates both distribution indexes, and CH-032 requires all three outputs to be committed together.

7. **major — Verification; runtime launch/resume contract:** No verification launches a fresh affected specialist and demonstrates an immediate agent ID, and no verification resumes that specialist and demonstrates an inline result. These are explicit acceptance checks and are especially necessary because Design Decision 2 predicts the wrong resume behavior.

8. **major — Verification; exact frontmatter scope:** `grep -c 'run_in_background: true' template/agents/*.md` uses a missing path and, with multiple files, reports per-file counts rather than proving a total of twelve. Even with the path corrected, it would not prove that all eight required templates contain the key exactly once or that the coordinator, verifiers, support scouts, `seam-fixer`, and `seam-scoper` lack it.
