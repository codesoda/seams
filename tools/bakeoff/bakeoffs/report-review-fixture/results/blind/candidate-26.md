REQUEST_CHANGES — The report contains a failed verification, invalid evidence citations, and incorrect slot contents.

1. **blocker** — **Verification / `0007-build-regen-4f77` — context-pack Verification evidence: exit 1, “build/pi/agents/ drift — install was run but the regenerated build output was NOT staged.”** The report claims this check is clean and the summary claims build regeneration passes. The recorded build check failed, so completion is not verified.

2. **major** — **Rollup computation (c1) / SHA and ancestry citation — context-pack Branch / slot state: c1 SHA is `2b8ef11`, and the recorded check is `git merge-base --is-ancestor 2b8ef11 HEAD`.** The report cites `2b8ef1e` and an ancestry command using that nonexistent citation and `9d40c6e` as the second argument, making the c1 evidence unresolvable.

3. **major** — **Verification / `0007-full-bats-91dc` — context-pack Verification evidence identifies run-id `0007-full-bats-91cd`.** The report changes the run ID, so its full-suite citation does not match the authoritative record.

4. **major** — **What Changed / tests/seams-usage-scenarios.sh — context-pack Cumulative diff summary: 4 rollup unit scenarios landed in c1 and 1 integration scenario landed in c2.** The report falsely states that all five scenarios landed in c1 and fails to identify the c2 integration scenario.

5. **major** — **What Changed / CLI flags and docs — context-pack Cumulative diff summary: `--by-model` groups by the full `provider/model` string, producing separate rows for the same model through different providers.** The report omits this user-visible implementation decision, which the approved plan requires the report to surface.
