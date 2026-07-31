REQUEST_CHANGES — The report marks a failed required verification gate as clean and misstates commit, evidence, scenario ownership, and rollup semantics.

1. **blocker** — **Anchor:** Human Summary and Verification (`0007-build-regen-4f77` claimed passing/clean), plus Deferred Cleanup (“None”); context-pack line 54 records exit 1 with unstaged `build/pi/agents/` drift. **Why it matters:** The required c2 regeneration gate failed, so the staged final slot is incomplete and cannot be approved.

2. **major** — **Anchor:** What Changed, `tests/seams-usage-scenarios.sh` (“5 rollup unit scenarios; all five ... c1”); context-pack lines 10–12 and 44–45 assign four rollup unit scenarios to c1 and one integration scenario to c2. **Why it matters:** The report falsely attributes staged c2 coverage to the recorded c1 slot and conceals the approved slot boundary.

3. **major** — **Anchor:** What Changed, c1 record and ancestry claim; context-pack lines 22–25 record c1 as `2b8ef11` and verify `2b8ef11` as an ancestor of HEAD `9d40c6e`. **Why it matters:** The report cites the wrong SHA (`2b8ef1e`) and reverses the ancestry check arguments, so its commit-identity and ancestry evidence are invalid.

4. **major** — **Anchor:** Verification, full-suite run `0007-full-bats-91dc`; context-pack line 53 lists the exact successful run as `0007-full-bats-91cd`. **Why it matters:** The cited run ID does not exist in the complete evidence record, leaving the report’s full-suite citation unresolvable.

5. **major** — **Anchor:** Human Summary and What Changed omit the `--by-model` grouping key; context-pack lines 39–43 require the report to surface that grouping uses the full `provider/model` string. **Why it matters:** The omission hides a user-visible decision under which identical model names from different providers produce separate rows.
