# SEAMS Optimization Plan — faster, cheaper, higher quality

Review of the SEAMS prompts and process with a prioritized set of optimizations.
Grounded in the current state of `template/pi/agents/*`, `template/shared/*`,
`template/config/*`, and `bin/seams.sh`.

## Already optimized (this session — do not re-propose)

- **Conciseness pass** on plan/report artifacts + shared partials (caveman prose).
- **Tier-proportional depth** — Tier 1/2 plans/reports stay short; Tier 3 full.
- **Self-contained baked agents** — shared partials + project config inlined at
  build time (`build.sh` → `seams build`), no runtime symlink/read dependency.
- **Coordinator lean-out** — 744 → 276 lines; orchestration only, no specialist
  field schemas.
- **1h prompt-cache retention** (`PI_CACHE_RETENTION=long` in `seams run`) — large
  baked system prompts pay a cache write once/hour, not per launch.
- **Dead-code removal** — `promptly.sh`, `setup.sh` shim, broker `prompts/agents`.

What follows is the *remaining* opportunity set.

## Baseline facts (evidence the plan builds on)

- **Model assignment** (`template/pi/agents/*` front matter):
  - opus-4-8 (expensive): `coordinator`, `seam-planner`, `source-planner`
  - gpt-5.5 (mid): `seam-implementer`, `seam-plan-reviewer`, `seam-report-reviewer`,
    `seam-reporter`, `source-plan-reviewer`
  - haiku-4-5 (cheap): `seam-verifier`, `seam-e2e-verifier`, `seam-github`
- **Cost/latency hot path** = the two iterate-until review loops (plan review,
  report review) in `seams-process.md` Phases A/B. Each round is a full
  opus/gpt-5.5 turn over the artifact + code.
- **Per-seam ceremony is fixed regardless of tier**: plan → plan-review → implement
  → verify → report → report-review → commit. Even Tier 1 docs changes pay it.
- The `Agent` tool **accepts a per-call `model` override** (verified in
  `pi-subagents/src/invocation-config.ts`) — so the coordinator can pick the model
  per launch.

---

## A. Higher quality

### A1. Fix stale dispatch/broker references (defect — quick win) ⭐
The broker runtime is gone, but config still instructs the old model, and it gets
**baked into agents**:
- `template/config/_verification.md:3,6` — "Send a `run_verification` dispatch to
  the test-runner… Listen for `verification_result`" + a dispatch JSON example.
  Baked into `seam-verifier`.
- `template/config/_review.md:7` — "The reviewer agent reviews **via dispatch**."
  Baked into the reviewers.

Impact: agents are told to use a comms model that no longer exists. Fix to the
subagent model (the coordinator launches `seam-verifier`; results return as the
agent's final message). **Low effort, clear correctness win.**

### A2. Generic template config defaults
`template/config/*` defaults are **cadence-specific** (cargo, `cadence-*` crates,
bugatti, FTUE). For any non-cadence project the shipped defaults are wrong until
overridden. A `config-generic-bak/` already exists — finish it: ship
project-agnostic defaults as the template, keep the cadence config as an
`examples/` override. Improves out-of-box quality and makes the template reusable.

### A3. Continue trimming over-specification (bitter lesson)
The format/template docs still hand-encode a lot the model can infer. Keep the bar
"leave zero architecture decisions for the implementer," but prune restated
guidance and prescriptive phrasing where a capable model needs only the contract.
Lower priority; diminishing returns after this session's passes.

---

## B. Faster (latency)

### B1. Cut review rounds (the dominant latency) ⭐
Plan-review and report-review are iterate-until loops; round count is the lever.
The planner already self-reviews against the reviewer's checks and the reviewer is
told to front-load all findings. Next step: have the planner emit a **structured
self-review checklist** (the reviewer's exact checks, each marked + evidenced) so
the reviewer *verifies* rather than re-derives — fewer "you missed X" rounds.
Target: converge in 1 round, not 2–3.

### B2. Pipeline planning with implementation
Today the coordinator carves seam N, fully ships it, *then* plans N+1
(`seams-process.md` is strictly sequential). For **independent** next seams, launch
`seam-planner` for N+1 (background) while `seam-implementer` works on N — taking
the plan phase off the critical path. Gate: only when N+1 doesn't depend on N's
diff. The coordinator already supports background agents; this is an orchestration
rule change.

### B3. Tier-1 fast lane
Trivial docs/config/test-only seams pay the full plan→review→report→review
ceremony. Add a fast lane: for Tier 1, a single combined review (plan+diff
together) and a lighter report, still gated by reviewer approval. Cuts a full
round-trip on the most frequent, lowest-risk seams. Risk: must still catch
"actually Tier 2/3" — keep the reviewer's tier-classification check.

### B4. Overlap verification with reporting
Run slow-path verification (bugatti/full suite) in the background while the
reporter drafts; fold results in when they land. Partially specified already;
make it explicit in the coordinator flow.

---

## C. Cheaper (token cost)

### C1. Tier-adaptive model selection ⭐ (biggest cost lever)
opus planning dominates cost. Use the `Agent` tool's `model` override so the
coordinator launches:
- `seam-planner` / `seam-plan-reviewer`: a cheaper model (e.g. sonnet) for **Tier
  1/2**, opus/gpt-5.5 only for **Tier 3**.
- Keep `source-planner` on opus (whole-plan reasoning, once per session).

Most seams are Tier 1/2, so this is a large recurring saving with little quality
risk (Tier 3 — the risky work — keeps the strong models, and cross-model
adversarial review stays intact). Requires the coordinator to know the tier *before*
launching the planner; bootstrap with a cheap pre-classification or default Tier 3
→ opus and downgrade on the reviewer's tier call.

### C2. Fewer review rounds = fewer tokens
Same mechanism as B1; every avoided round is a full artifact+code turn saved.
Counts as both a latency and a cost win.

### C3. Caching — done
1h retention already in place; within-repo relaunches and cross-repo
(config-free coordinator; OpenAI-prefix-cached specialists) covered. No further
action beyond keeping config last in the baked prompt (already the layout).

---

## D. Process-level

### D1. Batch trivial Tier-1 changes
Allow one seam to bundle several truly trivial, same-theme Tier-1 edits (e.g. a
sweep of import fixes) instead of one seam each — reduces fixed per-seam overhead.
Guard against scope creep with the existing smallest-slice discipline.

### D2. Formalize learning capture
Config files are already "living docs." Add a lightweight retro step: when the
human corrects a process gap, append the rule to the relevant `_config` partial so
future sessions inherit it. Compounds quality over time.

---

## Prioritized roadmap

| Pri | Items | Why first |
|-----|-------|-----------|
| **P0 (now)** | A1 | Correctness defect; low effort |
| **P1** | C1, B1/C2, B3 | Biggest cost + latency levers; moderate effort |
| **P2** | B2, A2 | High value, more design/testing |
| **P3** | B4, D1, D2, A3 | Incremental / compounding |

## Risks & cautions

- **Tier-adaptive models (C1):** a weaker model on Tier 1/2 plans could lower
  quality — mitigate by keeping the adversarial reviewer and routing anything the
  reviewer re-tiers to Tier 3 back onto the strong model.
- **Pipelining (B2):** dependency mis-detection → rework. Only pipeline provably
  independent seams; fall back to sequential on any doubt.
- **Tier-1 fast lane (B3):** don't erode the gate that catches mis-tiered work.
- **Generic config (A2):** keep the cadence config available as an example so the
  current consumer isn't regressed.

## Out of scope / non-goals

- A live end-to-end `pi` session validation (orchestration against real models)
  remains the one unverified path; it's a *validation* task, not an optimization,
  but should precede shipping any orchestration change (B2, B3, C1).
