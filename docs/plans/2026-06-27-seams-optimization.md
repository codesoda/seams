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

### A1. Fix stale dispatch/broker references (defect — quick win) ✅ DONE

*Done: `2475287` (dispatch → subagent model in `_verification.md`/`_review.md`) +
`b40a826` (stale `ai-barometer` → `cadence` naming). Original note below.*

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
opus planning dominates cost (it runs on every seam, most of which are Tier 1/2).
The `Agent` tool accepts a per-call `model` override (verified in
`pi-subagents/invocation-config.ts`), so the coordinator can pick the model per
launch while agent files keep their pinned default.

**Mechanism — planner-driven tier downgrade** (the tier decision is made by the
*strong* model first, then only the bulk work is downgraded):

1. Coordinator launches `seam-planner` on its **default (strong) model** (opus).
2. The strong planner does discovery and **classifies the tier first**:
   - **Tier 3** → continue on the strong model, write the full plan, return
     `seam_plan`. One pass, correct model, no relaunch.
   - **Tier 1/2** → **exit early** with a `tier_downgrade` result
     `{tier, rationale, discovery_notes}` and **no plan body**.
3. On `tier_downgrade`, the coordinator **relaunches `seam-planner` with
   `model: <cheap>`** (e.g. sonnet), handing over the `discovery_notes` so it
   skips re-discovery, and it writes the full Tier 1/2 plan cheaply.

Why this ordering: tier mis-classification is the riskiest error (a cheap model
under-tiering a behavior change). Here the **strong** model owns that call — and it
is cheap because the planner exits right after classifying. The cheap model only
does the low-risk bulk plan-writing, with discovery handed to it. Tier 3 stays
strong end-to-end.

**Producers cheap, critics strong.** Downgrade only producer agents; keep the
adversarial reviewers on their strong models at every tier so the gate never
weakens. By the time we implement/report the tier is known, so the coordinator can
apply the same Tier-1/2 `model` override to `seam-implementer` / `seam-reporter`
with no extra round-trip. `source-planner` stays on opus (whole-plan reasoning,
once per session). `seam-verifier`/`seam-e2e-verifier`/`seam-github` are already
haiku.

**Backstops (same outcome either way):** (a) the planner self-classifies on the
strong model; (b) if it ever under-tiers and writes a cheap plan, the strong
reviewer critiques the tier and bounces it → coordinator escalates the relaunch to
strong. Every Tier-3 plan ends up authored by the strong model.

**Exact changes:**
- `seam-planner.md`: front-matter `model:` stays the **strong** default; add a
  rule "classify the tier after discovery; Tier 1/2 → return `tier_downgrade`
  (tier + rationale + discovery notes), do not write the body; Tier 3 → write the
  full plan"; define the `tier_downgrade` early-exit schema.
- `coordinator.md` (Phase A): launch `seam-planner` (strong); on `tier_downgrade`
  relaunch with `model: <cheap>` + `discovery_notes`, then proceed with the
  returned `seam_plan`; on a direct `seam_plan` proceed (it was Tier 3). Optionally
  apply the Tier-1/2 producer override to `seam-implementer`/`seam-reporter`.
- *(optional)* `template/config/_models.md`: project-configurable `{strong, cheap}`
  map baked into the coordinator, so model IDs aren't hardcoded in the prompt.

**Validation first:** confirm in a live session that (a) the `Agent` `model`
override takes effect per launch, (b) the early-exit + `discovery_notes` handoff
works, (c) the strong model classifies tier reliably. C1 ships after the live run.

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
| ~~P0~~ ✅ | A1 (+ naming cleanup) | Done — `2475287`, `b40a826` |
| **P1 (next)** | **live validation run**, then C1, B1/C2, B3 | Biggest cost + latency levers; C1 spec ready (see C1) |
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
