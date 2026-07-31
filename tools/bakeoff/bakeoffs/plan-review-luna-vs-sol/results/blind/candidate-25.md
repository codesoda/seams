REQUEST_CHANGES — The plan contradicts the required file scope and runtime behavior, edits forbidden artifacts, and does not verify the acceptance contract.

1. **blocker — Design Decisions 1 / `template/pi/agents/`**: Adding the setting to all twelve top-level specialist templates violates the requirement that exactly the eight named resume-loop templates receive it. This would incorrectly include at least `seam-verifier.md` and `seam-e2e-verifier.md`, as well as non-required `seam-fixer.md` and `seam-scoper.md`.

2. **blocker — Design Decisions 1 and Risks / `run_in_background` frontmatter semantics**: The claimed per-call `run_in_background: false` escape hatch is false because agent frontmatter takes precedence over the call parameter. Applying the setting to a single-shot agent therefore changes its launch behavior and cannot be overridden as proposed.

3. **blocker — Design Decisions 2 / resume path**: The plan says resumes will return an agent ID immediately, but the authoritative runtime behavior is that resume returns its result inline before background dispatch. Implementing or testing the stated unified code path would violate the required resume contract.

4. **blocker — Design Decisions 3 and Files Touched / `.pi/agents/*.md`**: Direct rollout edits under `.pi/agents/**` violate the hard templates-only rule; those installed artifacts are generated and clobbered on rescaffold. The submitted scope explicitly requires the forbidden edits.

5. **major — Files Touched and Design Decisions / `template/pi/agents/coordinator.md:85-111`**: The plan does not include the coordinator prompt update, although its current foreground/background section still tells callers to pass `run_in_background: true` and its ID guidance does not require recording the returned ID immediately. Both changes are explicit acceptance requirements.

6. **major — Files Touched and Verification / `template/pi/agents/`**: Every proposed template path and the grep command use nonexistent `template/agents/`; the repository path is `template/pi/agents/`. The stated verification command cannot inspect the intended files.

7. **major — Files Touched and Verification / `install.sh`, `manifest.txt`, `checksums.txt`**: `install.sh` rebuilds `build/` and regenerates both distribution indexes, but the plan omits all three generated surfaces from its touched-file and commit scope. It therefore does not ensure the template changes, `build/`, `manifest.txt`, and `checksums.txt` are committed together.

8. **major — Verification / launch and membership contract**: Counting twelve matches the plan's wrong scope and cannot prove the exact eight inclusions or the required exclusions. The verification also omits the required runtime evidence that a fresh launch returns an agent ID immediately while a resume returns inline.
