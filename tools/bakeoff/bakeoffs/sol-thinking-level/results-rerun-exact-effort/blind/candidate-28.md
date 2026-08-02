REQUEST_CHANGES — The plan targets the wrong files and roles, contradicts both runtime contracts, proposes forbidden rollout edits, and omits required coordinator, build-artifact, and runtime verification work.

1. **blocker — Design Decision 3 / Files Touched; `.pi/agents/*.md` and `template/pi/agents/coordinator.md` Hard Rules:** The plan explicitly requires hand-editing installed `.pi/agents/*.md` files, which CH-032 forbids and the coordinator prompt identifies as generated state that must not be hand-edited. Those edits are clobbered on rescaffold, so this is not a valid rollout path.

2. **blocker — Design Decision 1 / Verification; `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`:** CH-032 requires exactly these eight templates, but the plan specifies all twelve top-level specialist templates and expects twelve additions. In the real directory that scope also reaches `seam-verifier.md`, `seam-e2e-verifier.md`, `seam-fixer.md`, and `seam-scoper.md`, including verifiers that are explicitly excluded.

3. **blocker — Files Touched / Verification; `template/pi/agents/`:** Both planned paths use nonexistent `template/agents/*.md`; the repository's templates are under `template/pi/agents/`. The stated edit surface and grep command therefore cannot execute against the required files.

4. **blocker — Goal / Files Touched; `template/pi/agents/coordinator.md`, “Foreground vs background”:** The plan omits the required coordinator prompt edit even though that prompt currently says to pass `run_in_background: true` for concurrent launches. It also omits the required instruction to record a fresh launch's returned agent ID immediately, so the stated lost-ID goal has no coordinator-side contract.

5. **major — Design Decision 1 / Risks; pi-subagents frontmatter precedence:** The claimed per-call `run_in_background: false` escape hatch is false: agent frontmatter takes precedence over the call parameter. Applying the setting to single-shot roles would force them into the background rather than leave them unaffected.

6. **major — Design Decision 2; pi-subagents resume path:** The claim that resumes return an agent ID immediately is the opposite of the verified runtime behavior. Resume returns its result inline before the background branch, so the proposed single fresh/resume handling path is invalid.

7. **major — Files Touched / Verification; `install.sh`, `manifest.txt`, and `checksums.txt`:** The plan mentions running `./install.sh` but does not include the regenerated `build/pi/agents/**`, `manifest.txt`, or `checksums.txt` in the committed file set. `install.sh` rebuilds the shipped agents and regenerates both indexes, and CH-032 requires those outputs to be committed together.

8. **major — Verification; `template/pi/agents/*.md`:** The grep check asserts the wrong total and, with multiple files, `grep -c` emits one count per file rather than one aggregate count. It does not prove that all eight required templates contain the field or that the coordinator, verifiers, support scouts, fixer, and scoper do not.

9. **major — Verification; fresh-launch and resume behavior:** No runtime check demonstrates that a fresh specialist launch returns an agent ID immediately or that resuming that specialist still returns inline. Both observations are explicit acceptance requirements and cannot be established by grep or a clean rebuild.
