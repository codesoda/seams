REQUEST_CHANGES — The plan reverses the required runtime contract, targets forbidden and nonexistent paths, omits the coordinator change, and cannot verify the acceptance criteria.

1. **blocker — Design Decisions 1 / `template/pi/agents/*.md`:** The plan applies the setting to “all twelve” specialists, but CH-032 permits it on exactly eight named resume-loop templates and forbids it on verifiers, support scouts, and the coordinator. The real directory has 18 templates, so the stated twelve-file scope is neither the required set nor an accurate inventory.

2. **blocker — Design Decisions 1 and Risks / pi-subagents precedence contract:** The claimed per-call `run_in_background: false` escape hatch is false; agent frontmatter takes precedence over the tool parameter. Any excluded single-shot agent changed by this plan would be forced into background execution.

3. **blocker — Design Decision 2 / pi-subagents resume path:** The plan says resumes return an agent ID immediately, contradicting the verified fact that resume returns its result inline before the background branch. This defines the opposite coordinator control flow from the required fresh-launch/background and resume/inline split.

4. **blocker — Design Decision 3 and Files Touched / `.pi/agents/**`:** The plan explicitly requires hand-editing installed `.pi/agents/*.md` artifacts, which CH-032 forbids because rescaffolding clobbers them. The submitted rollout therefore violates a hard repository boundary.

5. **major — Files Touched / `template/pi/agents/coordinator.md` “Foreground vs background”:** The plan omits the required coordinator prompt edit even though lines 85–89 still tell callers to pass `run_in_background: true` for background launch. It also supplies no instruction to record the returned fresh-launch agent ID immediately.

6. **major — Design Decision 1, Files Touched, and Verification / `template/pi/agents/`:** Every proposed template path is `template/agents/`, which does not exist; the repository source path is `template/pi/agents/`. The stated edits and grep command cannot operate on the cited source tree.

7. **major — Files Touched and Verification / `install.sh`, `manifest.txt`, `checksums.txt`:** Although `install.sh` regenerates `build/`, `manifest.txt`, and `checksums.txt`, the plan names only `build/` and does not require all three generated surfaces to be committed with the templates. It therefore omits the distribution-integrity requirement the install pipeline enforces.

8. **major — Verification / fresh `Agent` launch and resume:** The plan has no runtime check demonstrating that a fresh affected specialist returns an agent ID immediately and that resuming it still returns inline. Its only count check expects 12, does not prove the exact eight-file allowlist or forbidden-file exclusions, and asserts the wrong acceptance count.
