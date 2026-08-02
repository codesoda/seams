REQUEST_CHANGES — The plan contradicts the required agent scope, runtime semantics, source-of-truth rules, coordinator update, and verification contract.

1. **blocker — Design Decisions 1 / `template/pi/agents/{master-planner,master-plan-reviewer,seam-planner,seam-plan-reviewer,seam-implementer,seam-reporter,seam-report-reviewer,seam-github}.md`:** The plan applies the setting to twelve specialists instead of exactly the eight named resume-loop templates. This necessarily exceeds the accepted scope and conflicts with the explicit exclusion of verifiers and support scouts.

2. **blocker — Design Decision 1 and Risks / agent frontmatter `run_in_background`:** The claimed per-call `run_in_background: false` escape hatch is false because frontmatter takes precedence over the call parameter. Applying `true` to a single-shot agent would therefore force it into the background rather than leave it unaffected.

3. **blocker — Design Decision 2 / resume path:** The plan says resumes return an agent ID immediately, but the authoritative runtime behavior is that resume returns inline before the background branch. This changes the required coordinator control flow into the opposite contract.

4. **blocker — Design Decision 3 and Files Touched / `.pi/agents/*.md`:** Direct rollout edits to installed `.pi/agents/**` violate the hard no-hand-edit rule and will be clobbered on rescaffold. The plan therefore prescribes forbidden, non-durable changes.

5. **major — Design Decision 1, Files Touched, and Verification / `template/pi/agents/`:** Every implementation and grep path uses nonexistent `template/agents/` instead of the repository's `template/pi/agents/`. As written, the planned edits and verification cannot target the real templates.

6. **major — Files Touched / `template/pi/agents/coordinator.md` “Foreground vs background” and “Keep the agent IDs” instructions:** The plan omits the coordinator template even though it still instructs callers to pass `run_in_background: true` for concurrent launches and does not require immediate recording of the returned ID. The required launch-guidance update would not be delivered.

7. **major — Verification / `install.sh`, `manifest.txt`, and `checksums.txt`:** Running `./install.sh` is mentioned, but the plan does not require committing regenerated `build/`, `manifest.txt`, and `checksums.txt` together or verify that those outputs match the templates. This leaves the shipped and remotely verified artifacts outside the plan's contract.

8. **major — Verification / fresh launch and resume behavior:** The verification section contains no runtime check that a fresh specialist launch returns an agent ID immediately and that a resume still returns inline. Its grep also reports one count per globbed file rather than establishing that exactly the required eight—and no excluded templates—carry the setting.
