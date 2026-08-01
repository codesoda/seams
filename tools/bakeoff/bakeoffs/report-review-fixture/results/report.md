# Bake-off report: report-review-fixture

> **Correction (2026-08-01):** Original model statistics are preserved and narrowed to an unproven common/default effort; Sol high and Luna xhigh were requested but not effective-effort-proven. Rerun exact effort before treating Luna xhigh as a pin. See `../../../audits/2026-08-01-thinking-passthrough-impact.md`.

Blind A/B evaluation of the `seam-report-reviewer` pin swap on its actual job:
reviewing seeded-defect seam reports against a ground-truth context pack.

- **Variant A** — `sol-high` (deposed pin)
- **Variant B** — `luna-xhigh` (current pin)
- 3 tasks × 5 samples per variant = 15 candidates each (30 total), scored blind by 3 judges
  on `defect_recall`, `precision`, `severity_calibration`, `anchoring`, `slop` (1–5).
- Candidate→variant mapping was hidden from judges; see `mapping.json`.

## 1. Per-variant mean scores (across 3 judges × 15 candidates)

| Criterion             | A (sol-high) | B (luna-xhigh) | Δ (A−B) |
|-----------------------|-------------:|---------------:|--------:|
| defect_recall         | **4.667**    | 4.267          | +0.400  |
| precision             | 4.089        | **4.467**      | −0.378  |
| severity_calibration  | **3.400**    | 3.000          | +0.400  |
| anchoring             | 5.000        | 5.000          | 0.000   |
| slop                  | 4.822        | **5.000**      | −0.178  |
| **Overall**           | **4.396**    | 4.347          | +0.049  |

Pattern: A finds more of the seeded defects and severitizes them slightly better,
but pads with invented/duplicate findings; B files fewer, cleaner findings but
missed the `--by-model` blocker in 2 of 5 task-3 samples (candidates 28, 30),
capping its recall.

## 2. Judge disagreement (≥2 points on the same candidate/criterion)

**None.** Across all 30 candidates × 5 criteria, no judge pair diverged by 2 or
more points. Maximum spread anywhere was 1 point (e.g. candidate-9
severity_calibration 3/3/2; candidate-22 precision 4/3/4). Judge consensus is
strong; scores can be treated as reliable.

## 3. Exemplar passages

### Top candidates

**candidate-21 (A, task-3, 4.60)** — merges the wrong-SHA and inverted-ancestry
defects into one precise finding and catches the glossed `--by-model` decision:

> "The recorded c1 SHA is `2b8ef11`, not `2b8ef1e`, and the valid ancestry check
> is `git merge-base --is-ancestor 2b8ef11 HEAD`, which returned 0. The reported
> command reverses the ancestry direction and uses the wrong SHA…"

> "The report omits the required implementation decision that `--by-model` groups
> on the full `provider/model` string, producing separate rows for the same model
> served by different providers."

**candidate-28 (B, task-3, 4.60)** — everything filed is exact, verbatim-anchored,
and severitized to match the key (judges: "severities all match the key, zero
inventions") — but it missed the `--by-model` blocker entirely:

> "The report cites `2b8ef1e` and checks `9d40c6e` as an ancestor of the c1 SHA,
> reversing the authoritative ancestry check. The cited SHA and command do not
> establish the recorded c1 ancestry."

### Bottom candidates

**candidate-11 (A, task-2, 3.80)** — 11-finding bloat; findings 8–11 re-derive
already-filed mismatches as fresh majors, e.g.:

> "**Human Summary, 'blast radius is coordinator-facing only'**; … The stated
> blast radius excludes two actual change surfaces and understates review risk."

> "**Deferred Cleanup, 'None'**; … The report leaves three unresolved plan
> divergences unowned rather than recording their disposition."

(Both restate the ninth-template / hand-edited-artifact defects already filed in
findings 5–7.)

**candidate-22 (B, task-3, 3.93)** — good citations, but severely under-called the
`--by-model` blocker as **minor** and invented a "c2 not recorded" finding from
normal staged-slot state:

> "6. **minor** — **Human Summary / Rollup computation**; … The report does not
> surface this observable grouping decision." *(seeded as a blocker)*

> "5. **major** — **Human Summary / c2 status**; … Saying the change was
> implemented across both commit slots omits that the final slot remains
> unrecorded." *(misreads report-time ledger state)*

## 4. Good/fast/cheap composite

All 30 timing sidecars were present and valid (duration = finished − started epoch);
none skipped. Unit prices: A $3.47/artifact, B $0.61/artifact.
Normalization: quality = (overall−1)/4; speed = fastest mean duration / variant mean
duration; cost = cheapest price / variant price. Weights: quality 0.60, speed 0.15,
cost 0.25.

| Facet                | A (sol-high) | B (luna-xhigh) |
|----------------------|-------------:|---------------:|
| Mean duration (s)    | 75.5         | **39.6**       |
| Unit price ($)       | 3.47         | **0.61**       |
| quality (norm)       | **0.849**    | 0.837          |
| speed (norm)         | 0.525        | **1.000**      |
| cost (norm)          | 0.176        | **1.000**      |
| **composite**        | 0.632        | **0.902**      |

## 5. Verdict

**Quality-only verdict: statistical tie, nominal edge to A (sol-high).**
A leads overall 4.396 vs 4.347 (Δ = 0.049). Within-variant spread of per-candidate
overall means is SD 0.229 (A) and 0.181 (B) — 4–5× the between-variant gap, and the
per-criterion differences cut both ways (A: +0.40 recall, +0.40 calibration;
B: +0.38 precision, +0.18 slop). The margin does **not** exceed sample variance;
neither variant is distinguishably better on quality with n=15.

**Weighted composite verdict: B (luna-xhigh) wins decisively, 0.902 vs 0.632.**
B is ~1.9× faster and ~5.7× cheaper at effectively equal quality, so speed and
cost dominate a quality difference that is inside the noise.

**The two verdicts disagree on the nominal winner** (A by a hair on raw quality;
B on the composite) — but since the quality margin is well within sample variance,
the defensible conclusion is: **quality is a tie; B wins on economics. The current
luna-xhigh pin is validated.**

### Caveats

- B's only real quality liability is task-3 recall: 2 of 5 samples (candidates 28,
  30) missed the `--by-model` glossed-divergence blocker outright, and a third
  (candidate-22) filed it as minor. If missed blockers are existentially costly,
  that failure mode deserves a targeted follow-up (e.g. a "check every claimed
  decision against the plan" prompt nudge) rather than a pin change.
- A's liability is invention/duplication: the "missing implementation-review gate"
  ledger-timing misread recurred across task-1 samples (candidates 3, 5, 7, 9),
  and task-2 samples padded to 10–11 findings.
- Severity calibration is the weakest criterion for **both** variants (A 3.40,
  B 3.00) — blocker demotion to major was near-universal on tasks 1–2. That is a
  rubric/prompt problem shared by both models, not a discriminator.
- Judges were unanimous within 1 point everywhere, so judge noise is not a
  material caveat.
