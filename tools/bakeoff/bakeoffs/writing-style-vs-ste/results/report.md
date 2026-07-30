# Bake-off Report: writing-style-vs-ste

**Question:** Existing terse SEAMS writing style (A, `current-terse`) vs pure ASD-STE100
STE-flavored style (B, `pure-ste`) for authoring a Tier 3 seam plan.

**Setup:** 1 task × 2 samples per variant × 3 blind judges. Criteria:
decision_completeness, verifiability, density, clarity, slop (1–5, higher better).

## Candidate → variant mapping (unblinded)

| Candidate | Variant | Label | Sample |
|---|---|---|---|
| candidate-1 | A | current-terse | 1 |
| candidate-2 | B | pure-ste | 1 |
| candidate-3 | A | current-terse | 2 |
| candidate-4 | B | pure-ste | 2 |

## 1. Scores

### Per-candidate means (across 3 judges)

| Candidate | Variant | completeness | verifiability | density | clarity | slop | Overall |
|---|---|---|---|---|---|---|---|
| candidate-1 | A | 5.00 | 5.00 | 4.33 | 4.00 | 5.00 | 4.67 |
| candidate-3 | A | 5.00 | 5.00 | 4.33 | 4.00 | 5.00 | 4.67 |
| candidate-2 | B | 4.33 | 5.00 | 4.33 | 5.00 | 5.00 | 4.73 |
| candidate-4 | B | 4.00 | 5.00 | 4.67 | 5.00 | 5.00 | 4.73 |

### Per-variant means

| Criterion | A (current-terse) | B (pure-ste) | Δ (B − A) |
|---|---|---|---|
| decision_completeness | **5.00** | 4.17 | −0.83 |
| verifiability | 5.00 | 5.00 | 0.00 |
| density | 4.33 | 4.50 | +0.17 |
| clarity | 4.00 | **5.00** | +1.00 |
| slop | 5.00 | 5.00 | 0.00 |
| **Overall** | 4.667 | **4.733** | +0.067 |

## 2. Judge disagreement

No criterion on any candidate has a judge spread ≥ 2 points. Largest spreads are
1 point (candidate-1 density 5/4/4; candidate-2 decision_completeness 4/5/4;
candidate-2 density 5/4/4; candidate-3 density 4/5/4; candidate-4 density 5/5/4).
Judge agreement is high; the pattern of deductions is near-unanimous:

- **All 3 judges** docked A on clarity for over-compressed constructions, quoting the
  same passages independently.
- **All 3 judges** docked B on decision_completeness for leaving real decisions to the
  implementer (finding message texts in c4, escaping/framing rules in c2).

## 3. Exemplifying passages

### Variant A — current-terse (candidates 1, 3)

**Strength: decisions pinned to the byte.** Candidate-3, Design Decision 3:

> Exit contract: 0 ok / 1 no section / 2 framing failure (header ≠ 4 columns,
> separator cells not `:?-+:?`, fewer than 2 pipe rows) / 3 raw 0x01 byte in the
> section (sentinel collision — refuse, never mangle).

Nothing is left to invent — this is exactly why A sweeps decision_completeness at 5.00.

**Weakness: compression that taxes a cold reader.** Candidate-1, quoted independently
by all three judges:

> awk, no row parsing — the entire cost a legacy plan pays (with the field-presence check).

> This plan itself is legacy (no `commit_slots`): it ships the contract it cannot yet use.

And candidate-3's Seam Boundary:

> splitting either off leaves the other unreviewable against nothing.

Each is correct but requires a re-read to unpack; this is the whole 1-point clarity gap.

### Variant B — pure-ste (candidates 2, 4)

**Strength: short, checkable sentences a cold reader can execute.** Candidate-2,
Discovery Summary:

> On a clean legacy plan, `seams matter --check` prints exactly the file path line and
> one `  ok` line, then exits 0. That exact byte shape is the compatibility target.

Candidate-2 also pins exact finding messages in check order (exemplary per all judges):

> Field present, heading count 0: `commit_slots: <N> declared but the body has no
> '## Planned Commits' table`.

**Weakness: under-pinned edges leave implementer decisions.** Candidate-2's parser:

> It skips the header and separator rows and stops at the first non-table line.

— no framing validation, no sentinel-collision rule, no malformed-framing decision
(judges 1 and 3 both flagged this). Candidate-4 declares exit codes 1/2/3 but never
maps lint rules to them, omits finding message texts, and its test plan misses the
exit-3 control-byte path it defines.

## 4. Verdict

**Split decision; B (pure-ste) wins overall by a hair, but each variant decisively
wins one criterion.**

- **B wins clarity, +1.00.** A scores 4.00 on both samples, B scores 5.00 on both;
  within-variant spread is 0 on this criterion for both variants. The margin is
  maximally robust: every judge, every sample, same direction.
- **A wins decision_completeness, +0.83.** A scores 5.00 on both samples (spread 0);
  B scores 4.33 and 4.00 (spread 0.33). The gap far exceeds within-variant spread —
  also robust.
- **Density +0.17 to B** is within sample variance (B's own samples differ by 0.33) —
  no call.
- **Verifiability and slop are saturated at 5.00 for both** — neither style costs
  anchoring or invites filler.
- **Overall margin (+0.067) does exceed within-variant spread on the overall metric**
  (both variants' two samples land on identical overall means, spread 0.00), but it is
  one judge-point out of 30 total scores — too thin to treat as a style mandate on its
  own. The per-criterion signals are the real finding.

**Interpretation:** the styles trade off exactly where you'd predict. STE's short-sentence
discipline reliably buys a full clarity point, but its samples consistently stopped one
level of specification short (finding texts, escaping rules, exit-code mapping) — the
terse style's compressed parentheticals are where the extra decisions live. Since
decision_completeness gaps cost implementer/review rounds while clarity gaps cost
re-reads, neither deficit is free.

**Recommendation:** adopt a hybrid rather than pure B — keep the current style's
exhaustive decision pinning (exact messages, exit-code maps, canonical-form rules) and
apply STE's sentence discipline to the prose: one claim per sentence, no load-bearing
parentheticals, no compressed asides. That targets A's only deduction without importing
B's completeness regressions.

## Caveats

- n = 2 samples per variant, 1 task — clarity and completeness effects are consistent
  but the study cannot rule out task-specific interaction.
- Both variants may share a generation-model bias; results measure style prompts, not
  human authorship.
- Verifiability and slop saturated (all 5s), so those criteria discriminate nothing here.
- The completeness gap may partly reflect sample effort rather than style ceiling: an
  STE-style plan could in principle pin exact finding messages (candidate-2 partially
  did) — the style itself doesn't forbid completeness, but it didn't induce it either.
