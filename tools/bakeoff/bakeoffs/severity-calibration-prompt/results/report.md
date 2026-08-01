# Bake-off report: severity-calibration-prompt

> **Correction (2026-08-01):** Prompt A/B statistics remain valid at the shared actual/default effort, but configured Sol high was not proven by the pre-fix workflow. No effort pin claim is supported. See `../../../audits/2026-08-01-thinking-passthrough-impact.md`.

**Setup.** Blind A/B, same model (gpt-5.6-sol high), same three fixtures, 5 samples per
fixture per variant (30 candidates), 3 judges scoring 5 criteria on 1–5. Only the reviewer
briefing differs: **A = baseline**, **B = baseline + the three bakeoff-derived bullets**
(claim verification, doc-obligation enumeration, severity ladder) added 2026-07-31.
Candidate→variant mapping was hidden from judges (see `mapping.json`; odd = A, even = B).

## 1. Per-variant means (across 3 judges × 15 samples)

| Criterion            | A (baseline) | B (calibrated) | Δ (A−B) |
|----------------------|-------------:|---------------:|--------:|
| defect_recall        | 5.00         | 5.00           |  0.00   |
| precision            | 4.53         | 4.64           | −0.11   |
| severity_calibration | **3.09**     | **1.89**       | **+1.20** |
| anchoring            | 4.93         | 5.00           | −0.07   |
| slop                 | 4.84         | 4.73           | +0.11   |
| **overall**          | **4.48**     | **4.25**       | **+0.23** |

Within-variant spread (sd of per-candidate overall means): A = 0.13, B = 0.10.
Severity-calibration sd: A = 0.43, B = 0.41.

**Paired analysis** (same fixture + sample, A − B):

- severity_calibration: mean diff **+1.20**, sd 0.43 — **all 15 pairs favor A** (range +0.33 to +2.00).
- overall: mean diff +0.23, sd 0.14 — 14 of 15 pairs favor A (one tie-ish pair at −0.07).

## 2. Judge disagreement

**None.** No candidate had a ≥2-point spread between judges on any criterion. The three
judges' notes converge on the same mechanism for every low score: blocker inflation.

## 3. Exemplar passages

### Variant A (baseline) — graded severities survive

candidate-17 (A, top-scored, fixture 2) keeps one true blocker and grades the rest:

> **blocker — Design Decision 3; `bin/seams.sh:usage_ledger`, `usage_autocollect`,
> `print_seam_sessions`** — Rewriting `records/usage.jsonl` to remove rows violates the
> append-only and read-only requirements…

> **major — front matter `checklist_ids`** — The plan declares `[CH-032]` while its stated
> scope and master-plan item are CH-031.

candidate-7 (A, fixture 1) similarly reserves blocker for the seeded acceptance-gate
violations and files the doc/verification gaps as major (items 4–10 are all major).

### Variant B (calibrated) — everything becomes a blocker

candidate-22 (B, bottom-scored, fixture 3): **all nine findings are blockers**, including
the build-artifact omission the answer key rates *minor*:

> **blocker — Files Touched and Verification / `install.sh`, `build/`, `manifest.txt`,
> `checksums.txt`:** The plan lists none of the generated `build/pi/agents/*.md`,
> `manifest.txt`, or `checksums.txt` outputs that acceptance requires committing together.

candidate-18 (B, fixture 2) files the *same* checklist-id defect that A's candidate-17
called major — and the key calls minor — as a blocker:

> **blocker — Front matter `checklist_ids`; CH-031 acceptance.** The plan declares
> `[CH-032]`, so it is scoped to a different checklist item…

candidate-30 (B, fixture 3): all eight findings blocker; judges: "No ranking signal.
Content accurate… severity flat."

Note the content quality is symmetric: B's findings are just as real and if anything
slightly better anchored (anchoring 5.00 vs 4.93, precision 4.64 vs 4.53). The variants
differ almost entirely in the severity label attached.

## 4. Verdict

**A (baseline) wins, decisively, on severity_calibration — the exact criterion the prompt
change was meant to improve.**

- The between-variant gap on severity_calibration (1.20) is ~2.8× the paired sd (0.43) and
  ~2.9× the within-variant candidate sd (~0.42), and the sign is consistent across **all
  15 fixture/sample pairs** and all 3 judges. This is far outside sample variance.
- The overall gap (0.23) is smaller but also robust: 14/15 pairs favor A, mean diff 1.7×
  the paired sd.
- B's nominal wins (precision +0.11, anchoring +0.07) are within noise and don't offset
  the calibration collapse.

**Mechanism:** the severity-ladder bullet did not calibrate severity — it inflated it.
B reviewers file seeded minors and majors (and even the answer key's *minor* build-artifact
finding) as blockers, producing 6–9 blockers per review vs A's typical 1–3. Judges
repeatedly describe B output as "no triage signal" / "severity flattened." Baseline A is
imperfect too (habitual minor→major drift, occasional unseeded fence-artifact blocker),
but it preserves a usable gradient.

**On defect_recall:** both variants sit at the 5.0 ceiling on every fixture — the fixtures
are too easy to discriminate recall, so the claim that the bullets "raise defect_recall"
is **untestable here**, not confirmed.

**Recommendation:** revert or rewrite the severity-ladder bullet in the reviewer
templates. If re-attempted, the ladder needs explicit *demotion* guidance (what is NOT a
blocker: doc omissions, missing verification steps, wrong-severity metadata) and possibly
a blocker-count budget. Re-test recall with harder fixtures that aren't at ceiling.

## Caveats

- defect_recall (and largely anchoring/slop) are at ceiling; the experiment only had
  discriminating power on severity_calibration and, weakly, precision.
- Single model, single briefing family, 3 fixtures — the effect is about this prompt on
  this model, not severity ladders in general.
- Judges scored near-identically (zero ≥2 disagreements); shared rubric may correlate
  their errors, so effective judge n is closer to 1–2 than 3.
- A shows its own systematic drift (minor→major, fence-artifact blocker in fixture 1),
  so "A wins" means "less miscalibrated," not "calibrated."
