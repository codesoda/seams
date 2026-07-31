REQUEST_CHANGES — The plan reverses core scope and runtime requirements, violates the template-only boundary, and lacks the required coordinator, build-output, and runtime-verification work.

1. **blocker — Design Decision 1 / `template/pi/agents/*.md`:** Applying the setting to “all twelve” specialists violates the exact-eight allowlist and would add it to excluded `seam-e2e-verifier.md` and `seam-verifier.md`. The claimed per-call escape hatch is false because frontmatter takes precedence over the tool parameter.

2. **blocker — Design Decision 2 / pi-subagents resume path:** The plan requires resumed sessions to return an agent ID immediately, but resumes return their result inline before the background branch. This changes the stated contract in the opposite direction from CH-032.

3. **blocker — Design Decision 3 and Files Touched / `template/pi/agents/coordinator.md` Hard Rules:** Hand-editing scaffolded `.pi/agents/*.md` is explicitly forbidden and those files are clobbered on rescaffold. CH-032 permits template changes only.

4. **major — Files Touched / `template/pi/agents/coordinator.md:85-111`:** The coordinator template is absent from the change set even though its per-call `run_in_background: true` guidance must be replaced and it must instruct immediate recording of the returned agent ID. The existing generic instruction to keep IDs does not impose immediate recording.

5. **major — Design Decision 1, Files Touched, and Verification / repository layout:** `template/agents/` does not exist; the source templates are under `template/pi/agents/`. The proposed edits and grep therefore target no implementation surface.

6. **major — Files Touched and Verification / `install.sh`, `manifest.txt`, `checksums.txt`:** The plan omits regenerated `build/pi/agents/*.md`, `manifest.txt`, and `checksums.txt` from the files committed with the template changes. `install.sh` rebuilds and regenerates those distribution artifacts, and CH-032 requires them committed together.

7. **major — Verification / CH-032 runtime acceptance:** No check launches a fresh affected specialist and demonstrates an immediate agent ID, and no check resumes that agent and demonstrates an inline result. The only stated runtime expectation for resume is incorrect.

8. **major — Verification grep / exact-eight and exclusion invariants:** Even with the path corrected, `grep -c ... template/pi/agents/*.md` emits one count per file rather than proving a total of eight. It neither checks the eight required filenames nor proves absence from the coordinator, verifiers, support scouts, `seam-fixer`, and `seam-scoper`.

9. **major — Document structure / `template/shared/seam-plan-template.md`:** The submitted YAML is fenced beneath an H1 instead of document-leading `---` front matter and lacks required static fields including `artifact`, `title`, `tier_rationale`, `branch`, and `plan_doc`. The body also omits the mandatory Human Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Production Deploy Safety, and Test Plan required for a reviewable Tier 3 seam.
