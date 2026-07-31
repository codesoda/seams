REQUEST_CHANGES — The plan targets the wrong files and agents, asserts the opposite of the authoritative runtime behavior, and omits required coordinator, build, and runtime verification work.

1. **blocker — Design Decision 1 and Files Touched; `template/pi/agents/*.md`**: `template/agents/` does not exist, and the real directory contains 18 templates rather than the claimed wildcard set of twelve. Applying the change to all twelve top-level specialists would include `seam-e2e-verifier`, `seam-verifier`, `seam-fixer`, and `seam-scoper` instead of limiting it to the required eight resume-loop templates.

2. **blocker — Design Decision 3 and Files Touched; `.pi/agents/*.md`**: The plan explicitly requires hand-editing installed `.pi/agents` artifacts in scaffolded repositories. That violates the templates-only hard rule, and those rollout edits are clobbered on rescaffold.

3. **major — Design Decision 1 and Risks; `run_in_background` runtime contract**: The claimed per-call `run_in_background: false` escape hatch does not exist because agent frontmatter takes precedence over the tool parameter. Adding the field to verifiers would therefore force their fresh launches into the background rather than leave them unaffected.

4. **major — Design Decision 2; resume runtime contract**: The plan says resumed sessions return an agent ID immediately. Resumes return their result inline before the background branch, so this design would make the coordinator expect the wrong return shape.

5. **major — Files Touched; `template/pi/agents/coordinator.md` “Foreground vs background” and agent-ID guidance**: The coordinator template is absent from the change surface even though lines 85–89 still tell callers to pass `run_in_background: true` for concurrent launches. The plan also does not add the required instruction to record each returned fresh-launch agent ID immediately.

6. **major — Files Touched and Verification; `install.sh`, `build/`, `manifest.txt`, `checksums.txt`**: The plan mentions running `./install.sh` but does not require the regenerated `build/`, `manifest.txt`, and `checksums.txt` outputs to be reviewed and committed together. `install.sh` runs `build.sh`, regenerates the manifest, and regenerates checksums, so omitting those tracked outputs violates the distribution contract.

7. **major — Verification; `grep -c 'run_in_background: true' template/agents/*.md`**: This command targets a nonexistent directory and, with a corrected glob, reports one count per file rather than a single total of 12. Its expected count also encodes the wrong contract: verification must prove exactly the named eight templates contain the field and every coordinator, verifier, scoper/fixer, and support template does not.

8. **major — Verification; fresh launch and resume behavior**: No runtime check launches a fresh affected specialist and confirms an agent ID is returned immediately, and no check resumes that agent and confirms the result returns inline. The grep and build checks cannot verify either required behavior.
