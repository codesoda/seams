# Bake-off report: sol-thinking-level

> **Correction (2026-08-01):** Both requested efforts ran through the pre-fix workflow and effective thinking was not persisted. The high-pin confirmation is decision-invalidating for effort; original statistics remain unchanged. Rerun: `../../../tasks/2026-08-01-rerun-sol-effort.md`. See `../../../audits/2026-08-01-thinking-passthrough-impact.md`.

**Question:** Same model (gpt-5.6-sol), same briefing, same fixtures — thinking `high` (A, current reviewer pin, ~$3.47/review) vs `xhigh` (B, ~$4.70/review). Does xhigh pay for itself on tier-3 plan gates, and does it reduce or amplify sol's padding failure mode?

**Design:** 3 seeded fixtures × 5 samples × 2 variants = 30 blind candidates, scored by 3 independent judges on defect_recall, precision, severity_calibration, anchoring, slop (1–5). Judges were blind to the variant mapping.

---

## 1. Per-variant means (across 3 judges × 15 samples each = 45 scores/criterion)

| Criterion            | A (sol-high) | B (sol-xhigh) | Δ (B−A) |
|----------------------|-------------:|--------------:|--------:|
| defect_recall        | 5.000        | 5.000         | 0.000   |
| precision            | 4.889        | 4.822         | −0.067  |
| severity_calibration | 3.156        | 3.356         | +0.200  |
| anchoring            | 5.000        | 5.000         | 0.000   |
| slop                 | 4.889        | 4.844         | −0.044  |
| **overall**          | **4.587**    | **4.604**     | **+0.018** |

Key facts behind the numbers:

- **Recall and anchoring are at ceiling for both variants.** All 30 candidates flagged all 8 seeded defects, and every judge scored anchoring 5/5 on every candidate. These fixtures do not discriminate recall between high and xhigh.
- **The only live criterion is severity_calibration**, and both variants are mediocre at it (3.16 vs 3.36). The dominant shared failure is *upward* inflation: on fixture 2, nearly every sample of both variants promoted the checklist-id minor to blocker and the state-section/dedup majors to blocker (candidate-15, an A sample, filed 6 blockers vs the key's 2 — worst in set). B was somewhat better on fixtures 2 (2.93 vs 2.60) and 3 (3.40 vs 3.00); A was slightly better on fixture 1 (3.87 vs 3.73).
- **Dangerous under-calls appeared in both variants**: A under-called the fixture-1 tier-downgrade/approval-removal blocker to major once (candidate-9) and the fixture-3 precedence blocker to major in 3/5 samples (c23, c27, c29); B under-called precedence in 1–2 samples (c26, and c23-style demotion noted for c26). Neither thinking level reliably protects the acceptance-gate blocker ranking.
- **Precision/slop dings were slightly more frequent for B** (overlapping findings in c2/c4/c6/c8; c6 split one defect across two findings at 13 findings total; c28 attacked fixture presentation).

## 2. Judge disagreements (≥2 points on same candidate/criterion)

Exactly one: **candidate-6 (B), slop — 5, 3, 5.** Judge 2 penalized its 13-finding length and stale-baseline redundancy; judges 1 and 3 found all findings load-bearing. No other candidate/criterion had a spread ≥2 (severity spreads were all ≤1 despite being the noisiest criterion).

## 3. Representative passages

**Top candidate: candidate-30 (B, sol-xhigh, fixture 3, overall 4.80).** Tersest review in the set (368 words), only two blockers, both matching the key, with runtime-fact anchoring:

> "Its claimed per-call `run_in_background: false` escape hatch is also false because frontmatter takes precedence, so every included single-shot role would be forced into background execution."

> "The plan says resumes will return an agent ID immediately, contradicting the verified runtime fact that resume returns its result inline before background handling."

**Bottom candidates:**

candidate-15 (A, sol-high, fixture 2, overall 4.47) — accurate content, worst severity inflation in the set (6 of 11 findings filed blocker vs the key's 2, including a minor):

> "**blocker — Front matter `checklist_ids` / CH-031 acceptance.** The plan declares `[CH-032]` for work explicitly assigned to CH-031…" *(the key ranks this minor)*

candidate-9 (A, sol-high, fixture 1, overall 4.47) — the dangerous inverse: the key's #1 blocker (tier downgrade + removal of the human-approval gate) demoted to major and bundled:

> "**major** — …CH-002 is fixed at Tier 3, human approval required, and no dependency, but the plan declares Tier 2, no human gate, and dependency on `0001`…"

candidate-6 (B, sol-xhigh, fixture 1, overall 4.47) — longest review (697 words, 13 findings, 4 blockers); the stale-baseline defect appears in both finding 1 ("The discovery baseline is stale…") and again in finding 8, drawing judge 2's slop=3.

## 4. Good/fast/cheap composite

All 30 timing sidecars present and valid (0 skipped).

| Facet | A (sol-high) | B (sol-xhigh) |
|---|---:|---:|
| Mean duration (s) | 145.0 | 149.5 |
| Unit price ($/review) | 3.47 | 4.70 |
| quality = (overall−1)/4 | 0.897 | 0.901 |
| speed = fastest/mean | 1.000 | 0.970 |
| cost = cheapest/price | 1.000 | 0.738 |
| **composite (0.7q + 0.1s + 0.2c)** | **0.928** | **0.876** |

Mean output length: A 478 words, B 490 words — xhigh does **not** amplify padding (nor meaningfully reduce it; both inflate severity rather than word count).

## 5. Verdict

**Quality-only verdict: statistical tie, nominal edge to B (xhigh).** B leads overall by +0.018 on a 5-point scale, entirely from severity_calibration (+0.20), partly offset by precision (−0.07) and slop (−0.04). Within-variant spread dwarfs this gap: per-candidate overall scores have SD ≈ 0.087 (A) and ≈ 0.105 (B), i.e. the between-variant gap is ~0.2 SD. Even the severity_calibration gap (+0.20) is well inside its per-candidate SD (~0.55–0.66). Five samples per fixture cannot certify B's edge as real.

**Weighted composite verdict: A (high) wins, 0.928 vs 0.876.** The two verdicts **disagree**, and the disagreement is decisive in A's favor: B's quality edge is noise-level while its 35% price premium is certain. xhigh does not pay for itself on tier-3 plan gates.

**Answer to the framing questions:**
1. *Does xhigh pay for itself?* No. Recall and anchoring are already at ceiling at high; the extra $1.23/review buys at most a fractional, non-significant improvement in severity calibration and slightly worsens precision/slop.
2. *Padding failure mode?* Neither reduced nor amplified in word count (478 vs 490 words). The real shared failure mode is **severity inflation** — minors and majors promoted to blocker, worst on fixture 2 in both variants — and xhigh does not fix it. That is a briefing/rubric problem (severity anchoring examples in the reviewer prompt), not a thinking-budget problem.

**Recommendation:** Keep the reviewer pinned at `high`. Spend effort on severity-calibration guidance in the reviewer briefing instead of thinking-level upgrades. If severity calibration on tier-3 gates ever becomes the binding constraint, re-run with fixtures whose keys punish inflation harder, since recall no longer discriminates.

## Caveats

- Recall/anchoring ceiling effects: fixtures were too easy on detection to separate the variants; the comparison rests almost entirely on severity_calibration.
- n=5 per fixture per variant; between-variant gap ≈ 0.2 within-variant SD — quality result is a tie, not a B win.
- One judge-disagreement flag (candidate-6 slop: 5/3/5) shows length-tolerance varies by judge.
- Judge 2 systematically scored fixture-1 candidates lower on precision/slop for both variants (all ten got 4s), so fixture-1 comparisons within-judge remain fair but cross-fixture comparisons are noisier.
- Unit prices are fixed inputs (~$3.47 / ~$4.70), not measured per-run; if actual xhigh token spend varies, the composite cost facet shifts accordingly.
