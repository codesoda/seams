REQUEST_CHANGES — The plan targets the wrong agents and paths, relies on runtime behavior opposite to the authoritative contract, violates generated-artifact discipline, and omits the required coordinator and runtime verification work.

1. **blocker — Design Decision 1 and Verification; CH-032 target allowlist:** The plan specifies and verifies twelve additions, but CH-032 permits exactly master-planner, master-plan-reviewer, seam-planner, seam-plan-reviewer, seam-implementer, seam-reporter, seam-report-reviewer, and seam-github. Any twelve-template implementation necessarily changes four non-target roles and fails the exact-cardinality contract.

2. **blocker — Design Decision 1 and Risks; pi-subagents frontmatter precedence:** The claimed per-call `run_in_background: false` escape hatch does not exist because agent frontmatter takes precedence over the tool parameter. Extra agents given this frontmatter would be forced into background execution, so the stated safety rationale and “Low” risk assessment are false.

3. **blocker — Design Decision 2; pi-subagents resume path:** The plan says resumes return an agent ID immediately, while the verified resume path returns its result inline before background dispatch. The proposed unified coordinator code path would mishandle resume results and directly violates the required resume behavior.

4. **blocker — Design Decision 3 and Files Touched; `.pi/agents/**` hard rule:** The plan explicitly requires hand-editing installed `.pi/agents/*.md` artifacts in scaffolded repositories. Those generated files are forbidden edit targets and are clobbered on rescaffold, so this rollout violates the source-of-truth contract and is not durable.

5. **major — Design Decision 1, Files Touched, and Verification; `template/pi/agents/`:** Every source path is written as `template/agents/*.md`, but that directory does not exist; the real templates are under `template/pi/agents/`. As submitted, the edit surface is invalid and the grep command fails rather than checking the implementation.

6. **major — Files Touched; `template/pi/agents/coordinator.md`, “Foreground vs background”:** The plan contains no coordinator edit, leaving the current instruction to “Pass `run_in_background: true` to launch concurrently” stale and adding no instruction to record a fresh launch’s returned agent ID immediately. Both coordinator changes are explicit CH-032 acceptance requirements.

7. **major — Files Touched and Verification; `install.sh`, `build/pi/agents/**`, `manifest.txt`, and `checksums.txt`:** `install.sh` renders `build/` and regenerates the manifest and checksums, but the plan only says it regenerates `build/` cleanly and does not require the generated outputs plus `manifest.txt` and `checksums.txt` to be committed together. That omission can leave the shipped curl-install artifact or its integrity metadata out of sync with the templates.

8. **major — Verification:** The plan never demonstrates that a fresh target-specialist launch returns an agent ID immediately or that a resume still returns inline. Its static check also cannot prove the exact allowlist or exclusions, and even with the path corrected `grep -c ... template/pi/agents/*.md` emits one count per file rather than the asserted aggregate value `12`.
