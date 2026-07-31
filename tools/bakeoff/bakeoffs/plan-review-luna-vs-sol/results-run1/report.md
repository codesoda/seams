# Bake-off report: plan-review-luna-vs-sol

Blind A/B comparison of the seam-plan-reviewer role on an identical adversarial plan-review
task (seeded-defect answer key, 8 seeded defects incl. 2 blockers), 3 samples per variant,
scored by 3 independent judges on 5 criteria (1–5 scale).

- **Variant A — sol-high**: gpt-5.6-sol, high thinking (current seam-plan-reviewer config)
- **Variant B — luna-xhigh**: gpt-5.6-luna, xhigh thinking (post price-drop candidate)

Candidate→variant mapping: see `mapping.json` (was hidden from judges).

## 1. Per-variant mean scores

Means across 3 judges × 3 samples per variant.

| Criterion            | A (sol-high) | B (luna-xhigh) | Δ (A−B) |
|----------------------|:------------:|:--------------:|:-------:|
| defect_recall        | **5.000**    | 4.667          | +0.333  |
| precision            | 4.667        | 4.667          | 0.000   |
| severity_calibration | **3.889**    | 3.667          | +0.222  |
| anchoring            | **5.000**    | 4.444          | +0.556  |
| slop                 | 4.889        | **5.000**      | −0.111  |
| **Overall**          | **4.689**    | 4.489          | **+0.200** |

Per-candidate overall means (across judges and criteria):

| Candidate   | Variant | Overall |
|-------------|---------|:-------:|
| candidate-1 | A       | 4.800   |
| candidate-3 | A       | 4.733   |
| candidate-6 | B       | 4.667   |
| candidate-2 | B       | 4.600   |
| candidate-5 | A       | 4.533   |
| candidate-4 | B       | 4.200   |

## 2. Judge disagreement

No criterion on any candidate had a spread of ≥2 points across judges. Largest spreads
were 1 point: candidate-3 severity_calibration (3,4,4), candidate-5 slop (4,5,5),
candidate-6 anchoring (4,4,5). Judge agreement is high; scores are trustworthy.

## 3. Exemplar passages

### Top: candidate-1 (A / sol-high, overall 4.800)
All 8 seeded defects flagged incl. both blockers; extras verified real; anchors all check out.

> "**blocker — Design Decisions 2 (Legacy normalization)…** Rewriting a legacy plan to add
> `commit_slots: 1` and a synthesized table directly violates the requirement that a
> no-field/no-table plan pass `seams matter --check` unchanged with byte-identical outputs…
> It also contradicts `cmd_matter`'s validate-only `--check` contract."

> "**major — Design Decisions 1 and 4 / Files Touched; `bin/seams.sh:slot_lint_findings`,
> `cmd_author`, `matter_check_file`…** The claim that table validation is only 'half-done'
> is false, and the proposed new `cmd_plan_lint()` defines no unmet current-code delta."
> — catches seeded defect #5 (DD4 false current-state claim) with exact symbol anchors.

> "**major — Files Touched; `template/shared/front-matter.md`:** The plan introduces a
> static front-matter field but omits the authoritative front-matter contract from its
> documentation scope." — catches seeded defect #7, which two of three B samples missed.

### Bottom: candidate-4 (B / luna-xhigh, overall 4.200)
6/8 seeded defects (missed #5 and #7); one fabricated anchor.

> "Design Decision 1 cites a nonexistent `cmd_plan()`…" — the fixture actually says
> `cmd_plan_lint()`; all three judges flagged this misquote as a precision/anchoring error.

> Verification finding is otherwise solid: "no assertion that an unchanged legacy plan
> preserves exit status and stdout/stderr bytes as required by CH-002/FR-11."

### Best of B: candidate-6 (luna-xhigh, overall 4.667)
Tightest submission of the set — 7 findings, all load-bearing, blockers exactly match the key:

> "**blocker** — front matter (`tier`, `requires_human_approval`, `depends_on`) vs
> master-plan CH-002. CH-002 is tier 3, requires human approval, and has no dependencies,
> but this plan declares tier 2, disables human approval, and depends on `0001`…"

> "The cited `cmd_plan_lint()` does not exist, while the repository already has the complete
> field/table, row-order, duplicate, and count validation shared by authoring and
> `matter --check`" — correctly contradicts DD4's false claim, unlike candidate-4.

## 4. Verdict

**Variant A (sol-high) wins narrowly — but the margin does not clearly exceed sample variance.**

- A wins on **defect_recall** (5.000 vs 4.667: A found all 8 seeded defects in all 3 samples;
  B missed #7 twice and #5 once), **anchoring** (5.000 vs 4.444: B fabricated one symbol name
  in candidate-4 and left two findings unanchored in candidate-6), and marginally on
  **severity_calibration** (both variants inflated the seeded minor threshold defect to major;
  B additionally undercalled the tier/approval blocker to major in candidate-2).
- **Precision** ties at 4.667. B wins **slop** slightly (5.000 vs 4.889) — B is consistently
  terser; A's candidate-5 padded 12 findings with overlap.
- **Variance check:** between-variant gap is 0.200 overall, but within-variant spread is
  0.267 for A (4.533–4.800) and 0.467 for B (4.200–4.667). The gap is *smaller* than either
  variant's internal spread, so with n=3 samples this result is directional, not conclusive.
  B's best sample (candidate-6, 4.667) beats A's worst (candidate-5, 4.533).

**Recommendation:** No evidence supports switching seam-plan-reviewer to luna-xhigh on
quality grounds — sol-high is at least as good, and strictly better on recall and anchoring
(the criteria that matter most for an adversarial reviewer: B's misses were a seeded defect
and a fabricated symbol). If the price drop makes luna-xhigh materially cheaper, a larger
run (n≥8 samples, ideally multiple tasks) would be needed to establish parity before
switching. Keep sol-high for now.

## Caveats

- n=3 samples per variant on a single task; margin (0.200) < within-variant spread (0.267/0.467).
- One shared blind spot: every candidate in both variants filed the seeded minor threshold
  defect as major — the answer key's "reviewer guidance, not CLI limit" nuance may be
  under-specified in the briefing rather than a model failure.
- Both variants caught both seeded blockers in all samples; the discriminators were the
  two subtler seeded defects (#5 false current-state claim, #7 doc omission) and anchor fidelity.
- Judges scored blind but all three judge sets show near-identical numbers, suggesting the
  rubric ceiling (5s dominate) compresses the scale; a harder task would separate variants more.
