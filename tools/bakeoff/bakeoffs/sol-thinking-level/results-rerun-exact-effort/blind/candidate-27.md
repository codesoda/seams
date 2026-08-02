REQUEST_CHANGES — The plan contradicts the required target set and runtime semantics, proposes forbidden installed-artifact edits, and omits required coordinator, build-output, and runtime-verification work.

1. **blocker — Design Decision 1 and Files Touched; `template/pi/agents/{seam-verifier,seam-e2e-verifier,seam-scoper,seam-fixer}.md`:** Applying the setting to all twelve top-level specialists violates the exact eight-template scope by including four non-resume-loop agents, including both prohibited verifiers. The claimed `run_in_background: false` escape hatch is false because agent frontmatter takes precedence over the per-call parameter.

2. **blocker — Design Decision 2:** The plan says resumes return an agent ID immediately, but the authoritative runtime contract says the resume path returns its result inline before background dispatch. This would make the coordinator implement the opposite resume behavior from CH-032.

3. **blocker — Design Decision 3 and Files Touched (`.pi/agents/*.md`):** Hand-editing installed `.pi/agents/**` artifacts is expressly forbidden because rescaffolding clobbers them. CH-032 requires template-only source edits followed by regeneration.

4. **blocker — Files Touched and Verification; `template/pi/agents/`:** Every source path is written as `template/agents/`, which does not exist; the repository's agent sources are under `template/pi/agents/`. As written, neither the edits nor the grep verification target the real templates.

5. **blocker — Files Touched; `template/pi/agents/coordinator.md`, “Foreground vs background”:** The plan omits the required coordinator prompt edit even though that section still tells callers to pass `run_in_background: true` for immediate agent-ID returns. It also does not add the required instruction to record each returned agent ID immediately.

6. **major — Files Touched and Verification; `install.sh`, `manifest.txt`, `checksums.txt`:** The plan lists no regenerated `build/pi/agents/**`, `manifest.txt`, or `checksums.txt` outputs and does not require committing them together. `install.sh` runs `build.sh`, regenerates the manifest, and regenerates checksums, so “regenerates `build/` cleanly” does not cover the required shipped-artifact contract.

7. **major — Verification:** No check demonstrates the required runtime behavior that a fresh target-specialist launch returns an agent ID immediately while a resume remains inline. These are explicit acceptance conditions, not inferable from a frontmatter grep.

8. **major — Verification:** `grep -c 'run_in_background: true' template/agents/*.md` fails against a nonexistent directory and, with the correct multi-file glob, reports per-file counts rather than a scalar total of 12. It also cannot prove that exactly the eight named templates contain the key or that coordinator, verifiers, scoper, fixer, and support scouts omit it.

9. **major — Plan document front matter and body; `template/shared/seam-plan-format.md`:** The document starts with a heading and fenced YAML instead of required parseable front matter, omits required identity fields, and lacks the mandatory Human Summary, Discovery Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Test Plan, and Identified Risks sections. In particular, this Tier 3 plan provides no human review surface or statement of its two required human gates.
