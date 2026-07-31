REQUEST_CHANGES — The plan targets the wrong files and behavior, omits required coordinator and artifact updates, and cannot verify the runtime contract.

1. **blocker** — **Design Decisions 1 / Files Touched** (`template/agents/*.md`; actual directory `template/pi/agents/`): the plan specifies a nonexistent source path and adds the setting to twelve templates, while CH-032 requires exactly eight named resume-loop specialists. This would miss the intended files and violate the explicit exclusions for verifiers, support scouts, and the coordinator.

2. **blocker** — **Design Decision 1** (`template/pi/agents/` front matter and pi-subagents precedence): the claim that a per-call `run_in_background: false` overrides front matter contradicts the supplied runtime fact that front matter takes precedence. The proposed uniform change would force background launches for excluded roles and provides no valid escape hatch.

3. **major** — **Design Decision 2** (resume behavior): the plan claims resumes return an agent ID immediately, but the authoritative runtime fact says the resume path returns its result inline before the background branch. This proposes an incorrect contract and does not preserve the required resume behavior.

4. **blocker** — **Design Decision 3 / Files Touched** (`.pi/agents/*.md`): editing installed `.pi/agents` artifacts is explicitly forbidden because rescaffolding clobbers them. The plan makes those edits part of rollout instead of limiting changes to templates.

5. **major** — **Files Touched / Verification** (`template/pi/agents/coordinator.md`): the plan omits the coordinator even though its current launch guidance says to pass `run_in_background: true` and the acceptance requires replacing that stale guidance and instructing immediate recording of the returned agent ID. The coordinator therefore remains inconsistent with the new front-matter contract.

6. **major** — **Verification** (`grep -c 'run_in_background: true' template/agents/*.md`): this command uses the nonexistent path and counts the wrong population. Even with the path corrected, a total count cannot demonstrate the exact eight positive files, the required negative exclusions, or the coordinator text update.

7. **major** — **Verification / Files Touched** (`build/`, `manifest.txt`, `checksums.txt`): the plan only says `./install.sh` regenerates `build/` cleanly and does not require checking or committing the generated build output, regenerated manifest, and regenerated checksums together. That omits the repository’s stated install discipline and can ship stale or unverifiable artifacts.

8. **major** — **Verification** (fresh `Agent` launch and resume path): no verification exercises a fresh specialist launch to show an agent ID is returned immediately, or a resume to show its result remains inline. The listed checks cannot establish either runtime acceptance criterion.
