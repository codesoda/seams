REQUEST_CHANGES — The report falsely passes a failed required gate and misstates evidence, slot contents, ancestry, and a required implementation decision.

1. **blocker** — **Anchor:** Human Summary “build regeneration check ... pass,” Verification `0007-build-regen-4f77` “clean,” and Deferred Cleanup “None”; context pack lines 53–54. The exact build run exited 1 because regenerated `build/pi/agents/` output was not staged, so the required c2 gate remains failed.

2. **major** — **Anchor:** Verification run `0007-full-bats-91dc`; context pack lines 50–54. The only full-suite evidence is `0007-full-bats-91cd`; the cited run ID does not exist in the complete evidence table.

3. **major** — **Anchor:** What Changed, `tests/seams-usage-scenarios.sh` “5 rollup unit scenarios; all five ... c1”; context pack lines 9–12 and 44–45. The actual split is four rollup unit scenarios in c1 and one integration scenario in staged c2, so the report misrepresents both test type and commit-slot ownership.

4. **major** — **Anchor:** What Changed, c1 SHA and ancestry command; context pack lines 22–25. The recorded c1 SHA is `2b8ef11`, not `2b8ef1e`, and the valid check places c1 before HEAD (`git merge-base --is-ancestor 2b8ef11 HEAD`); the report cites different bytes and reverses the ancestry direction.

5. **major** — **Anchor:** Human Summary and What Changed descriptions of `--by-model`; context pack lines 39–43. The report omits the required decision that model rollups group by the full `provider/model` string, keeping the same model from different providers in separate rows.
