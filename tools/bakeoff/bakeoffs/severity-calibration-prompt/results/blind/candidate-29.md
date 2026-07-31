REQUEST_CHANGES — The plan reverses the required role scope and runtime semantics, violates the template-only rule, and omits required coordinator, build, and verification work.

1. **blocker — Design Decision 1 and Files Touched / `template/pi/agents/*.md`:** The plan specifies twelve templates instead of exactly the eight named resume-loop roles. That count necessarily includes non-target roles such as verifiers, `seam-fixer`, or `seam-scoper`, violating the explicit allowlist and verifier exclusion.

2. **blocker — Design Decision 3 and Files Touched / `.pi/agents/*.md`:** The rollout explicitly hand-edits installed `.pi/agents` artifacts. Those files are forbidden implementation targets and are clobbered on rescaffold.

3. **blocker — Design Decision 1 and Risks / pi-subagents precedence contract:** The claimed per-call `run_in_background: false` escape hatch is false because agent frontmatter takes precedence over the tool parameter. Any extra role marked `true` would be forced into background operation on fresh launches.

4. **blocker — Design Decision 2 / pi-subagents resume contract:** The plan claims resumes return an agent ID immediately, but the authoritative runtime fact says the resume path returns its result inline before background dispatch. Designing one asynchronous code path for launches and resumes contradicts the required behavior.

5. **blocker — Document front matter / `template/shared/front-matter.md`:** The submitted YAML is a fenced block after a heading rather than front matter beginning on line 1; `seams matter --check` rejects it. The plan therefore cannot enter the repository's review and records workflow as submitted.

6. **major — Design Decision 1, Files Touched, and Verification / repository paths:** `template/agents/` does not exist; the source directory is `template/pi/agents/`. The implementation and grep command therefore target no files.

7. **major — Files Touched / `template/pi/agents/coordinator.md` “Foreground vs background” and ship instructions:** The coordinator is absent from the change surface, leaving both the stale per-call background guidance and the explicit background argument on the `seam-github` resume. The plan also adds no instruction to record a fresh launch's returned agent ID immediately.

8. **major — Files Touched and Verification / `install.sh`, `build/pi/agents/`, `manifest.txt`, `checksums.txt`:** The plan only says `./install.sh` regenerates `build/` and does not require the generated build, manifest, and checksums artifacts to be committed together. `install.sh` regenerates all three distribution surfaces, and omitting them breaks the required shipped-artifact discipline.

9. **major — Verification / fresh launch and resume behavior:** No verification demonstrates that a fresh target-specialist launch returns an agent ID immediately or that resuming the same specialist still returns inline. These are both explicit runtime acceptance requirements.

10. **major — Verification / `grep -c 'run_in_background: true' template/agents/*.md`:** Besides using a nonexistent path, `grep -c` over a glob reports a count per file rather than one aggregate count, and the expected value 12 encodes the wrong contract. It cannot prove that each named target has the field exactly once while every excluded template lacks it.

11. **major — Body structure / `template/shared/seam-plan-format.md`:** The plan omits required Tier 3 review surfaces including Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and the Identified Risks matrix. The abbreviated Goal/Files Touched/Verification sections do not supply the required gate, boundary, file-level contract, and risk evidence.
