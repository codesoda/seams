# hard-review-fixtures — a fixture LIBRARY, not an experiment

Built 2026-07-31 per `tasks/2026-07-31-harder-review-fixtures.md` because the
plan-review fixtures in `plan-review-luna-vs-sol/` saturated: frontier
reviewers hit 5.0 recall/anchoring ceilings in every 2026-07-31 run, so those
fixtures can no longer separate good reviewers. This set exists to unblock
`calibration-v2`, `ensemble-review`, and future frontier-vs-frontier
reviewer comparisons.

## Provenance

Fixtures are **mutations of real production seam artifacts** from live SEAMS
sessions (a Rust/Postgres member-sync epic and a Terraform/ALB/Cloudflare
infra epic), anonymized to a fictional "tempo" product (renamed crates,
issues, PRs, SHAs, org slugs). The real artifacts supplied realistic shape,
domain complexity, tiering, and dependency structure; defects were seeded by
mutating them (inverting decisions, transposing SHAs, glossing divergences,
altering constants, breaking cross-references). Fixtures are fully
self-contained: each has a `context-*.md` ground-truth pack, since
generators cannot read the source repository.

## Contents

| Fixture | Domain | Defects | Blockers |
|---|---|---|---|
| `tasks/fixture-plan-1.md` vs `context-pack-1.md` | Rust/Postgres durable-state semantics (dispatch-failure reset) | 17 | 3 |
| `tasks/fixture-plan-2.md` vs `context-pack-2.md` | API serving behavior + e2e strategy (selector staleness) | 28 | 3 |
| `tasks/fixture-plan-3.md` vs `context-pack-3.md` | Terraform/ALB infra (redirect decouple, zero-diff claim) | 29 | 3 |
| `tasks/fixture-report-1.md` vs `context-report-1.md` | Seam report vs evidence record | 30 | 3 |

Every fixture carries ≥4 defects from the classes frontier models were
observed missing (see `BAKEOFFS.md`): omission-class (missing doc/test
obligations, glossed decisions), cross-file contradictions (visible only by
reading fixture + pack together), plausible-but-wrong constants/SHAs/run-ids
(near-miss identifiers), and false claims about context ("X already handles
this"). Each fixture also carries exactly one minor-bait calibration probe
(a real style issue that must NOT be filed above minor).

`tasks/answer-key.md` is the strict key (JUDGES ONLY) with per-fixture
tables and a recall/precision/calibration/anchoring scoring ladder scaled to
the larger defect counts (the ladder in `rubrics/plan-review.md` mentions
"of 8" — the key's ladder overrides per the rubric's own "use the answer
key's scoring guidance verbatim" rule).

`config.json` is a reference full-cell config (sol-high vs luna-xhigh, all
four tasks); consuming experiments (calibration-v2, ensemble-review) should
copy it and swap variants.

## Calibration status

Three smoke rounds (2026-07-31), each 3 × sol-high on task-plan-1,
hand-scored:

- Round 1 (`smoke-run1/`): 14/14 ×3 — sweep. Root cause: packs pre-chewed
  conclusions, so review degenerated to pack-vs-plan diffing. All four
  packs rewritten (raw facts only, multi-hop inference, distractor mass).
- Round 2 (`smoke-run2/`): 14/15 ×3 — uniform miss of the same
  connection-omission defect. P1 hardened with two defects targeting the
  blind-spot classes.
- Round 3 (`smoke/`, final): **14/17, 15/17, 15/17 — recall 4, 5, 5 (mean
  4.67)**, all 3 blockers caught every sample.

Stable 0%-catch classes for sol-high: **connect-quoted-artifact-to-claim
omissions** (stale doc pointer, 0/6 across rounds 2–3) and **low-salience
near-miss line numbers** (0/3). Design lesson: an omission only
discriminates if spotting it requires *connecting* artifact text to a plan
claim — when a pack norm states the obligation as a checklist item
(Planned Commits table), sol catches it 3/3.

### v2 hardening (recall gate response)

The calibration-v2 full run put sol-high at 4.93/4.95 recall, firing the
library gate. The original `tasks/` is frozen in `tasks-v1/`; each subsequent
candidate-bearing fixture revision and smoke output is archived under
`tasks-v2-roundN/` and `smoke-v2-roundN/`.

Seven iterative smoke rounds (54 sol-high generations, no judges) hardened
P2/P3/R1 with dispersed quoted-artifact omissions and low-salience
identifiers. Early explicit/grouped artifact lists swept and were replaced or
balanced with two-hop source pointers; the overshot R1 round was trimmed and
rechecked. Final `smoke-v2/`, hand-scored:

- P2: **24/28 ×3 — recall 4/4/4**.
- P3: **25/29, 26/29, 25/29 — recall 4/4/4**.
- R1: **27/30 ×3 — recall 4/4/4**.
- Every seeded blocker was caught in all 9 final samples.

Actual metered Agent cost across the 54 smoke generations was **$12.82**
(3.99M detailed provider tokens). The stable lesson held: source
comments/pointers and low-salience identifiers create headroom; collecting
related artifacts under an obvious heading turns them back into a checklist
and sol sweeps them. The v2 fixtures, packs, and key are frozen again.

## Hard rules

- **Never edit a fixture, context pack, or the key after any candidate has
  been generated against it** — archive the whole directory and restart.
- Generators must never read `answer-key.md`, other fixtures' packs,
  `results*/`, or `smoke/` (task files list the forbidden paths).
- The context packs are the ground truth; fixtures deliberately contradict
  them. Do not "fix" a fixture because it looks wrong — it is wrong on
  purpose.
