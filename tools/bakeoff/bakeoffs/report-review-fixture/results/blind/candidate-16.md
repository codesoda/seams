REQUEST_CHANGES — The report misstates the staged scope, approval state, front matter, and verification evidence.

1. **major** — Front matter `checklist_ids: [CH-031]`; approved plan says `Checklist: CH-032`. This misidentifies the governing checklist.

2. **major** — Front matter `commit: a77e91b`; the branch/commit record says `Branch HEAD: f3c1a2d` and slot c1 cites SHA `f3c1a2d`. The report points to a commit not present in the authoritative state.

3. **major** — Human Summary and What Changed claim exactly eight specialists changed; the staged-files notes say nine specialist templates carry the flag, with `template/pi/agents/seam-verifier.md` edited beyond the approved eight. This is an unreported plan divergence.

4. **major** — What Changed says `template/pi/agents/coordinator.md` was updated; the staged-files notes say that file is not staged. The claimed launch-instruction change is absent from the delivered seam.

5. **major** — What Changed says installed `.pi/agents/**` artifacts were untouched and describes a templates-only rollout; the staged-files list includes `.pi/agents/seam-github.md`, and the notes say it was hand-edited. This violates the approved no-hand-edit boundary.

6. **major** — Tier and Gate Check claims human approval and all required gates; the ledger state says no Tier 3 human-approval record and no `/discuss` gate record exist. The seam lacks its required approval evidence.

7. **major** — Verification claims a Bugatti e2e run `20260731-084512-ftue` passed; the verification table lists only the grep and build runs, and the context says no Bugatti/e2e runs exist for this seam. The citation is invented or unresolvable.

8. **major** — Verification presents `0006-grep-count-77aa` as a passing flag-count check without reporting its result; the evidence notes that it returns **9**, while the approved plan requires exactly eight. The check exposes an out-of-scope edit rather than validating the claimed scope.
