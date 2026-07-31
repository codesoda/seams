REQUEST_CHANGES — The plan violates the required role and runtime contracts and omits the coordinator, generated-artifact, and runtime-verification work.

1. **blocker — Design Decision 1; `template/pi/agents/*.md`:** CH-032 requires frontmatter on exactly eight named resume-loop templates, but the plan explicitly includes verifiers and support scouts and does not identify the permitted eight; the repository has 17 non-coordinator agent templates, not a twelve-file specialist set. Its claimed per-call `run_in_background: false` escape hatch is also false because frontmatter takes precedence, so every included single-shot role would be forced into background execution.

2. **blocker — Design Decision 3 and Files Touched; `.pi/agents/*.md`:** The rollout requires direct edits to installed `.pi/agents/**` artifacts, which CH-032 expressly forbids because rescaffolding clobbers them. This makes a prohibited operation part of the submitted implementation contract.

3. **major — Design Decision 2; pi-subagents resume path:** The plan says resumes will return an agent ID immediately, contradicting the verified runtime fact that resume returns its result inline before background handling. It therefore specifies the wrong coordinator control flow and fails the required unchanged-resume behavior.

4. **major — Design Decision 1, Files Touched, and Verification; `template/pi/agents/`:** Every source path and the grep command use nonexistent `template/agents/`; the actual templates are under `template/pi/agents/`. As written, neither the additions nor the stated static verification target repository files.

5. **major — Files Touched; `template/pi/agents/coordinator.md` “Foreground vs background”:** The plan omits the coordinator even though its current launch instructions say to pass `run_in_background: true` for immediate-ID launches and only later say to keep returned IDs. CH-032 requires that stale guidance to be updated and that the returned agent ID be recorded immediately.

6. **major — Files Touched and Verification; `install.sh`, `build/`, `manifest.txt`, `checksums.txt`:** The plan mentions running `./install.sh` but does not include the generated `build/pi/agents/**`, `manifest.txt`, or `checksums.txt` in the committed change set. `install.sh` invokes `build.sh`, regenerates the manifest, and regenerates checksums, so “regenerates `build/` cleanly” does not enforce the required shipped-artifact commit discipline.

7. **major — Verification:** The proposed count neither proves that exactly the eight allowed templates contain the setting nor proves its absence from the coordinator, verifiers, and support scouts. It also omits both required runtime demonstrations: a fresh specialist launch returning an agent ID immediately and a resume returning inline.
