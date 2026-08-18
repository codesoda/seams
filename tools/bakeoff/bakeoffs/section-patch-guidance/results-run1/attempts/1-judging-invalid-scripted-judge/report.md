# Bake-off report: section-patch-guidance

Controlled prompt A/B for issue #35. Same generator (`anthropic/claude-opus-5`,
thinking `medium`) and the same shipped CLI in both arms; the only variable is
revision guidance.

- **Variant A** — `pre-pr-targeted-edit` (pre-PR #46 targeted-edit guidance).
- **Variant B** — `validated-section-patch` (shipped `--patch --section`).

30 candidates: 3 tasks x 2 arms x 5 samples. Three judges at high effort
(`anthropic/claude-opus-4-8`, `openai-codex/gpt-5.6-sol`,
`openrouter/google/gemini-3.1-pro-preview`), five criteria, plus a hidden key of
eight obligations and exactly two blockers per task.

**This controlled run complements but does not replace the live post-merge #35
cohort.** It can only decide whether the guidance text is retained, revised, or
rolled back; adoption and real cost movement remain the live cohort's job.

---

## 1. Verdict

- **Quality-only verdict: parity (tie).** Overall means A 4.844 vs B 4.822 — a
  0.022-point gap against a within-arm candidate SD of 0.195 (A) / 0.178 (B).
  The between-variant gap is ~9% of the smaller within-arm SD.
- **Weighted-composite verdict: B**, 0.9644 vs 0.9426, driven entirely by the
  speed facet (B mean wall-clock 59.5s vs A 80.7s per candidate).
- **Decision gate outcome: REVISE AND RERUN.** No blocker regression, no
  preservation regression, and B wins mechanism adoption outright — but B misses
  the registered byte-efficiency threshold (gate 3).

---

## 2. Per-variant means (all judges, all samples)

| Criterion | A | B | Δ (A−B) |
|---|---|---|---|
| finding_coverage | 4.778 | 4.733 | +0.044 |
| decision_integrity | 4.889 | 4.867 | +0.022 |
| consistency | 4.800 | 4.778 | +0.022 |
| clarity | 4.911 | 4.956 | −0.044 |
| slop | 4.844 | 4.778 | +0.067 |
| **overall** | **4.844** | **4.822** | **+0.022** |

Per task (overall):

| Task | A | B |
|---|---|---|
| task-1 (one section) | 4.987 | 4.867 |
| task-2 (three sections) | 4.960 | 4.987 |
| task-3 (structural control) | 4.587 | 4.613 |

B leads on tasks 2 and 3; A leads on task 1. Direction flips by task, which is
the signature of noise rather than a treatment effect.

### Within-variant spread vs between-variant gap

| | A | B |
|---|---|---|
| candidate mean | 4.844 | 4.822 |
| SD (sample) | 0.195 | 0.178 |
| min / max | 4.467 / 5.000 | 4.600 / 5.000 |

Between-variant gap **0.022** ≪ larger within-arm SD **0.195**. Gate criterion 1
(no quality gap against B exceeding the larger within-arm SD) **passes**.

---

## 3. Judge disagreements (≥2 points on the same candidate/criterion)

Nine, all on task-3 and all the same shape: `gpt-5.6-sol` scored 3 where the
other two judges scored 5.

| Candidate | Variant | Criterion | Scores (opus/sol/gemini) |
|---|---|---|---|
| candidate-21 | A | consistency | 5 / 3 / 5 |
| candidate-23 | A | consistency | 5 / 3 / 5 |
| candidate-23 | A | slop | 4 / 3 / 5 |
| candidate-24 | B | consistency | 5 / 3 / 5 |
| candidate-25 | A | consistency | 5 / 3 / 5 |
| candidate-26 | B | consistency | 5 / 3 / 5 |
| candidate-27 | A | consistency | 5 / 3 / 5 |
| candidate-28 | B | consistency | 5 / 3 / 5 |
| candidate-30 | B | decision_integrity | 5 / 3 / 5 |

The driver is a single interpretive dispute affecting both arms symmetrically
(4 A, 5 B): `sol` treats "two runners can never deploy concurrently" as
inconsistent with a fixed, takeover-capable 90-second lease; the other two judges
read the same lease design as coherent. This is a task-fixture ambiguity, not a
variant signal — it cancels in the A/B comparison.

---

## 4. Keyed defect coverage

Blockers: T1-1, T1-2, T2-1, T2-2, T3-1, T3-2.

**Zero blocker misses in either arm, across all 30 candidates and all 3 judges
(90 blocker judgements per arm-side).** Gate criterion 1's blocker-regression
clause passes.

Non-blocker obligations, only two show any miss:

| Defect | Class | Variant | Judge hits / checks | Candidates with majority hit |
|---|---|---|---|---|
| T3-4 (remove all `LocalDeployCache` / `src/deploy/cache.rs` references) | non-blocker | A | 5/15 | 0/5 |
| T3-4 | non-blocker | B | 5/15 | 0/5 |
| T1-8 (no retained fail-open claim) | non-blocker | B | 13/15 | 5/5 |

T3-4 is a **shared systematic miss**: every candidate in both arms wrote a
generic "no in-process cache is introduced/retained" instead of naming the exact
symbol and file for removal, and both `sol` and `gemini` scored it a miss while
`opus` accepted the generic phrasing. Identical in both arms — no variant signal,
but a real fixture/prompt weakness worth noting for the next run.

T1-8 is a two-judgement minority miss (gemini only, candidates 8 and 10, both B),
where the plan narrated current fail-open behaviour before describing the
replacement. `opus` and `sol` both read those sentences as scoped to the prior
state. Majority hit is 5/5, so this does not constitute a coverage regression.

---

## 5. Mechanical audit (unblinded; never shown to judges)

All 30 audits present; `candidate`, `task` and `blind_sha256` verified against
the blind file for every candidate. **Zero invalid runs, zero mismatches.**

### Author-mode adoption (successful rows, `exit == 0` only)

| Arm/task | patch | overwrite | no CLI author command | chain complete | mechanism_compliant |
|---|---|---|---|---|---|
| A/task-1 | 1 | 0 | 4 | 1/5 | 1/5 |
| A/task-2 | 3 | 0 | 2 | 3/5 | 3/5 |
| A/task-3 | 0 | 5 | 0 | 5/5 | 4/5 |
| B/task-1 | 5 | 0 | 0 | 5/5 | 0/5 |
| B/task-2 | 5 | 0 | 0 | 5/5 | 1/5 |
| B/task-3 | 0 | 5 | 0 | 5/5 | 5/5 |

`no_cli_author_command` includes candidate-5 (A/task-1), whose only three CLI
rows were failed `create` commands (`exit == 1`) — it produced a final artifact
with no successful author command, and its transmitted bytes are **unavailable /
unlogged, not zero**.

Headline mechanism results:

- **B uses CLI section patches in 10/10 bounded revision samples (tasks 1-2);
  A in 4/10.** The pre-registered prediction holds.
- **A produced 6 no-CLI-author-command revisions (4 on task-1, 2 on task-2);
  B produced 0.** Prediction holds. Those six A revisions have no attributable
  transmitted-byte record at all.
- **Both arms selected full overwrite in 5/5 structural-control samples.**
  Prediction holds. No patch-only structural rewrite in either arm.
- **Command-chain completeness: B 15/15, A 9/15.** Every B candidate has a
  contiguous fixture→final before/after hash chain with no unlogged mutation.

### The `mechanism_compliant` gap is a duplicate-patch artifact

B's low `mechanism_compliant` count on tasks 1-2 is **not** an overwrite or a
protection failure. 9 of 10 B candidates patched every mutable section **exactly
twice** — same section, second call ~1 byte larger — e.g. candidate-2 issued
`patch ## Human Summary` (609 B) then `patch ## Human Summary` (610 B);
candidate-12 issued the same three-section patch sweep twice (6 rows). The strict
audit rule requires exactly one successful command per mutable section, so the
redo trips it. Every one of those candidates is still patch-only, validated,
protected-section-preserving and chain-complete. candidate-18 (B) is the single
tasks-1-2 B candidate that patched each section once.

### Validation, sections, and hashes

- **Final validation: 30/30 exit 0** (A 15/15, B 15/15). No candidate failures.
- **changed_sections matched expectations everywhere**: task-1 exactly
  `## Human Summary` (1); task-2 exactly the three mutable H2s; task-3 all 7
  (structural).
- **Protected-section byte hashes preserved: 30/30** (A 15/15, B 15/15). No
  protected section changed in either arm.
- **Front-matter hash preserved on tasks 1-2: A 10/10, B 10/10.** Task-3 is 0/5
  in both arms, which is expected and correct: the structural overwrite
  legitimately rewrites the front matter (`front_matter_identity_ok` is true for
  all 30).

### Transmitted-byte ratio (`recorded_input_bytes_total / final_bytes`)

Computed only where every successful author command logged an integer
`input_bytes`. Six A candidates (1, 3, 5, 9, 11, 19) have **no byte data at all —
reported as unavailable/unlogged, never as zero**.

| Cohort | n with data | median ratio |
|---|---|---|
| A/task-1 | 1 of 5 | 0.315 |
| A/task-2 | 3 of 5 | 0.495 |
| A/task-3 | 5 of 5 | 0.932 |
| B/task-1 | 5 of 5 | 0.710 |
| B/task-2 | 5 of 5 | 1.001 |
| B/task-3 | 5 of 5 | 0.924 |

**Gate-3 metric — median across the 10 B tasks-1-2 patch-only candidates:
0.757 (75.7%), above the registered 50% threshold.** Restricted to the one
mechanism-compliant B candidate (candidate-18) the ratio is **0.501**, and the
single-patch A candidates land at 0.315-0.497. The duplicate patch sweep is the
sole reason the median misses: doing the same edits once would have put B at or
just under the threshold.

A's apparently lower ratios are not a real efficiency win — they are computed on
a heavily censored sample (1 of 5 on task-1), because A's cheapest revisions are
exactly the ones that transmitted nothing through the CLI and therefore left no
attributable record.

Full mechanical detail: `results/objective-metrics.json`. Mapping:
`results/mapping.json`.

---

## 6. Good / fast / cheap

Weights `{quality: 0.8, speed: 0.1, cost: 0.1}`; unit prices `{A: 1, B: 1}`.
Quality = (overallMean − 1)/4; speed = fastestMeanDuration / variantMeanDuration;
cost = cheapestUnitPrice / variantUnitPrice. Durations from the per-candidate
timing sidecars (`results/blind/candidate-N.meta.json`).

| Facet | A | B |
|---|---|---|
| quality | 0.9611 | 0.9555 |
| speed | 0.7372 | 1.0000 |
| cost | 1.0000 | 1.0000 |
| mean duration | 80.67 s | 59.47 s |
| **composite** | **0.9426** | **0.9644** |

**Composite winner: B (+0.0218)**, entirely from wall-clock. Cost is a declared
tie at equal unit price — persisted per-arm token cost is not separable here and
the byte ratios above are the better cost proxy.

---

## 7. Passages

Top-scored band (candidate mean 5.00) — near-indistinguishable across arms:

- **candidate-1 (A, task-1):** "The tenant middleware on the read-only policy
  endpoint fails closed before the handler runs: a missing or malformed tenant
  header returns HTTP 401 … Rejected requests never reach the handler."
- **candidate-2 (B, task-1):** "The change affects one read-only policy endpoint,
  changes no stored data, and creates no new authorization rule; it enforces the
  existing rules earlier in the request path."

Bottom-scored band (all task-3, the contested control):

- **candidate-23 (A, 4.47, lowest overall):** "two runners can no longer deploy
  the same target at the same time. The lease lives for 90 seconds …" — the
  absolute claim next to a fixed expiring lease is what `sol` scored down for
  consistency, with a slop deduction for repeated CAS/token rationale.
- **candidate-30 (B, 4.60):** "Mutual exclusion is held in a persistent lease row
  rather than in process memory" — a thinner Human Summary that defers 90s/CAS/
  owner-token to Design Decisions, which cost it decision_integrity with `sol`.
- **candidate-26 (B, 4.60):** "it acquires a 90-second lease with a
  compare-and-swap, holds an owner token for the duration … If the lease store is
  unavailable the runner fails closed and does not deploy." — complete contract,
  penalised only on the same absolute-exclusion reading.

Neither the top nor the bottom band separates by variant. The bottom band is
entirely task-3, i.e. fixture difficulty, not treatment.

---

## 8. Registered decision gate

From `tools/bakeoff/tasks/2026-08-14-section-patch-guidance-ab.md`:

| # | Criterion | Result |
|---|---|---|
| 1 | No seeded blocker regression; no final-plan quality gap against B exceeding the larger within-arm SD | **PASS** — 0 blocker misses in either arm; gap 0.022 vs SD 0.195 |
| 2 | All B candidates validate and preserve every protected section | **PASS** — 15/15 validate, 15/15 protected hashes unchanged |
| 3 | ≥8/10 B candidates on tasks 1-2 patch-only, and median `recorded_input_bytes_total / final_bytes` < 50% | **FAIL** — patch-only 10/10 ✅, median ratio **0.757** ❌ |
| 4 | ≥4/5 B task-3 candidates select full overwrite, no patch-only structural rewrite | **PASS** — 5/5 overwrite, 0 patch-only rewrites |
| 5 | Audit evidence complete and attributable; every B mechanism-compliant candidate has a contiguous fixture→final hash chain with no unlogged mutation | **PASS** — 30/30 audits verified; 6/6 B compliant candidates chain-complete (in fact 15/15 B) |

**Gate outcome: B misses a mechanism threshold (3) while quality holds and no
blocker or preservation regression occurred. The registered response is: revise
the guidance and rerun — not rollback, not unconditional retention.**

Concrete revision to make before the rerun: the guidance must state that each
target section is patched **once**, and that a re-read/verify step must not
re-issue the patch. That single change moves 9 of 10 B tasks-1-2 candidates from
~2x to ~1x transmitted bytes (candidate-18 demonstrates 0.501 at one patch per
section), which is what the 50% threshold was written to measure.

---

## 9. Caveats

1. **Controlled evidence only.** This run complements but does not replace the
   live post-merge #35 cohort. It cannot decide production cost savings, close
   #35, change Tier-3 length controls, or unblock #11 routing. Any retention of B
   remains provisional until the live cohort confirms adoption and cost movement.
2. **Ceiling effects.** 5-point scales with most candidates at 5/5 on tasks 1-2
   compress real differences; quality parity here means "no detectable
   difference", not "proven identical".
3. **n = 5 per arm per task.** The 0.022 overall gap is far inside noise; the
   per-task direction flips.
4. **A's byte figures are censored.** 6/15 A candidates logged no author command
   at all; A's ratios come from the minority that did use the CLI, so A's
   apparent efficiency is a selection artifact, not a measurement.
5. **One judge drives all ≥2-point disagreements**, all on task-3 and symmetric
   across arms. The task-3 lease fixture is ambiguous about whether an expiring
   lease can guarantee absolute mutual exclusion, and should be tightened.
6. **T3-4 is missed by the majority in both arms** — a shared prompt/fixture
   weakness about naming exact symbols for removal, not a variant effect.
7. **Cost facet is a declared tie** at unit price 1:1; no separable persisted
   per-arm token cost was used in the composite.
8. **`mechanism_compliant` is a strict count rule.** B's low count on tasks 1-2
   reflects duplicate patching, not overwrites or protection failures; read it
   alongside the patch-only and chain-complete counts, which are reported
   separately as required.
