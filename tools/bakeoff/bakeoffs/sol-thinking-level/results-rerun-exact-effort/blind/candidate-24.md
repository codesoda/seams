REQUEST_CHANGES — The plan targets the wrong agent set, relies on inverted runtime semantics, violates the template-only rule, and omits required coordinator, distribution, and runtime verification work.

1. **blocker — Design Decisions 1 / `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`:** The plan applies the setting to twelve agents instead of exactly these eight. The twelve top-level specialist files also include `seam-verifier.md`, `seam-e2e-verifier.md`, `seam-scoper.md`, and `seam-fixer.md`, so the stated uniform change necessarily violates the allowlist and the explicit verifier exclusion.

2. **blocker — Design Decisions 1–2 and Risks / `run_in_background` runtime contract:** Both runtime claims are reversed: frontmatter takes precedence over the per-call parameter, and the resume path returns inline before background dispatch. The proposed foreground “escape hatch” cannot work, and changing coordinator resume handling to expect an immediate agent ID would break the required inline resume contract.

3. **blocker — Design Decision 3 and Files Touched / `template/pi/agents/coordinator.md` Hard Rules:** Direct rollout edits to `.pi/agents/*.md` violate the explicit prohibition on hand-editing installed artifacts and will be clobbered by rescaffolding. This is also an acceptance-criteria violation, not a low-risk rollout detail.

4. **major — Files Touched and Verification / repository path `template/pi/agents/`:** `template/agents/` does not exist; every source agent named by this change lives under `template/pi/agents/`. As written, both the implementation glob and the grep command target no files.

5. **major — Files Touched / `template/pi/agents/coordinator.md`, “Foreground vs background” and agent-ID guidance:** The plan omits the required coordinator edit even though the current prompt still tells callers to pass `run_in_background: true` for concurrent launches and only says to keep returned IDs later. It neither removes the stale per-call launch guidance nor instructs the coordinator to record a fresh launch’s returned ID immediately.

6. **major — Files Touched and Verification / `install.sh`, `manifest.txt`, and `checksums.txt`:** The plan does not include generated `build/pi/agents/**`, `manifest.txt`, or `checksums.txt` in the committed surface. `install.sh` runs `build.sh`, regenerates the manifest, and regenerates checksums, so merely saying it regenerates `build/` does not establish the required synchronized distribution commit.

7. **major — Verification / fresh-launch and resume behavior:** No runtime check demonstrates that a fresh launch returns an agent ID immediately or that a resume still returns its result inline. The proposed grep instead asserts the wrong count, does not prove the exact eight-file allowlist or exclusions, and cannot detect an accidental coordinator, verifier, or support-scout addition.
