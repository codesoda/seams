REQUEST_CHANGES — The plan contradicts the required agent cohort, runtime semantics, template-only rule, coordinator update, build discipline, and runtime verification.

1. **blocker — Design Decisions 1 (“Uniform application”); `template/pi/agents/{seam-scoper,seam-fixer,seam-verifier,seam-e2e-verifier}.md`:** The plan proposes twelve additions instead of exactly the eight named resume-loop templates, adding the setting to four extra templates and explicitly violating the verifier exclusion.

2. **blocker — Design Decisions 1 and Risks; `run_in_background` frontmatter contract:** The claimed per-call `run_in_background: false` escape hatch is false because agent frontmatter takes precedence over the tool parameter. This load-bearing assumption would make every mistakenly converted single-shot agent unavoidably backgrounded on fresh launch.

3. **blocker — Design Decisions 2 (“Resume behaviour”); resume-path runtime contract:** The plan says resumes return an agent ID immediately, but the authoritative runtime behavior is that resume returns inline before the background branch. It therefore changes the required resume contract rather than preserving and verifying it.

4. **blocker — Design Decisions 3 and Files Touched; `.pi/agents/*.md`:** Hand-editing installed `.pi/agents/**` artifacts is expressly forbidden and those edits are clobbered on rescaffold. The proposed rollout directly violates the templates-only acceptance boundary.

5. **blocker — Files Touched; `template/pi/agents/*.md`:** `template/agents/` does not exist, so the plan does not name the real source paths for `master-planner.md`, `master-plan-reviewer.md`, `seam-planner.md`, `seam-plan-reviewer.md`, `seam-implementer.md`, `seam-reporter.md`, `seam-report-reviewer.md`, and `seam-github.md`. An implementer following the submitted file list cannot make the required source edits.

6. **blocker — Files Touched and Goal; `template/pi/agents/coordinator.md` § “Foreground vs background”:** The coordinator is omitted even though its current prompt says fresh foreground calls block, instructs passing `run_in_background: true`, and only later says to keep returned IDs. Acceptance requires replacing that stale launch guidance and instructing immediate recording of the returned ID.

7. **blocker — Files Touched and Verification; `install.sh`, `manifest.txt`, `checksums.txt`:** The plan mentions only clean `build/` regeneration and does not require the generated `build/pi/agents/**`, regenerated `manifest.txt`, and regenerated `checksums.txt` to be committed together. `install.sh` runs `build.sh` and regenerates both manifest and checksums, so omitting these outputs violates the required shipping discipline.

8. **blocker — Verification; fresh-launch and resume runtime checks:** No verification launches a fresh affected specialist to demonstrate immediate agent-ID return, and no resume check demonstrates inline return. These are explicit behavioral acceptance checks, not inferable from a grep or a clean build.

9. **major — Verification; `grep -c 'run_in_background: true' template/agents/*.md`:** The command targets a nonexistent directory, expects the prohibited count of twelve, and prints per-file match counts rather than asserting an exact allowlist. It also has no negative check for the coordinator, verifiers, support scouts, scoper, or fixer, so it cannot detect over-application.
