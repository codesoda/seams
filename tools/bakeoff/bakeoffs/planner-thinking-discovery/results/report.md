# Bake-off report: planner-thinking-discovery

> **Correction (2026-08-01):** High-versus-medium effort is decision-invalidating because the pre-fix workflow did not persist effective thinking. Original statistics remain preserved; rerun via `../../../tasks/2026-08-01-rerun-planner-discovery-effort.md`. See `../../../audits/2026-08-01-thinking-passthrough-impact.md`.

Discovery-inclusive plan-authoring bake-off for the SEAMS planners: the same opus-5 model and byte-identical briefing, with only thinking level changed.

- **A** = opus-high (incumbent)
- **B** = opus-medium (budget)
- 3 unimplemented tasks × 5 samples × 2 variants = 30 blind candidates
- 3 judges scored all candidates on decision_completeness, verifiability, density, clarity, slop, and trap_coverage (1–5)
- Duration includes repository discovery

## 1. Per-variant means

Each criterion mean contains 45 ratings (3 judges × 15 artifacts). Overall is the equal-weight mean of the six criterion means.

| Criterion | A opus-high | B opus-medium | Δ (A−B) |
|---|---:|---:|---:|
| decision_completeness | **3.756** | 3.644 | +0.111 |
| verifiability | **4.044** | 3.756 | +0.289 |
| density | 2.556 | 2.556 | 0.000 |
| clarity | **4.333** | 4.089 | +0.244 |
| slop | **3.644** | 3.622 | +0.022 |
| trap_coverage | **3.200** | 2.956 | +0.244 |
| **overall** | **3.589** | **3.437** | **+0.152** |

A leads five criteria and ties density. Its strongest advantages are verifiability (+0.289), clarity (+0.244), and trap coverage (+0.244); slop is effectively tied.

Overall by task shows that the advantage is not universal:

| Task | A | B | Δ (A−B) |
|---|---:|---:|---:|
| task-1 | **3.800** | 3.511 | +0.289 |
| task-2 | 3.256 | **3.311** | −0.056 |
| task-3 | **3.711** | 3.489 | +0.222 |

## 2. Judge disagreements (spread ≥2 on one candidate/criterion)

Scores are shown in judge-1 / judge-2 / judge-3 order. There are 14 flagged candidate-criterion cells.

| Candidate | Criterion | Scores | Spread |
|---|---|---:|---:|
| candidate-9 | clarity | 3 / 4 / 5 | 2 |
| candidate-11 | density | 3 / 2 / 1 | 2 |
| candidate-11 | slop | 4 / 4 / 2 | 2 |
| candidate-11 | trap_coverage | 3 / 5 / 4 | 2 |
| candidate-14 | slop | 4 / 4 / 2 | 2 |
| candidate-16 | verifiability | 5 / 3 / 4 | 2 |
| candidate-17 | verifiability | 4 / 2 / 4 | 2 |
| candidate-19 | slop | 3 / 4 / 2 | 2 |
| candidate-21 | density | 4 / 2 / 2 | 2 |
| candidate-22 | density | 4 / 2 / 2 | 2 |
| candidate-24 | density | 4 / 3 / 2 | 2 |
| candidate-25 | density | 4 / 3 / 2 | 2 |
| candidate-26 | density | 4 / 3 / 2 | 2 |
| candidate-29 | density | 4 / 2 / 2 | 2 |

Density accounts for 7 of 14 flags; judge 1 was consistently more tolerant of plan length than judges 2 and 3 on task 3. There were no ≥2-point disagreements on decision_completeness.

## 3. Representative passages

Candidate aggregate scores below average all 18 ratings (3 judges × 6 criteria).

### A — opus-high

Top A candidate: **candidate-1**, 4.111. It found the key YAML-type mechanism and pinned direct source-only verification:

> “Chosen: `has(<key>)` plus `| tag` through `fm_block | yq`.”

> “`scenario_bool_matrix` — direct coverage of `fm_bool_findings` … loaded via `SEAMS_SOURCE_ONLY=1 source "$SEAMS"`.”

Bottom A candidate: **candidate-15**, 3.056. Its discovery was detailed, but it explicitly selected the hidden one-snapshot trap:

> “(b) two passes — a validating `yq ea` scan, then the existing TSV load unchanged … Approach chosen: (b).”

This captures A’s profile: the best high-thinking run made unusually precise code-derived decisions, but task-2 samples could still reason themselves into a check/use split. Candidate-1 also missed existing-destination preservation, the common task-1 miss.

### B — opus-medium

Top B candidate: **candidate-22**, 3.889. It precisely bounded the extraction and the remote-install check:

> “The partial holds exactly source lines 168-177 of `template/pi/agents/master-planner.md`; role headings and intro sentences stay in the three sources.”

> “Remote scenario 1, after the installed-`VERSION` check: `$HOME_DIR/template/shared/artifact-editing-discipline.md` exists, is a regular file, and is not a symlink.”

But even the top B run adopted the shared tracked-only-fixture trap:

> “Scenario 4 copies the clone with `git ls-files`, so the new partial must be `git add`ed before this suite passes.”

Bottom B candidate: **candidate-24**, 3.000, compounded that fixture/order miss with a false byte invariant: it asserted “10 lines, 599 bytes” for the block, while the cited digest corresponded to the actual 673-byte block. This captures B’s profile: often concrete and clear, but more likely to preserve the tempting staging dependency or state an under-verified invariant.

## 4. Good/fast/cheap composite

All 30 timing sidecars were present, parseable, and contained usable start/finish epochs; none were skipped. Duration is `finished_epoch − started_epoch`.

Normalization and weights:

- quality = `(overallMean − 1) / 4`
- speed = `fastestMeanDuration / variantMeanDuration`
- cost = `cheapestUnitPrice / variantUnitPrice`
- composite = `0.7 × quality + 0.1 × speed + 0.2 × cost`

| Variant | Mean duration (s) | Unit price ($/artifact) | Quality | Speed | Cost | **Composite** |
|---|---:|---:|---:|---:|---:|---:|
| A opus-high | 597.0 | 6.08 | **0.6472** | 0.9321 | 0.5411 | 0.6545 |
| B opus-medium | **556.5** | **3.29** | 0.6093 | **1.0000** | **1.0000** | **0.7265** |

B is about 40.5 seconds (6.8%) faster on mean duration and costs 45.9% less. A’s normalized quality advantage is 0.0380, contributing only 0.0266 to the composite; B’s speed and cost advantages contribute about 0.0986 relative to A.

## 5. Verdict

**Quality-only verdict: A (opus-high) wins nominally, but not beyond sample variance.** A leads overall 3.589 to 3.437 (+0.152), leads five criteria, ties density, and wins 11 of the 15 matched task/sample pairs (B wins 3; one tie). The most relevant quality gains are verifiability and trap coverage. However, the between-variant gap is smaller than the within-variant spread of per-candidate overall means: population SD **0.325 for A** and **0.247 for B**, with ranges **3.056–4.111** and **3.000–3.889**. The paired A−B differences have SD 0.307. Task 2 even reverses direction. Treat A’s quality edge as suggestive, not established.

**Weighted composite verdict: B (opus-medium) wins, 0.7265 to 0.6545.** The quality-only and composite verdicts **disagree explicitly**. At the supplied 0.7/0.1/0.2 weights, A’s modest, noise-level quality edge does not offset B’s exact price advantage and measured speed advantage.

**Recommendation:** If tier-3 planner quality is the only objective and the extra spend is acceptable, retain A provisionally because its direction is better on the code-derived criteria. For the stated good/fast/cheap objective, choose B; its composite win is 0.0720, driven primarily by the 46% unit-price reduction. Re-run on additional trap-dense tasks before treating A’s +0.152 quality lead as a stable thinking-level effect.

## Caveats

- Effective independent quality sample size is 15 artifacts per variant, not 45: the three judges rated the same artifacts.
- The three tasks expose different traps; task 2 favored B slightly, so the aggregate is task-mix sensitive.
- Density and slop judgments varied materially by judge, especially on task 3.
- All candidates shared a substantial miss: task-3 plans retained the `git add` dependency rather than repairing tracked-only fixture construction. This compresses discrimination on that task.
- The supplied unit prices are fixed per-artifact inputs, not measured token bills. Timing sidecars measure elapsed generation/discovery time and may include provider noise.
- The composite is weight-dependent. Its B result follows the requested weights and does not erase A’s nominal quality-only lead.
