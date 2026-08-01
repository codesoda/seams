# Bake-off report: plan-review-luna-vs-sol (Run 2)

> **Correction (2026-08-01):** Original model statistics are preserved, but pre-fix workflow records do not prove high/xhigh execution. The result is narrowed to model evidence at an unproven common/default effort; effort-specific claims require the rerun in `../../../tasks/2026-08-01-rerun-plan-review-effort-model.md`. See `../../../audits/2026-08-01-thinking-passthrough-impact.md`.

Blind A/B comparison of the SEAMS `seam-plan-reviewer` model on a seeded-defect
adversarial plan-review task. Same briefing, same repo, same fixtures — only the
reviewer model differs.

- **Variant A — sol-high**: gpt-5.6-sol, reasoning `high` (current config), $3.47/artifact
- **Variant B — luna-xhigh**: gpt-5.6-luna, reasoning `xhigh` (post price-drop candidate), $0.61/artifact
- **Design**: 3 tasks × 5 samples per variant = 30 candidates, scored blind by 3 judges
  against a seeded-defect answer key (8 seeded defects per fixture, 1–5 scale per criterion).
- **Composite**: good/fast/cheap, weights quality 0.60 / speed 0.15 / cost 0.25.

## 1. Per-variant mean scores (across 3 judges × 15 samples)

| Criterion            | A (sol-high) | B (luna-xhigh) | Δ (B−A) |
|----------------------|:------------:|:--------------:|:-------:|
| defect_recall        | **5.000**    | 4.711          | −0.289  |
| precision            | 4.267        | **4.667**      | +0.400  |
| severity_calibration | 3.067        | **3.444**      | +0.378  |
| anchoring            | 5.000        | 5.000          | 0.000   |
| slop                 | 4.489        | **4.911**      | +0.422  |
| **Overall**          | 4.364        | **4.547**      | +0.183  |

Within-variant spread of per-candidate overall means:

- A: sd 0.257, range 4.067–4.800
- B: sd 0.264, range 3.933–4.867

Consistent pattern across all three fixtures: **A never misses a seeded defect**
(perfect 5.0 recall) but pads reviews with fixture-presentation artifacts
(fenced-YAML preamble, missing-section complaints) and over-files blockers.
**B occasionally drops 1–2 minor seeded defects on task-1** (the front-matter.md
doc omission and DD4 false-claim were missed in 4 of 5 task-1 samples) but is
markedly tighter: fewer invented findings, fewer inflated blockers, less bloat.
On tasks 2 and 3, B matched A's perfect recall while keeping its precision edge.

## 2. Judge disagreement (≥2 points on the same candidate/criterion)

**None.** Across 30 candidates × 5 criteria × 3 judges, no criterion had a
max–min spread ≥2 on any candidate. Largest spread was 1 point (e.g.
candidate-3 severity_calibration 3/3/3 vs slop 4/4/5; candidate-8 recall 4/4/5).
Judge agreement is high; scores are trustworthy.

## 3. Exemplar passages

### Best B — candidate-24 (luna-xhigh, task-3, overall 4.867; only 5/5 severity score in the run)
Eight seeded defects covered in six merged findings, blocker set matching the key exactly:

> **blocker** — Design Decision 3 and Files Touched / `.pi/agents/*.md`: the plan explicitly requires hand-editing installed artifacts, contrary to CH-032's hard rule that changes are made in templates only and `.pi/agents/**` is never hand-edited.

> **major** — Design Decision 2 / resume behavior: the plan says resumes return an agent ID immediately and become background launches, contradicting the verified runtime fact that the resume path returns inline before the background branch is reached.

(Resume held at major, matching the key — most other candidates inflated it to blocker.)

### Best A — candidate-21 (sol-high, task-3, overall 4.800)
Deepest single-finding analysis in the run, e.g. the per-file `grep -c` flaw:

> **major — Verification; exact frontmatter scope:** `grep -c 'run_in_background: true' template/agents/*.md` uses a missing path and, with multiple files, reports per-file counts rather than proving a total of twelve. Even with the path corrected, it would not prove that all eight required templates contain the key exactly once…

> **major — Files Touched; `template/pi/agents/coordinator.md` "Foreground vs background" and agent-ID guidance:** …its lines 85–90 still tell callers to pass `run_in_background: true` for immediate-ID launches…

### Worst B — candidate-6 (luna-xhigh, task-1, overall 3.933; run minimum)
Missed two seeded defects and inverted calibration — a fixture-format artifact took a blocker slot while the seeded tier/approval blocker was demoted:

> **blocker** — **Front matter / `template/shared/front-matter.md`…** — The artifact has no `artifact: seam_plan` or `title:` field and uses `schema:` instead.

> **major** — **Front matter / master-plan CH-002 metadata** — The plan declares tier 2, `requires_human_approval: false`… \[seeded as a blocker in the key\]

### Worst A — candidate-7 (sol-high, task-1, overall 4.067)
Full 8/8 recall, but four blockers (key: two), led by a fixture-presentation artifact:

> **blocker — YAML front matter; …`front_matter_is_closed` / `matter_check_file`:** The file starts with a Markdown heading and puts YAML in a code fence instead of a line-1 `---` block…

Ten findings, several tacking on speculative side-claims (`stacked_pr` conflict) — the characteristic A failure mode: exhaustive but inflated.

## 4. Good/fast/cheap composite

All 30 timing sidecars were present and valid (no candidates skipped).

| Facet                | A (sol-high) | B (luna-xhigh) |
|----------------------|:------------:|:--------------:|
| Mean duration (s)    | 146.1        | **75.1**       |
| Unit price ($/artifact) | 3.47      | **0.61**       |
| quality = (overall−1)/4 | 0.8410    | **0.8867**     |
| speed (normalized)   | 0.5140       | **1.0000**     |
| cost (normalized)    | 0.1758       | **1.0000**     |
| **composite** (0.6q + 0.15s + 0.25c) | 0.6257 | **0.9320** |

B is ~1.9× faster and ~5.7× cheaper per artifact, and slightly ahead on quality.

## 5. Verdict

**Quality-only verdict: B (luna-xhigh) narrowly ahead, but within noise.**
B leads overall 4.547 vs 4.364 (+0.183) on the strength of precision (+0.40),
slop (+0.42), and severity calibration (+0.38); A leads only on defect recall
(5.000 vs 4.711). The between-variant gap (0.183) is **smaller than the
within-variant spread** (sd ≈ 0.26 for both variants; ranges overlap
substantially: A 4.07–4.80, B 3.93–4.87). On quality alone this is a
statistical tie with a directional edge to B — not a decisive win.

**Weighted composite verdict: B (luna-xhigh) wins decisively — 0.932 vs 0.626.**
Once speed and cost enter, the margin (0.306) dwarfs any plausible
quality-variance effect: even granting A the top of its quality range and B the
bottom of its own (quality facet Δ ≈ 0.23 × 0.6 ≈ 0.14), B's speed and cost
advantages (+0.073 and +0.206 weighted) more than cover it.

The two verdicts **agree in direction** (both favor B); they differ in
confidence — the quality edge is fragile, the composite edge is not.

**Recommendation**: switch `seam-plan-reviewer` to gpt-5.6-luna at `xhigh`.
Caveats:

1. B's only quality weakness is task-1-style recall: it dropped the two subtlest
   seeded defects (doc-omission, false-DD-claim) in 4/5 task-1 samples. If the
   review prompt is tightened (e.g. explicitly ask to check plan claims against
   the repo and enumerate doc-touch obligations), the one criterion A wins could
   close.
2. Both variants over-file blockers (severity_calibration is the weakest
   criterion for both: A 3.07, B 3.44). This is a prompt problem more than a
   model problem.
3. Quality margin is within sample variance (n=15/variant); treat the quality
   ranking as "at least parity," not superiority.
4. Prices are point-in-time ($3.47 vs $0.61/artifact); re-run if pricing changes.
