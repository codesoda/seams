REQUEST_CHANGES — The plan targets the wrong agents and paths, relies on runtime behavior opposite to the authoritative contract, and omits required coordinator, build, and verification work.

1. **blocker — Design Decision 1 / Files Touched; `template/pi/agents/*.md`:** `template/agents/` does not exist, and the real directory contains 17 non-coordinator templates rather than twelve. CH-032 permits `run_in_background: true` on exactly the eight named resume-loop specialists, while the proposed wildcard scope explicitly includes forbidden single-shot agents.

2. **blocker — Design Decision 3 / Files Touched; `.pi/agents/*.md`:** The rollout requires hand-editing installed `.pi/agents/**` artifacts. That is expressly forbidden because those generated files are clobbered on rescaffold; source changes must be confined to templates before regeneration.

3. **blocker — Design Decision 1 and Risks:** The claimed per-call `run_in_background: false` escape hatch is false: agent frontmatter takes precedence over the tool parameter. Applying the setting to verifiers or support scouts therefore changes their calls to background with no per-call foreground override.

4. **blocker — Design Decision 2:** The claimed resume behavior is the inverse of the verified runtime contract. Resume returns its result inline before the background branch, so designing one immediate-agent-ID path for fresh launches and resumes would mishandle every resume.

5. **blocker — opening “front matter”; `template/shared/front-matter.md`:** The file begins with a heading and puts YAML in a fenced code block instead of a line-1 `---` frontmatter block. `seams matter` and ledger routing therefore cannot recognize it as a seam plan, and required identity fields such as `artifact`, `title`, `tier_rationale`, `branch`, and `plan_doc` are absent.

6. **major — Files Touched / `template/pi/agents/coordinator.md` (“Foreground vs background”):** The coordinator is omitted even though its current launch instructions still say to pass `run_in_background: true` for concurrency. The plan also adds no instruction to record the returned agent ID immediately after a fresh launch, so it does not address the stated lost-ID failure mode.

7. **major — Files Touched and Verification; `install.sh`, `manifest.txt`, `checksums.txt`:** The plan mentions `./install.sh` only as regenerating `build/` and does not include the generated `build/pi/agents/**`, `manifest.txt`, or `checksums.txt` in the committed artifact set. Local `install.sh` regenerates all three surfaces, and CH-032 requires them committed together.

8. **major — Verification:** `grep -c 'run_in_background: true' template/agents/*.md` targets a nonexistent path and, with a glob, reports a count per file rather than one total of twelve. It also cannot prove the required exact-eight allowlist or absence from the coordinator, verifiers, and support scouts.

9. **major — Verification:** No runtime check demonstrates that a fresh specialist launch returns an agent ID immediately or that resuming that agent still returns inline. `./install.sh` only exercises artifact generation and cannot establish either pi-subagents behavior.

10. **major — body structure; `template/shared/seam-plan-format.md`:** This Tier 3 plan omits the required Human Summary, Seam Boundary, Tier Rationale and Gates, Proposed Code Changes, Production Deploy Safety, and Test Plan. In particular, there is no Tier 3 human review surface or statement of the plan and report `/discuss` gates.

11. **major — frontmatter `merge_strategy` and `depends_on`:** `depends_on: ["0003"]` declares CH-031 as a prerequisite, while `merge_strategy: 'Independent to main'` permits this seam to branch and merge directly from main independently. The plan does not require seam 0003 to be committed first or define dependency-safe merge ordering.
