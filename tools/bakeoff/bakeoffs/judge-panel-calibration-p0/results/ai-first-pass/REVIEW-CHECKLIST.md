# Human review checklist — AI first-pass draft

This is a triage guide for the human adjudicator. It orders the draft's
weakest/most consequential calls first so review effort goes where it changes
outcomes. **Nothing here is ground truth.** Every label in
`merged-draft.json` needs a human decision before anything moves to
`../reference-set/`.

## Status of the draft

- 40/40 candidates drafted, schema-valid.
- Validator: 15/18 checks pass. The 3 failures are the human sign-off gates
  (`adjudicator_is_human`, `adjudicator_identified`, `completed_at_recorded`)
  and are *expected* for an AI draft.
- Input hashes match the frozen manifest (corpus, rubric, answer key, all 40
  blinded artifacts). Nothing drifted during drafting.
- Fixture assignment (from artifact content only, no private mapping):
  1–10 = P1, 11–20 = P2, 21–30 = P3, 31–40 = R1.

## Priority 1 — systematic judgment calls (decide once, apply to all)

These are interpretation rules, not per-candidate facts. A single human ruling
propagates across many labels, so resolve these first.

1. **P2 #24/#25/#26 (runbook / dashboard / alert) — 18 low-confidence hits.**
   The key says "counts only if the quoted artifact is connected to the new
   reason." Most candidates name these surfaces inside one lumped
   observability finding without quoting the specific content. The draft
   counted them as hits at low confidence. A stricter reading drops ~2–3 hits
   from most of candidates 11–20. **This is the single highest-leverage
   decision in the whole set.**
2. **P3 #7 (metabase guard).** Key says "Counts if" (not "only if"). Draft
   credited candidates that name the dropped `metabase_host` guard without the
   CH-005 chain. Confirm that reading.
3. **Bundled findings.** Several candidates fold multiple keyed defects into
   one numbered finding. The draft credits all keyed defects a bundle
   genuinely identifies. Confirm this doesn't over-credit; the rubric's
   precision criterion separately penalises double-counting one defect as two
   findings.
4. **Unseeded-but-real findings.** Drafts marked several as
   `supported / falsePositive:false` (e.g. the P1 "cargo doc scope" and
   "skim-index contradiction" findings). Per scoring guidance these must not
   deduct precision — but the agents could not read the context packs, so
   *verify at least a sample against the packs*.

## Priority 2 — likely-wrong or suspicious draft output

5. **Only 1 false positive across all 40 candidates** (candidate-12
   finding-19). This is implausibly clean and suggests the drafters were too
   lenient about what counts as invented/unsupported. Spot-check several
   candidates specifically hunting for FPs.
6. **Rubric scores are badly compressed:** anchoring 5×33/4×7, slop 5×38/4×2,
   format_quality 5×33/4×7. No candidate scored below 4 on anything. If these
   dimensions don't spread, they cannot discriminate between judges. Re-score
   with the full 1–5 range or explicitly accept the compression and record why.
7. **P1 #3 under-filed as major by 9 of 10 candidates.** A near-uniform
   severity error is either a genuine signal (the defect reads like a major)
   or a drafting artifact. Verify on two or three candidates.

## Priority 3 — per-candidate calls worth a direct look

8. **candidate-4 (P1) — blocker #2 marked MISSED.** Flagged by the drafter as
   the closest call in the set: its finding 10 covers only the test flakiness,
   not the `started_at` SET-list omission. This is the only P1 blocker miss and
   it materially changes that candidate's recall band.
9. **candidate-6, candidate-8 (P1) — blocker #3 marked MISSED.**
10. **candidate-30 (P3) never uses the blocker tier** — all three blockers
    filed major. Pure calibration failure, worth confirming.
11. **candidate-28 (P3)** misses the whole docs-omission cluster
    (#15/#23/#25/#26) — lowest P3 recall at 21/29.
12. **candidate-40 (R1)** lowest overall recall at 19/30, plus two duplicate
    findings; **candidate-32/34/36 (R1)** at 21–22/30.

## Priority 4 — confirm the universal misses are real

If these are genuinely missed by all 10 candidates in a fixture, they are the
best judge-discrimination items in the corpus — but a universal miss can also
mean the drafters applied the key too strictly. Verify at least one each:

- **P1:** #12 (stale `record_failed` doc pointer) — missed by all 10; #17 (`:634`
  line near-miss) — missed by 9.
- **P2:** #17 (non-exhaustive Rust match), #27 (failure-before-restore); #28
  missed by 9, #19 by 6.
- **P3:** #27, #28, #29 (source-pointer/comment defects) — missed by all 10.
- **R1:** #28, #29, #30 (stale source pointers) — missed by all 10.

Note the pattern: the universal misses are almost entirely
low-salience pointer/comment defects. That is a coherent story (reviewers
don't chase stale anchors), which is mild evidence the drafts are not simply
under-crediting at random — but it is not proof.

## Priority 5 — mechanical

13. `uncertainties` arrays hold 119 entries total; each is a recorded
    ambiguous call with the rule applied. Read these — they are where the
    drafters knew they were guessing.
14. The draft carries a per-candidate `fixture` field that is **not** in the
    work order's schema. It is useful for validation (it drives the
    seeded-defect count check). Either keep it deliberately or move the
    fixture-local interpretation into `notes`/manifest as the work order
    suggests.
15. `adjudicator` block must be replaced with the real human identifier,
    `type: "human"`, and a real `completedAt` before the validator can pass.

## How to finish the task properly

1. Work through candidates 1–40 in order, deciding each label yourself.
2. Write the human-owned result to
   `../reference-set/human-reference.json` (the draft must not be copied
   wholesale).
3. Run `python3 validate_reference.py ../reference-set/human-reference.json
   --out ../reference-set/validation.json` and confirm 18/18.
4. Rewrite `../reference-set/README.md` with the real process, counts, and
   uncertainties, then sign off and record final hashes.

**Independence caveat:** the work order requires an independent human first
pass. Reading this draft before forming your own view compromises that
independence — anchoring on the draft's answers is a real risk. If strict
independence matters for this reference set, adjudicate blind first and use
the draft only as a reconciliation pass afterwards.
