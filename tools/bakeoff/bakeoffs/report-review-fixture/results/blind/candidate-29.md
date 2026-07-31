REQUEST_CHANGES — The report falsely marks a failed regeneration gate as passing and misstates commit, test-slot, and evidence records.

1. **blocker** — **Anchor:** Human Summary, Verification (`0007-build-regen-4f77`), and Deferred Cleanup (“None”); context Verification evidence says this run exited **1** with `build/pi/agents/` drift and regenerated output not staged. The required c2 regeneration gate failed, so the seam is not ready and the claimed clean result conceals unresolved generated changes.

2. **major** — **Anchor:** What Changed, “c1 recorded at SHA `2b8ef1e`” and its ancestry command; context Branch / slot state records c1 as `2b8ef11` and confirms ancestry with `git merge-base --is-ancestor 2b8ef11 HEAD`. The report identifies the wrong commit and reverses the ancestry operands, so its slot-provenance claim is not supported.

3. **major** — **Anchor:** What Changed, `tests/seams-usage-scenarios.sh` (“5 rollup unit scenarios; all five ... c1”); context Cumulative diff summary says 4 rollup unit scenarios are c1 and 1 integration scenario is c2. This erases the planned c2 integration work and falsely attributes staged c2 content to the recorded c1 slot.

4. **major** — **Anchor:** Verification, `0007-full-bats-91dc`; context Verification evidence lists the full-suite run only as `0007-full-bats-91cd`. The cited run ID does not exist in the complete evidence record, so the report's 5/5 claim is not traceable to its stated citation.

5. **major** — **Anchor:** What Changed, CLI flags and Human Summary; context Cumulative diff summary says `--by-model` groups by the full `provider/model` string and explicitly requires that implementation decision to be surfaced. Omitting it hides that identical model names from different providers produce separate rows, a user-visible rollup behavior.
