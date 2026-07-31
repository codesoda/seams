REQUEST_CHANGES — The plan violates the exact target set, reverses both dispatch contracts, mandates forbidden edits, and omits required coordinator, generated-output, and runtime verification work.

1. **blocker — Design Decision 1 / Files Touched; `template/pi/agents/*.md`:** CH-032 requires frontmatter changes on exactly eight named resume-loop specialists, but the plan directs twelve/all specialist templates and expressly treats verifiers and support scouts as recipients. This would alter excluded roles and fail the exact-set contract.

2. **blocker — Design Decision 1 and Risks; pi-subagents frontmatter precedence:** The claimed per-call `run_in_background: false` override is false: agent frontmatter takes precedence, so a template set to `true` cannot be forced foreground per call. The plan's escape hatch does not exist.

3. **blocker — Design Decision 2; pi-subagents resume path:** Resumes return their result inline before background dispatch, contrary to the plan's claim that they return an agent ID immediately. Implementing one fresh-launch/resume code path would violate the required resume behavior.

4. **blocker — Design Decision 3 / Files Touched; `template/pi/agents/coordinator.md` Hard Rules:** The plan mandates direct `.pi/agents/*.md` rollout edits even though those installed artifacts must never be hand-edited and are clobbered on rescaffold. It therefore violates an explicit hard rule rather than producing a durable rollout.

5. **major — Design Decision 1 / Files Touched / Verification; `template/pi/agents/`:** `template/agents/` does not exist; the repository's agent sources are under `template/pi/agents/`. The proposed edits and grep therefore do not address the real templates.

6. **major — Files Touched; `template/pi/agents/coordinator.md` “How You Drive Subagents”:** The plan omits the required coordinator prompt edit, leaving lines 85–89's stale instruction to pass `run_in_background: true` and lines 111–115 without an instruction to record a fresh launch's returned agent ID immediately. Frontmatter changes alone cannot satisfy the coordinator acceptance criteria.

7. **major — Files Touched / Verification; `install.sh` lines 88–103, `manifest.txt`, `checksums.txt`:** The plan neither lists nor requires committing regenerated `build/`, `manifest.txt`, and `checksums.txt` together; saying only that `./install.sh` regenerates `build/` is insufficient. The installer explicitly regenerates the manifest and checksums after building, and both source and built agent files are shipped entries.

8. **major — Verification; fresh-launch and resume acceptance:** No verification demonstrates that a fresh targeted specialist launch returns an agent ID immediately or that a resume still returns inline. The only resume assertion expects the opposite behavior.

9. **major — Verification; `grep -c 'run_in_background: true' template/agents/*.md`:** Besides targeting a nonexistent path, `grep -c` over multiple files reports one count per file rather than an aggregate `12`, and the expected count is contractually wrong. It also provides no negative check proving coordinator, verifiers, and support scouts remain unset.
