# Bake-off Report: writing-style-vs-ste

**Question:** Existing terse seams writing style (**A**, `current-terse`) vs pure ASD-STE100 STE-flavored style (**B**, `pure-ste`) for authoring a Tier 3 seam plan.

**Setup:** 4 blind candidates (2 per variant, same task), 3 independent judges, 5 criteria scored 1–5: decision_completeness, verifiability, density, clarity, slop (higher = less slop).

## Data caveat (read first)

**Candidate-3 (variant A, sample 2) was not scored by any judge.** All three judges returned scores for candidates 1, 2, and 4 only. Variant A's means therefore rest on a single sample (candidate-1, 3 judge-scores), while variant B has two samples (candidates 2 and 4, 6 judge-scores). Within-variant variance for A cannot be estimated.

## 1. Per-variant means

| Criterion | A (current-terse) | B (pure-ste) | Δ (A − B) |
|---|---|---|---|
| decision_completeness | **5.00** | 4.17 | +0.83 |
| verifiability | 5.00 | 5.00 | 0.00 |
| density | 4.33 | **4.50** | −0.17 |
| clarity | 4.00 | **4.83** | −0.83 |
| slop | **5.00** | 4.50 | +0.50 |
| **Overall** | **4.67** | 4.60 | +0.07 |

Per-candidate overall means:

| Candidate | Variant | Overall |
|---|---|---|
| candidate-1 | A | 4.67 |
| candidate-4 | B | 4.67 |
| candidate-2 | B | 4.53 |
| candidate-3 | A | not judged |

## 2. Judge disagreement (≥2 points on same candidate)

**None.** Maximum spread on any candidate × criterion was 1 point (e.g. candidate-1 density 4/5/4; candidate-2 slop 5/4/4; candidate-4 completeness 4/4/5). Judge agreement was high, which strengthens the criterion-level pattern below despite the small sample.

## 3. Exemplar passages

### Variant A — candidate-1 (top-tied, 4.67)

Maximally pinned but syntactically compressed. Judges praised the completeness and docked clarity for em-dash chains that force re-reading:

> "`matter --check` is `matter_check_file`, printing `  FAIL <finding>` lines via its `_mc` helper and returning non-zero on any finding — the natural second consumer for a findings-per-line lint function."

> "Exit codes: `0` rows emitted; `1` no section; `2` malformed framing (header or separator row missing or not 4 columns, separator cells not `:?-+:?`); `3` raw `0x01` byte in the section (it is the tokenizer's escape sentinel)."

Everything is decided — numeric exit codes, cell grammar, finding order, test names — but the reader pays for it in parse effort. All three judges deducted clarity (4/4/4), the only criterion where A trails.

### Variant B — candidate-4 (top-tied, 4.67)

STE-style short declarative sentences with equal mechanical precision (numbered lint rules 1–8, exact skeleton row text, exit codes 0–3):

> "Surprise: no current code reads a plan body below the front matter. The table parser is the first body reader and must skip the front-matter block itself."

> "This is the only reasonable approach: a set-based check needs three rules and produces worse messages."

The second quote is B's characteristic slop failure: assertion in place of justification (two judges accepted it, one docked slop). B's characteristic completeness failure was internal contradiction — `expected_files` omits `build/`, `manifest.txt`, `checksums.txt` while the body's "Build outputs" section commits them (all three judges caught it).

### Variant B — candidate-2 (bottom, 4.53)

Read cleanly cold (clarity 5/5/5) but left contract values open and hedged a decision:

> "The helper returns distinct exit codes for an absent section, bad framing, and a control byte."
> — promises "distinct exit codes" without assigning the numbers callers must map to; all three judges deducted completeness.

> "Slow-path verification is recommended: `bash tests/run-all-scenarios.sh`."
> — a hedge where a decision was needed; two judges deducted slop for it.

## 4. Verdict

**Statistical tie on overall score; a real, consistent trade-off at the criterion level.**

- **Overall:** A leads by 0.07 (4.67 vs 4.60). The between-variant gap is smaller than B's within-variant spread (0.13 between candidates 2 and 4), and A's within-variant spread is unknowable (one judged sample). **The overall margin does not exceed sample variance — neither variant wins outright.**
- **Criterion-level, judge-unanimous pattern:**
  - **A wins decision_completeness (+0.83) and slop (+0.50).** Both B candidates left something open (unnumbered exit codes; front-matter/body file-list contradiction) and both drew a slop deduction from at least one judge (hedged decision; bare assertion). A's single candidate scored perfect 5s on both from all judges.
  - **B wins clarity (+0.83) and edges density (+0.17).** All three judges docked A for compressed clauses that force re-reading; both B candidates read cleanly cold (clarity 4.83).
  - **Verifiability is saturated at 5.00 for every judged candidate** — both styles anchor claims equally well; this criterion does not discriminate.
- **Interpretation:** the terse house style buys airtight decisions at a readability cost; pure STE buys readability at a small risk of under-specified contracts and hedging. For a Tier 3 seam plan — where an unpinned contract value or an internal contradiction is a downstream implementer's problem — the completeness/slop edge is the more consequential one, which mildly favors **A**, but this run cannot support a confident style switch or retention decision on overall quality alone.

## 5. Recommendations

1. **Re-run with candidate-3 judged** (or a fresh A sample). Variant A's means rest on one sample; a weak second A sample could flip the overall ordering.
2. If a hybrid is on the table, the data points at: **A's pin-everything discipline + B's sentence length.** Candidate-4 (STE with numbered rules and exact literals) tied for top — precision and STE clarity are not in conflict; hedging and unpinned values are the avoidable B failure modes, and compression is the avoidable A failure mode.
3. Drop or sharpen the verifiability criterion in future runs — it saturated and carried no signal.

## Appendix: raw per-judge scores

| Candidate | Variant | Judge | dc | ver | den | cla | slop |
|---|---|---|---|---|---|---|---|
| candidate-1 | A | 1 | 5 | 5 | 4 | 4 | 5 |
| candidate-1 | A | 2 | 5 | 5 | 5 | 4 | 5 |
| candidate-1 | A | 3 | 5 | 5 | 4 | 4 | 5 |
| candidate-2 | B | 1 | 4 | 5 | 4 | 5 | 5 |
| candidate-2 | B | 2 | 4 | 5 | 5 | 5 | 4 |
| candidate-2 | B | 3 | 4 | 5 | 4 | 5 | 4 |
| candidate-4 | B | 1 | 4 | 5 | 5 | 5 | 5 |
| candidate-4 | B | 2 | 4 | 5 | 5 | 5 | 4 |
| candidate-4 | B | 3 | 5 | 5 | 4 | 4 | 5 |
| candidate-3 | A | — | not judged | | | | |
