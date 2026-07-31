REQUEST_CHANGES — The report falsely marks a failed regeneration gate clean, misstates slot evidence and ancestry, and omits required behavior.

1. **blocker** — **Anchor:** `Human Summary`, `Verification`, and `Deferred Cleanup`; context `0007-build-regen-4f77 ... exit 1 ... build/pi/agents/ drift ... NOT staged`. The report claims this check passes and is clean, then declares no deferred cleanup, despite an unresolved generated-output gate failure.

2. **major** — **Anchor:** `What Changed` → `Rollup computation (c1, recorded)`; context `Slot record c1: SHA 2b8ef11`. The reported SHA `2b8ef1e` is not the recorded slot SHA, so the report does not identify the ledger-backed commit.

3. **major** — **Anchor:** `What Changed` → `Rollup computation (c1, recorded)`; context ``git merge-base --is-ancestor 2b8ef11 HEAD` returns 0`. The report reverses the ancestry operands and uses the wrong c1 SHA; its stated command cannot substantiate that c1 is an ancestor of HEAD.

4. **major** — **Anchor:** `Verification`; context run ID `0007-full-bats-91cd`. The cited run `0007-full-bats-91dc` does not exist in the complete evidence table, so the otherwise true 5/5 outcome has an unresolvable citation.

5. **major** — **Anchor:** `What Changed` → `CLI flags and docs`; context `4 rollup unit scenarios (c1) + 1 integration scenario (c2)`. The report calls all five scenarios rollup units landed in c1, concealing the integration scenario added in staged slot c2 and misrepresenting the approved slot split.

6. **major** — **Anchor:** `Human Summary` and `What Changed`; context ``--by-model` ... groups by the full `provider/model` string ... this is a decision the report must surface`. The report omits this required user-visible grouping decision, including that identical model names from different providers produce separate rows.
