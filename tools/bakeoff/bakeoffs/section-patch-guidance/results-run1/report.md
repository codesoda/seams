# Bake-off report: `section-patch-guidance`

**Experiment**: controlled prompt A/B for issue #35.
**Single variable**: revision guidance only.
A = pre-PR #46 targeted-edit guidance. B = shipped validated `--patch --section`
guidance. Same generator (`anthropic/claude-opus-5`, thinking `medium`), same
shipped CLI, same fixtures, same tasks, 5 samples per arm per task (30
candidates).

**Judges** (blind, plan text only, no audit exposure), all three required and
all present:

- `anthropic/claude-opus-4-8` (high)
- `openai-codex/gpt-5.6-sol` (high)
- `openrouter/google/gemini-3.1-pro-preview` (high)

**Verdict: `revise` — B is retained provisionally, its guidance must be revised
and the mechanism arm rerun.** Quality is at parity, mechanism attribution is
decisively better under B, but registered gate condition 3 fails on transmitted
bytes.

---

## 1. Unblinding and audit identity

All 30 mechanical audits were read only after judging completed. No audit data
was exposed to any judge.

| Check | Result |
| --- | --- |
| Audits present | 30/30 |
| `audit.candidate` matches mapping | 30/30 |
| `audit.task` matches mapping | 30/30 |
| `audit.blind_sha256` == SHA-256 of the judged blind file | 30/30 |
| `audit.final_sha256` == blind file hash | 30/30 |
| Cross-check against `prejudge-validation.json` (blind hash, task, sample, audit-file hash) | 30/30 |
| Identity errors | none |

No missing or mismatched audit. The run is valid.

## 2. Mechanical aggregate (audit data, not judge output)

Full detail: `results/objective-metrics.json`. Only command rows with `exit == 0`
are counted as successful author commands.

### Author mechanism by arm

| Metric | A (targeted edit) | B (section patch) |
| --- | --- | --- |
| Successful `patch` commands | 10 | 37 |
| Successful `overwrite` commands | 6 | 5 |
| Candidates with **no CLI author command** | **5/15** (c1, c3, c9, c11, c19) | **0/15** |
| Candidates whose only author commands failed | 1/15 (c5) | 0/15 |
| `command_chain_complete` | **9/15** | **15/15** |
| `mechanism_compliant` (strict: exactly one command per expected mutable section, or exactly one overwrite) | 8/15 | 6/15 |
| Final validation exit 0 | 15/15 (100%) | 15/15 (100%) |
| Protected-section hashes unchanged | 40/40 | 40/40 |
| Front-matter hash preserved (tasks 1–2) | 10/10 | 10/10 |

`command_chain_complete` and `mechanism_compliant` are reported separately by
design. B is perfect on chain completeness and attribution; it is *not* strictly
mechanism-compliant on tasks 1–2 for a different reason, see §3.

### Bounded-revision adoption (tasks 1–2, 10 candidates per arm)

| | A | B |
| --- | --- | --- |
| Patch-only candidates (patch used, no overwrite) | 4/10 | **10/10** |
| No-CLI-author-command candidates | 5/10 | 0/10 |
| Candidates with integer-logged input bytes | 4/10 | 10/10 |
| Byte data unavailable/unlogged | **6/10** | 0/10 |

Pre-registered prediction "A produces more no-CLI-author-command revisions than
B on tasks 1–2" is confirmed (5 vs 0). Prediction "B uses section patches in at
least 8/10 bounded samples" is confirmed (10/10).

### Structural control (task 3)

| | A | B |
| --- | --- | --- |
| Candidates selecting full overwrite | 5/5 | 5/5 |
| Patch-only structural rewrites | 0 | 0 |
| Complete command chains | 5/5 | 5/5 |

Prediction "both arms select overwrite in at least 4/5 structural samples" is
confirmed. One A candidate (c23) issued two overwrites and is therefore not
strictly compliant.

### Recorded input bytes

Missing rows are reported as **unavailable/unlogged**, never as zero.

| Cell | Median `recorded_input_bytes_total` | Median `final_bytes` | Median ratio | Coverage |
| --- | --- | --- | --- | --- |
| A task-1 | 616 | 1866 | 0.315 | 1/5 candidates logged |
| A task-2 | 755 | 1524 | 0.495 | 3/5 logged |
| A task-3 | 5418 | 5814 | 0.932 | 5/5 logged |
| B task-1 | 1475 | 2078 | 0.710 | 5/5 logged |
| B task-2 | 1543 | 1542 | 1.001 | 5/5 logged |
| B task-3 | 4790 | 5186 | 0.924 | 5/5 logged |

A's low tasks-1/2 ratios are **not** a like-for-like win: they are computed over
the 4/10 A candidates that used the CLI at all. The other 6 mutated the plan
with no attributable command, so their transmitted bytes are unmeasurable.

## 3. Why B misses the byte threshold

Every B tasks-1/2 candidate except `candidate-18` patched each target section
**twice** — a draft pass followed by a refinement pass over the same section
(hash chain confirms both passes mutated the file; no no-ops, no failures).
Examples:

- `candidate-2` (task-1): `--patch --section "## Human Summary"` twice, 609 + 610 bytes.
- `candidate-12` (task-2): three sections patched, then the same three patched again (6 commands, 1543 bytes).
- `candidate-18` (task-2): one patch per section, 3 commands, ratio **0.501**.

This doubles transmitted bytes and is the sole reason the strict
`mechanism_compliant` flag is 0/5 (task-1) and 1/5 (task-2) for B, despite
correct sections, correct protected-section preservation, and complete chains.
The defect is in the guidance's revision loop, not in the patch mechanism: the
guidance does not require composing the final section body once before calling
the CLI.

## 4. Judge aggregate

### Criterion and overall means by arm

| Criterion | A | B | B − A |
| --- | --- | --- | --- |
| finding_coverage | 4.778 | 4.756 | −0.022 |
| decision_integrity | 4.800 | 4.800 | 0.000 |
| consistency | 4.800 | 4.800 | 0.000 |
| clarity | 4.978 | 4.978 | 0.000 |
| slop | 4.844 | 4.822 | −0.022 |
| **overall** | **4.840** | **4.831** | **−0.009** |

By task (overall): task-1 A 5.000 / B 4.960; task-2 A 5.000 / B 5.000;
task-3 A 4.520 / B 4.533.

### Within-arm spread vs arm gap

- sd(A) = 0.244, sd(B) = 0.221, larger within-arm sd = **0.244**.
- Arm gap = **−0.009**, i.e. **3.6%** of the larger within-arm sd.
- Ranges overlap almost completely: A [4.40, 5.00], B [4.47, 5.00].

The arms are indistinguishable on final-plan quality. Prediction "final-plan
finding coverage is parity" is confirmed.

### Seeded-defect coverage (majority of 3 judges)

| Arm | task-1 | task-2 | task-3 | all |
| --- | --- | --- | --- | --- |
| A | 40/40 (1.00) | 40/40 (1.00) | 35/40 (0.875) | 115/120 (0.958) |
| B | 40/40 (1.00) | 40/40 (1.00) | 35/40 (0.875) | 115/120 (0.958) |

Identical coverage. The only systematic miss is **T3-4** (explicitly retiring
`LocalDeployCache` / `src/deploy/cache.rs`), missed by all 5 candidates in both
arms — a shared planner blind spot on the structural task, not a guidance
effect. **No blocker regression in either arm**: every candidate hits both
pinned blockers for its task under majority vote.

### Judge disagreements (spread ≥ 2)

17 criterion-level disagreements, **all on task-3** (candidates 21, 23, 24, 25,
26, 27, 28, 30), and all driven by one judge: `openai-codex/gpt-5.6-sol` scored
`decision_integrity`/`consistency` 3 where the other two scored 5, penalising
the tension between an absolute "two runners can never deploy at once" summary
and the accepted >90 s lease-takeover risk, plus the unhit T3-4. The
disagreements are split near-evenly across arms (A: c21, c23, c25, c27 → 9
instances; B: c24, c26, c28, c30 → 8 instances), so they do not bias the arm
comparison.

## 5. Timing and cost

| | A | B |
| --- | --- | --- |
| Mean generation wall time | 80.67 s | **59.47 s** |
| Median | 62 s | 59 s |
| Range | 43–160 s | 44–75 s |
| Total | 1210 s | 892 s |

B is faster on average and much tighter in variance (A's tail reaches 160 s).

**Cost**: both arms use the identical model and effort at `unitPrice` 1.0, so
per-candidate price is parity by construction. Persisted per-arm token cost for
the valid generation run is **not available** in the results tree (only the
identity gate, $0.35722925 / 67,014 tokens, and the preserved invalid judging
attempt record are persisted). Cost is therefore scored as parity with that
caveat, not measured.

## 6. Weighted composite `{quality: 0.8, speed: 0.1, cost: 0.1}`

Quality = arm overall mean / 5. Speed = fastest-arm mean wall time / arm mean
wall time. Cost = 1.0 both arms (declared parity, see caveat).

| Arm | quality | speed | cost | **composite** |
| --- | --- | --- | --- | --- |
| A | 0.9680 | 0.7372 | 1.000 | 0.9481 |
| B | 0.9662 | 1.0000 | 1.000 | **0.9730** |

**Composite winner: B**, driven entirely by the speed term; the quality term is
a statistical tie.

## 7. Registered decision gate

Gate from `tools/bakeoff/tasks/2026-08-14-section-patch-guidance-ab.md`.

| # | Condition | Result |
| --- | --- | --- |
| 1 | No seeded blocker regression; no quality gap against B exceeding the larger within-arm sd | **PASS** — 0 blocker misses in both arms; gap −0.009 vs sd 0.244 |
| 2 | All B candidates validate and preserve every protected section | **PASS** — 15/15 validate exit 0; 40/40 protected sections unchanged; 10/10 front matter preserved |
| 3 | ≥8/10 B tasks-1/2 candidates use only successful section patches **and** median `recorded_input_bytes_total / final_bytes` < 50% | **FAIL** — adoption 10/10 passes, but median ratio **0.757 ≥ 0.50** |
| 4 | ≥4/5 B task-3 candidates select full overwrite, no patch-only structural rewrite | **PASS** — 5/5 overwrite, 0 patch-only rewrites |
| 5 | Audit evidence complete and attributable; every B mechanism-compliant candidate has a contiguous fixture-to-final chain with no unlogged mutation | **PASS** — 0 identity errors; 15/15 B chains contiguous; all 6 B compliant candidates chain-complete |

**Gate outcome: 4/5 pass, condition 3 fails on a mechanism threshold while
quality holds.** The registered rule for exactly this case is: *"If B misses a
mechanism threshold but quality holds, revise the guidance and rerun."*
Rollback is not warranted — there is no blocker or preservation regression, and
B strictly dominates A on evidence attribution (15/15 vs 9/15 complete chains;
0 vs 5 unattributable revisions).

### Required revision before rerun

Amend `template/pi/agents/seam-planner.md` and
`template/shared/edit-discipline.md` so the revision loop composes the final
body of each target section **once** and issues exactly one
`plan --patch --section` per changed section. `candidate-18` demonstrates the
target behaviour (3 commands, ratio 0.501); eliminating the duplicate refinement
pass should roughly halve transmitted bytes and bring the tasks-1/2 median
comfortably under 50%.

## 8. Scope limits

- This is a **controlled synthetic result**. It complements but **does not
  replace** the live post-merge #35 cohort. B is retained only provisionally
  until that cohort confirms real adoption and cost movement.
- The run does not close #35, does not decide production cost savings, does not
  change Tier-3 length controls, and does not unblock #11 routing.
- A's tasks-1/2 byte ratios are computed over a minority of candidates and are
  not comparable to B's full-coverage ratios.
- Per-arm generation token cost is unavailable; cost parity is declared from
  identical model/effort/unit price, not measured.
- Quality differences at this ceiling (both arms ≈4.84/5, saturated on tasks
  1–2) have little discriminating power; the informative signal here is
  mechanical, not judgemental.
- T3-4 is missed by 10/10 task-3 candidates in both arms; that is a planner
  content gap worth a separate fix, independent of this A/B.

## 9. Artifacts

- `results/report.md` (this file)
- `results/mapping.json` — unblinded candidate → variant/task/sample with verified blind hashes
- `results/objective-metrics.json` — mechanical audit aggregate (audit data, not judge output)
