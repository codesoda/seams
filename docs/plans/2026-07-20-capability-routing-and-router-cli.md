---
artifact: master_plan
issue: gh-11
title: "Capability routing: multi-backend router CLI, model registry, and shadow-mode SEAMS integration"
created_by: design-session-research
created_at: "2026-07-20"
---

# Capability routing: multi-backend router CLI, model registry, and shadow-mode SEAMS integration

- **Issue:** [codesoda/seams#11](https://github.com/codesoda/seams/issues/11) — SEAMS-aware
  capability routing and router fine-tuning pipeline.
- **Date:** 2026-07-20
- **Goal in one line:** use the most appropriate model for each dispatched
  step — top of the quality ↔ speed ↔ spend frontier relative to the value the
  step creates — without ever letting a router weaken a tier gate.
- **Verified against:** `router/src/main.rs` (Supra-51M pinned @ `d65abde5`),
  `template/pi/agents/*.md` frontmatter, `bin/seams.sh` (`cmd_render`,
  `bake_agents`, `setup_config`), and real run artifacts under
  `~/projects/cadence/.worktrees/{gh-909,gh-1001,gh-1039,gh-1047}/.seams`.

## Research base (what this plan is grounded in)

Everything below was verified in this design session; citations are inline
where a decision depends on them.

**Current state of the repo:**

- `router/` is a single-file Candle CLI hardcoded to
  `SupraLabs/Supra-Router-51M` (CPU f32, greedy decode, prompt
  `Task: {task}\nAnalysis: `, free-text output). No backend abstraction, no
  JSON output, no config. It is referenced nowhere else in the repo
  (not in `manifest.txt`, `AGENTS.md`, or docs).
- Model choice today is **100% static YAML frontmatter** in
  `template/pi/agents/*.md` (`model:`, `thinking:`, `tools:`), carried
  verbatim through `build/pi/agents/` into `.pi/agents/`. `seams run` reads
  frontmatter into pi flags. The coordinator is *prompt-forbidden* from
  choosing models ("Each agent's model/thinking/tools are pinned in its own
  front matter; you don't set those" — `coordinator.md` ~line 58).
- **pi-subagents runtime override (verified in
  `~/projects/pi-subagents/src`):** the Agent tool accepts per-call `model`
  (exact `provider/id` or fuzzy) and `thinking` (`off…xhigh`) params
  (`index.ts:826-836`), resolved via `model-resolver.ts`. **Precedence
  caveat** (`invocation-config.ts:27-29`): agent-frontmatter values win —
  `agentConfig?.model ?? params.model` — so per-call overrides are silently
  ignored for any role that pins `model:`/`thinking:` in frontmatter. If
  *neither* is set, the subagent inherits the parent's model
  (`model = ctx.model`, `index.ts:983`). Runtime routing therefore requires
  unpinning frontmatter for routed roles and *always* passing explicit
  params. Caller-supplied out-of-scope models hard-error against the user's
  `enabledModels` scope (`index.ts:994-1017`) — a free guardrail.
- Current assignments (the implicit routing table we are replacing):
  planners → `claude-fable-5`; implementer + plan reviewers →
  `gpt-5.6-sol`; report reviewer → `gpt-5.5`; coordinator + reporter →
  `claude-sonnet-5`; verifiers, github, all support-* → `claude-haiku-4-5`.
- `_tiers.md` / `_verification.md` contain **zero model language**. Tiers
  govern human gating and verification policy only — exactly the separation
  issue #11 demands. Keep it that way.
- `seams setup` (`setup_config`, `bin/seams.sh` ~559) already symlinks
  *project-only config files that have no template counterpart* into
  `.seams/config/`. A new routing config file flows through with no CLI
  change. `{{@config/...}}` expansion, however, only serves prompt *bodies* —
  frontmatter is never templated, so dynamic model selection needs a new
  mechanism (Phase 4).

**Run-artifact evidence (cadence worktrees):** 4 sessions, 33 seam plans
(3× Tier 1, 6× Tier 2, 24× Tier 3), 30 reports, ~350 digest-bound ledger
events. At dispatch time a router can reliably see: role/stage, `tier` +
`tier_rationale` + `risk_flags[]`, `expected_files[]` (→ language mix,
breadth), `title/description/key_points`, `depends_on[]`, `seam_kind`, and
attempt count (ledger `changes_requested` per digest). Outcome labels exist:
review rounds per artifact (gh-1001 averaged ~2 plan-review rounds per
approved seam), verification exit codes in evidence logs, human gate
outcomes, terminal commit/handoff records. **Gap:** no artifact records which
*model* produced anything, nor tokens/cost/latency — the ledger `source` is
role+timestamp only. Route records (Phase 3) must close this gap before any
learned routing is honest.

**External research (distilled):**

- *Arch-Router-1.5B / arXiv 2506.16655 (preference-aligned routing):* human
  authors route policies as `{name, description}` JSON; the 1.5B Qwen2.5
  fine-tune maps a conversation to a policy name, output `{"route": "..."}`
  (`"other"` fallback). Models are swappable without retraining because the
  policy set lives in the prompt. Exact prompt template recovered from the
  model card (single user message: task instruction + `<routes>` JSON +
  `<conversation>` JSON + format instruction). Failure modes: ambiguous or
  overlapping route descriptions directly degrade accuracy; weakest on
  first-turn ambiguity. Appendix C of the paper is literally a coding-session
  routing case study.
- *IBM "Model Routing Is Simple. Until It Isn't":* in agent workloads,
  routing is a systems problem. Real cost is dominated by **cache
  economics** (their GPT-4.1 run cost 2× a Claude run despite cheaper list
  price, because cache reads dominated); difficulty is often **invisible at
  routing time**; per-step routing multiplies decision latency and destroys
  cache warmth. Prefer per-boundary routing + escalate-on-failure over
  predicting difficulty perfectly.
- *Try-Works "First Principles of Model Routing":* pool construction beats
  router cleverness. Never route between two neck-and-neck frontier models;
  keep pools at ~2 clearly-distinct models per lane; benchmark relatively on
  your own workload; replay historic decisions as evals.
- *reasoning-router (HF blog):* a tiny classifier deciding think/no-think,
  labeled by running *paired* cheap/frontier attempts and keeping the cheap
  one when outcome delta ≤ ε. The labeling recipe (paired counterfactual
  runs, verifiable outcomes, ε tie-break favoring cheap) is exactly how
  issue #11 Step 4–5 should produce "least expensive class that meets the
  reliability threshold" labels. Their data had **no coding tasks** — we must
  generate our own.
- *UniRoute (arXiv 2502.08773):* represent each model as an error vector on a
  small representative probe set; new models join the pool via a one-time
  probe run, no router retraining. This is how the model registry should
  absorb model churn.
- *right-task-right-model (internal post):* route at **seam/stage
  boundaries, never per-turn**; capability lanes behind stable labels;
  `effective tier = max(declared tier, matching risk floors)`; escalate on
  unknown change surface; six-stage rollout starting with shadow mode; the
  first success condition is *complete, explainable, reproducible coverage —
  not lower cost*. Also: current cross-agent cost data is unreliable, so a
  learned router trained on it would learn false savings.

## Locked decisions

These reverse or settle points that came up during research; discarded
alternatives are named so they are not re-proposed.

1. **Hybrid architecture: preference-aligned taxonomy + deterministic policy
   now; performance-learned routing later, gated on evidence.** SEAMS's
   agent roles *are already a route taxonomy* — the coordinator knows the
   stage. The router's job is the dimension humans can't declare per-task:
   task variety and difficulty *within* a stage (mechanical edit vs.
   cross-cutting change inside "implementation"). Discarded: pure learned
   router first (the post and issue #11 both reject it; outcome data is not
   yet trustworthy).
2. **The router recommends; deterministic policy decides.** Router output is
   one input to a pure-function policy step that applies tier floors, risk
   floors, reviewer independence, and escalation rules. Invalid or missing
   router output fails closed to the role's current frontmatter default.
   Discarded: router output directly selecting models.
3. **Route at dispatch boundaries only** (one decision per agent launch),
   never mid-session. Preserves cache warmth and responsibility clarity
   (IBM + post).
4. **Two-model lanes.** Each capability class maps to at most a primary +
   escalation model, clearly distinct on speed/quality/cost (Try-Works).
   Discarded: pools of similar frontier models.
5. **Escalate-on-failure is a first-class mechanism, not a fallback.**
   Failed verification, repeated `changes_requested`, or scope expansion
   escalates one class; low confidence routes *up*, never down. This hedges
   IBM's "difficulty is invisible at routing time".
6. **Both backends ship behind one output contract.** `--router supra` and
   `--router arch` produce the same versioned JSON decision schema; the
   backends differ only in how the recommendation is produced. Discarded:
   exposing Supra's free-text `Domain: ... | Route: big model` format to
   callers.
7. **Capability classes are the five from issue #11** (`utility`,
   `balanced_coder`, `frontier_coder`, `frontier_reasoner`,
   `adversarial_reviewer`) and the task taxonomy is issue #11's ten
   varieties. Route *descriptions* (for the Arch backend) and *anchors* (for
   labeling) are written per class/variety and versioned; overlapping
   descriptions are a known accuracy killer (Arch paper), so descriptions
   get a review pass for mutual exclusivity.
8. **Shadow mode precedes any dispatch change**, and Tier 3 minimums + human
   gates survive every rollout stage. Kill switch = delete/disable the
   routing config, restoring today's frontmatter behavior byte-for-byte.
9. **No redistribution of any fine-tuned Supra derivative** until the
   upstream checkpoint license is explicitly confirmed (issue #11 Phase 0
   caveat 3). Local training/eval is fine.
10. **Carve before plan; route from the carve.** Seam scoping is split from
    seam planning. A *carve* step — always a frontier-class model (hard
    floor, never routed down) — produces a small `seam_scope` artifact:
    what the next seam accomplishes, its boundary, provisional tier, risk
    flags, expected surface, and known unknowns. That artifact **is** the
    routing input for every downstream dispatch, including the detailed
    seam-planning dispatch itself. This dissolves the chicken-and-egg
    problem (routing needs scope; scope previously only existed inside the
    plan being routed). v1 carver is a single frontier model; a
    council-with-quorum carver (2–3 diverse models propose scope/tier;
    disagreement escalates) is a deliberate upgrade path — quorum
    disagreement is a free, calibration-free confidence signal.
    Discarded: routing the planner from master-plan checklist items alone
    (they carry title/criteria/suggested tier but no surface or risk
    fields — verified against gh-1001 artifacts).
11. **Fine-tuning is last, not first.** Phases 1–4 deliver value with zero
    training. The Supra SFT pipeline (issue #11 Phases 3–4) starts only
    after route records + counterfactual tooling exist, because today's
    artifacts lack model identity and cost — labels built now would be
    guesses.

## Architecture

```text
seams state (stage, attempt#)                        ┐
seam plan frontmatter (tier, risk_flags,             │  dispatch-time
  expected_files, summary, depends_on)               │  input snapshot
ledger (prior changes_requested, verification fails) ┘
        │
        ▼
router CLI  ──--router supra──►  Supra-51M (Candle, structured re-parse)
            ──--router arch───►  Arch-Router-1.5B (Candle qwen2 or GGUF,
            │                     routes JSON = our capability classes)
            ▼
   RouteDecision JSON (versioned schema, fail-closed)
        │
        ▼
deterministic policy (pure function; tier floors, risk floors,
  reviewer independence, escalation state, confidence threshold)
        │
        ▼
model registry (.seams/config/_routing.toml: class → model/thinking)
        │
        ├──► shadow mode: route record appended, dispatch unchanged
        └──► enforce mode: `seams run` frontmatter override for allowed lanes
```

Responsibility boundaries are exactly issue #11's table: tier policy owns
risk/gates; router owns variety/difficulty recommendation; registry owns
class→model mapping; coordinator applies policy and records; reviewers and
verifiers independently establish acceptability.

## Contracts

### Dispatch points: where `seams route` is called and what it sees

`seams route` is invoked by the **coordinator, once per agent launch,
immediately before the `Agent(...)` call** — never mid-session. Every
dispatch gets a route record, including hard-floored ones (recorded with
`override: "floor"`), so observability is complete. What input exists at
each point:

| # | Dispatch | Routing input available | Routed? |
|---|---|---|---|
| 1 | master-planner | issue text only | No — hard floor `frontier_reasoner` |
| 2 | master-plan-reviewer | master plan | No — hard floor `adversarial_reviewer` |
| 3 | **carve** (seam scoping) | master-plan checklist item + ledger history of prior seams | No — hard floor frontier class (v1: single model; later: council w/ quorum) |
| 4 | seam-planner (detailed plan) | **`seam_scope` artifact** | **Yes** — first routed dispatch |
| 5 | plan reviewer | scope + plan | Floor `adversarial_reviewer`; router may raise effort |
| 6 | discovery / support-* | scope (+ plan) | Yes |
| 7 | implementer | seam-plan frontmatter (richest input) | Yes |
| 8 | verifiers | plan + implementation checkpoint | Yes |
| 9 | reporter | plan + verification evidence | Yes |
| 10 | report reviewer | report + plan | Floor `adversarial_reviewer`; effort routable |
| 11 | seam-github | approved report | Yes (utility default) |

The carve step (row 3) exists precisely so rows 4–6 have real input. Its
output doubles as the plan's seed: the seam plan must restate and may
*refine* the scope fields (tier can only move up without re-approval, per
existing tier policy); a plan that contradicts its scope invalidates prior
routes (scope-expansion rule).

### `seam_scope` artifact (`seam-scope.v1`)

Small frontmatter-only markdown, digest-bound and ledger-recorded like
every other artifact (`.seams/GH-N/NNNN-CH-XXX-scope.md`):

```yaml
artifact: seam_scope
issue: gh-1001
seam_id: "0007"
checklist_ids: [CH-004]
accomplishes: "Selector falls back to last-good snapshot when staleness exceeds T"
boundary: "selector read path only; no schema or write-path changes"
non_scope: ["retention policy", "admin UI"]
provisional_tier: 3
risk_flags: [selector-serving-behavior-change]
expected_surface:
  files: ["crates/api/src/selector.rs"]
  subsystems: [api]
  languages: [rust]
known_unknowns: ["caller retry behavior unconfirmed"]
task_kind_hint: localized_implementation
```

Field-for-field, this is `route-input.v1` minus the ledger-derived attempt
state — the carver's deliverable *is* the routing input.

### Router input (`route-input.v1`)

Point-in-time only (no diffs, no verdicts from the step being routed):

```json
{
  "schema": "seams.route-input.v1",
  "stage": "implementation",
  "agent_role": "seam-implementer",
  "issue": "gh-1001",
  "seam_id": "0007",
  "tier": 3,
  "risk_flags": ["selector-serving-behavior-change"],
  "summary": "...seam plan title + description + key_points...",
  "expected_files": ["crates/api/src/selector.rs", "..."],
  "languages": ["rust", "sql"],
  "depends_on": ["0006"],
  "attempt": 1,
  "prior_failures": ["plan_review:changes_requested"],
  "seam_kind": "implementation"
}
```

Assembled by `seams route` from, in precedence order: the `seam_scope`
artifact (dispatches 4–6), seam-plan frontmatter once it exists
(dispatches 7–11, it supersedes the scope), and the ledger for
`attempt`/`prior_failures`. All fields are extractable with existing
machinery (`seams matter --fields` + ledger scan; verified against gh-1001
artifacts) once the scope artifact exists.

### What gets selected: model **and** reasoning effort

A route selects a *(model, thinking)* pair, not just a model. The registry
maps each class to a default thinking level, and the policy step may raise
(never lower below the class default) thinking within a class based on the
router's `reasoning_demand` — e.g. `balanced_coder` at demand ≥4 runs
`thinking = high` before escalating a whole class. This gives a cheaper
intermediate rung on the cost ladder (same model, more reasoning) and
mirrors the reasoning-router think/no-think result that effort routing
alone captures much of the win.

### Router output (`route-decision.v1`)

```json
{
  "schema": "seams.route-decision.v1",
  "backend": "arch",
  "backend_model": "katanemo/Arch-Router-1.5B@<rev>",
  "task_kind": "cross_cutting_implementation",
  "route": "frontier_coder",
  "review_route": "adversarial_reviewer",
  "reasoning_demand": 4,
  "uncertainty": 3,
  "confidence": 0.91,
  "reasons": ["crosses api and persistence boundaries"],
  "valid": true
}
```

- Enumerated `task_kind` (10 varieties) and `route` (5 classes).
- Supra backend: parse its `Domain | Complexity | Math | Code | Route`
  free text into this schema (`Route: big model` → class via a fixed map;
  `Complexity` → `reasoning_demand`). Parse failure ⇒ `valid: false`.
- Arch backend: the routes JSON handed to the model *is* the capability
  classes + per-stage task varieties with our descriptions; output
  `{"route": ...}` must exactly match a name, else `valid: false`.
  `{"route": "other"}` ⇒ `valid: false` (fail closed, use role default).
- `valid: false` at the policy layer always resolves to the role's current
  frontmatter default and records `override: "fail_closed"`.

### Route record (`route-record.v1`, appended to `.seams/records/routes.jsonl`)

Everything the decision saw plus everything policy did, plus — new — the
**final selected model** and later-linked outcome digests. This is the file
that closes the observability gap (no model identity/cost exists in any
artifact today) and becomes the training corpus. Fields: input snapshot
digest, decision, policy overrides applied (`tier_floor`, `low_confidence`,
`fail_closed`, `escalation`, `independence`), selected model + thinking,
attempt number, policy/schema/taxonomy/prompt versions, and (backfilled by
the coordinator flow) the eventual review/verification outcome record IDs.

### Model registry (`_routing.toml`, per-project via `docs/seams_config/`)

```toml
schema = "seams.routing-config.v1"
enabled = "shadow"          # off | shadow | enforce
backend = "arch"            # arch | supra

[classes.utility]
model = "anthropic/claude-haiku-4-5"
thinking = "low"
escalates_to = "balanced_coder"

[classes.balanced_coder]
model = "anthropic/claude-sonnet-5"
thinking = "medium"
escalates_to = "frontier_coder"

[classes.frontier_coder]
model = "openai-codex/gpt-5.6-sol"
thinking = "high"
escalates_to = "frontier_reasoner"

[classes.frontier_reasoner]
model = "anthropic/claude-fable-5"
thinking = "high"

[classes.adversarial_reviewer]
model = "openai-codex/gpt-5.6-sol"   # must differ in family from author
thinking = "high"

[minimums]                  # deterministic floors; router cannot lower these
tier3_planning = "frontier_reasoner"
tier3_implementation = "frontier_coder"
review = "adversarial_reviewer"

[policy]
confidence_floor = 0.7      # below ⇒ escalate one class
risk_floors = ["auth", "authz", "billing", "migration", "schema", "secrets", "permissions"]
thinking_bump_at_demand = 4 # reasoning_demand ≥ this ⇒ raise thinking one level
                            # within the class before escalating classes
```

The registry lives in config, not in prompts, so updating a preferred model
never touches the router or agent templates (UniRoute principle: onboarding
a new model = edit registry + run the probe set, Phase 5).

## Dispatch matrix (deterministic baseline)

Issue #11's matrix, restated as the v1 policy the router must beat. This
matrix *is* stage 2 of the rollout and remains the fallback forever.

| Tier | Discovery | Planning | Implementation | Review | Verify/report |
|---|---|---|---|---|---|
| 1 | utility | balanced_coder | utility→balanced | adversarial_reviewer | utility |
| 2 | utility | balanced→frontier_reasoner | balanced→frontier_coder | adversarial_reviewer | balanced_coder |
| 3 | balanced_coder min | frontier_reasoner (hard) | frontier_coder min | independent adversarial_reviewer (hard) | balanced→frontier |

`a→b` = router may choose within the lane; `min`/`hard` = floors the router
cannot lower. Note today's static assignments already approximate the Tier 3
column — the headroom the router unlocks is mostly Tier 1–2 implementation
and discovery, which is where enforcement starts (Phase 4).

## Phases

### Phase 1 — Router CLI: multi-backend + structured output (`router/`)

The `--router "arch|supra"` request, done properly.

- [ ] Restructure `router/src/` into `main.rs` (CLI), `backend.rs` (trait
      `RouterBackend { fn route(&self, input: &RouteInput, routes: &RouteSet) -> RawDecision }`),
      `supra.rs`, `arch.rs`, `schema.rs` (serde types for the three
      contracts, `schemars`-style validation), `parse.rs` (Supra free-text
      → structured).
- [ ] CLI surface:
      `router route --router arch --routes routes.json --input input.json [--registry _routing.toml] [--json]`
      plus the existing quick form `router route --router supra "<prompt>"`
      for ad-hoc use. `--routes` defaults to a built-in file generated from
      the capability-class descriptions so SEAMS callers don't have to pass
      it. Add `router describe` to print schema versions, pinned model revs,
      and the effective routes JSON (debuggability).
- [ ] Supra backend: keep the existing Candle Llama path and pinned
      revision; add the free-text parser with a table-driven map to
      `route-decision.v1`; malformed output ⇒ `valid:false`, exit 0 with
      fail-closed JSON (callers must never crash on router weirdness; a
      nonzero exit is reserved for operational errors like model download
      failure).
- [ ] Arch backend: `candle-transformers` qwen2 with the F16/bf16
      SafeTensors, pinned revision, greedy decode, temperature 0. Prompt =
      the exact model-card template (single user message, `<routes>` JSON +
      `<conversation>` JSON + format instruction) through the Qwen2.5 chat
      template. Follow-up (not v1-blocking): a `--quantized` flag using the
      `katanemo/Arch-Router-1.5B.gguf` Q4_K_M via candle's quantized qwen2,
      since 1.5B F16 on CPU is ~3 GB / noticeably slower than the 51M Supra.
- [ ] Route-description file: `router/routes/seams-v1.json` — the 5 classes
      and 10 task varieties as Arch `{name, description}` entries, written
      for mutual exclusivity (Arch's documented failure mode), versioned.
- [ ] Tests: golden decision tests per backend with recorded model outputs
      (so CI doesn't need model downloads), parser fuzz cases for Supra,
      malformed-output fail-closed tests, schema round-trip tests.
- [ ] Update `router/README.md`; decide-and-document workspace status
      (recommendation: keep `router/` a standalone crate, ship the release
      binary via the `~/.seams` manifest like `bin/seams.sh` — resolves
      issue #11 open question 1 as "optional binary installed with the
      toolkit").

### Phase 2 — Policy + registry as data

- [ ] Add `_routing.toml` support: template default in
      `template/config/` (checked in with `enabled = "off"`), per-project
      override via the existing `docs/seams_config/` flow (`setup_config`
      already links project-only files — verified, no CLI change needed for
      delivery).
- [ ] Implement the deterministic policy step. Recommendation: put it in the
      router binary as `router decide` (input JSON + decision JSON +
      registry ⇒ final selection JSON + overrides list), so `bin/seams.sh`
      stays bash and the policy is unit-testable in Rust. The policy is a
      pure function; property-test the invariants: never below a floor,
      never downgrades on low confidence, reviewer family ≠ author family,
      fail-closed default equals current frontmatter model.
- [ ] Document tier-vs-capability separation in a new
      `template/config/_routing.md` prose partial (included by coordinator
      prompt in Phase 3), leaving `_tiers.md` untouched.

### Phase 3 — Shadow mode in SEAMS

- [ ] Carve/plan split: add the `seam_scope` artifact (format doc in
      `template/shared/`, `seams matter` support, ledger `scope` record).
      v1 protocol: the coordinator launches the seam-planner twice — first
      a short scope-only run (frontier floor) producing the scope artifact,
      then the detailed-plan run at the routed selection. Same agent
      definition, two launches; a dedicated carver agent (or council with
      quorum — disagreement escalates to human or stronger model) is
      deferred until shadow data shows scope-quality problems.
- [ ] `seams route` subcommand in `bin/seams.sh`: assembles
      `route-input.v1` from `seams state` + `seam_scope` artifact +
      seam-plan frontmatter when present (`seams matter --fields`) +
      ledger scan, invokes the router binary if installed and
      `enabled != off`, appends `route-record.v1` to
      `.seams/records/routes.jsonl`. Floored dispatches still get records
      (`override: "floor"`). If the binary is absent: record a
      `fail_closed` shadow record and continue. **Dispatch unchanged.**
- [ ] Coordinator prompt: add one step — call `seams route <role>` before
      each `Agent(...)` launch. In shadow mode it's fire-and-forget
      logging. The "you don't set those" restriction stays in place.
- [ ] Outcome backfill: when the coordinator records review/verification
      outcomes (existing `seams record` flow), link the outcome record ID
      into the latest matching route record (small `seams route --outcome`
      helper). This is what makes records trainable.
- [ ] Also record the *actually used* model per launch (from frontmatter)
      in every route record — closes the "no model identity anywhere"
      artifact gap immediately, even for fail-closed records.
- [ ] Run shadow mode across ≥2 real sessions (cadence is the natural
      candidate); review agreement between router recommendation,
      deterministic matrix, and the static assignment.

### Phase 4 — Enforcement for low-consequence lanes

Mechanism (revised after verifying pi-subagents internals): subagent
launches go through pi's Agent tool, which already supports per-call
`model` + `thinking` — but frontmatter wins over params
(`invocation-config.ts:27-29`). So enforcement = **unpin at bake, pass
explicitly at launch**:

- [ ] `seams build` frontmatter strip: for roles in the enforce allowlist
      (`[enforce] roles = [...]` in `_routing.toml`), bake `.pi/agents/`
      *without* `model:`/`thinking:` frontmatter. All other roles keep
      pinned frontmatter and are untouchable by routing (per-call params
      are ignored for them by pi-subagents precedence — a structural
      guarantee, not just prompt discipline).
- [ ] Coordinator prompt: for unpinned roles, `seams route` output is
      mandatory before launch, and the coordinator passes its final
      `(model, thinking)` as Agent-tool params on every call. Because an
      unpinned role with no params would silently inherit the
      *coordinator's* model (`ctx.model`), `seams route` must always return
      a selection — its fail-closed output is the role's registry default
      (mirroring today's frontmatter), never empty. Add a `[defaults]`
      table to `_routing.toml` capturing today's per-role assignments for
      exactly this purpose.
- [ ] Rely on pi-subagents scope validation (`enabledModels`) as the outer
      guardrail: a routed selection outside the user's enabled models
      hard-errors rather than silently running.
- [ ] (Dropped: the earlier idea of a `seams run` `--model` flag rewrite —
      `seams run` only launches the *coordinator*; subagent dispatch is
      Agent-tool territory. Also dropped: bake-time frontmatter
      *substitution*, which can't see per-seam tier/attempt context.)
- [ ] Genericize model-identity prose in agent templates ("a Codex agent" →
      "an independent-family reviewer") so prompts stay truthful under
      routing.
- [ ] Rollout order (post's stages 3–5): (a) reviewer-independence
      enforcement; (b) support-*/discovery + verification lanes (utility);
      (c) Tier 1 implementation; (d) Tier 2 implementation after challenge
      review. Tier 3 floors and human gates never route down.
- [ ] Kill switch: `enabled = "off"` (or deleting `_routing.toml`) re-bakes
      with full pinned frontmatter, restoring exact current behavior;
      verify byte-identical `.pi/agents/` output in a test.

### Phase 5 — Evaluation harness + probe set

- [ ] Extractor: build `route-input` + label candidates from historical
      `.seams` artifacts (the 4 cadence sessions = 33 seam plans / 30
      reports / ~350 ledger events today, growing). Split by issue, never
      by seam (leakage rule from issue #11 Step 6).
- [ ] Counterfactual runner: re-run representative dispatches across
      classes with equivalent prompts; label = least expensive class
      meeting the reliability threshold (reasoning-router recipe:
      paired runs, verifiable outcomes, ε tie-break favoring cheap).
      Deterministic verification commands are the primary judge; blinded
      reviewer verdicts secondary.
- [ ] Probe set: ~30–50 representative dispatch inputs per lane, used to
      (a) benchmark backends (`arch` vs `supra` vs deterministic matrix on
      agreement/under-routing) and (b) onboard new registry models
      UniRoute-style without retraining anything.
- [ ] Metrics per issue #11: route accuracy, under/over-routing rates,
      Tier-3 under-routing (hard-fail metric), structured-output validity,
      plus outcome metrics from linked records (first-review approval,
      first-pass verification, rework rounds, cost/latency once pi usage
      data is captured in route records). Under-routing weighted ≫
      over-routing.
- [ ] Explicit comparison gate: learned/model routing ships beyond shadow
      only if it beats the deterministic matrix on cost/latency without
      material quality loss or any Tier-3 under-routing increase.

### Phase 6 — Supra fine-tuning pipeline (gated; issue #11 Phases 3–4)

Blocked on: ≥ a few hundred route records with linked outcomes, the
counterfactual runner, and upstream license confirmation (no
redistribution until then — local only).

- [ ] Commit the reproducible training env (the validated PEFT/LoRA smoke
      test from issue #11 Phase 0, incl. the `PreTrainedTokenizerFast`
      fallback for the `TokenizersBackend` tokenizer-class issue).
- [ ] SFT on `route-input → route-decision` records; weight under-routing
      errors heavier; include malformed/underspecified examples whose
      correct output is escalation.
- [ ] Validate grammar adherence separately from classification quality;
      calibrate confidence on held-out issues.
- [ ] Export SafeTensors for the Candle runtime; pin model/tokenizer/
      schema/taxonomy/policy versions in the decision output; GGUF export
      only after the SafeTensors path is validated.

## Do we need to change the `seams` CLI?

Yes, but modestly and mostly additively:

| Change | Kind | Phase |
|---|---|---|
| `seams route` (assemble input, invoke router, write route records) | new subcommand | 3 |
| `seam_scope` artifact support (`seams matter`, ledger `scope` record, format doc) | new artifact type | 3 |
| Route-record outcome backfill hook | new subcommand flag | 3 |
| `_routing.toml` delivery | **none needed** (existing `setup_config` project-only flow) | 2 |
| `seams build` frontmatter strip for enforce-allowlisted roles | modify existing | 4 |
| Coordinator passes `(model, thinking)` Agent-tool params for unpinned roles | template change (pi-subagents already supports it) | 4 |
| Router binary in `~/.seams` manifest/install | packaging | 1 |

Coordinator/agent *templates* change in Phases 3–4 (one dispatch step, prose
genericizing); `_tiers.md` and `_verification.md` are untouched except for
`_verification.md` gaining the verification-failure escalation sentence.

## Arch vs Supra: expected roles — and the intended end state

**We do not expect to keep both.** The dual backend is a bake-off harness:
Arch and Supra occupy different points on a *timeline*, not different
permanent niches. Expected end states, in order of likelihood:

1. **Supra wins (if Phase 6 fine-tuning succeeds):** trained on our own
   route records, 51M/≈100 MB/near-instant CPU should dominate the 1.5B
   Arch on speed and footprint at equal-or-better accuracy for our *fixed,
   versioned* taxonomy. Arch's headline advantage — swapping routes without
   retraining — matters little when the taxonomy is stable. Arch is then
   retired; it was scaffolding (taxonomy validation, shadow signal, label
   QA for Supra's training set).
2. **Neither wins:** the deterministic matrix + escalate-on-failure
   captures most of the value (the IBM finding and the post's stance — the
   taxonomy does the work). Both models retire from internal dispatch; at
   most one survives for classifying free-form intake at session entry.
3. **Arch wins (if fine-tuning is blocked or underperforms):** licensing,
   corpus size, or label quality keeps Supra untrained; Arch remains as the
   zero-training backend, ideally via the GGUF quant.

The decision gate is the Phase 5 probe-set benchmark: deterministic matrix
vs Arch vs fine-tuned Supra. **Exactly one backend ships in the install
manifest**; the trait stays (it's cheap) but the losing model's weights,
prompts, and CI goldens are dropped rather than maintained.

- **Supra-51M**: near-free (~100 MB, instant CPU), but its taxonomy is fixed
  (`small|medium|big` + complexity) and only crudely maps to our five
  classes. Best as the always-available default backend and the eventual
  fine-tuning target (it's the trainable one — Phase 6).
- **Arch-1.5B**: understands *our* route descriptions with no training,
  multi-turn aware, strongest published router for policy-style routing
  (~93–94%, beating GPT-4o-as-router), but ~3 GB F16 / slower CPU inference
  (GGUF quant mitigates). Best backend for shadow mode and for validating
  the taxonomy itself: if Arch can't separate our route descriptions, the
  descriptions are ambiguous and would poison Supra fine-tuning labels too.
- The deterministic matrix remains the referee both must beat.

## Acceptance criteria (v1 = Phases 1–3)

- [ ] `router route --router arch|supra` produces schema-valid
      `route-decision.v1` for the same input; malformed model output yields
      `valid:false` + fail-closed JSON, never a crash.
- [ ] Golden tests pass without network/model downloads in CI.
- [ ] `router decide` enforces every floor/escalation rule under property
      tests; fail-closed selection is byte-identical to frontmatter today.
- [ ] `_routing.toml` with `enabled="off"` reproduces current behavior
      exactly; `shadow` changes nothing about dispatch but yields complete
      route records (input digest, decision, overrides, actual model used,
      linked outcomes) for every agent launch in a real session.
- [ ] Tier policy files remain model-free; router output cannot remove a
      human gate or reduce mandatory verification (tested at the policy
      layer, restated in coordinator prompt).
- [ ] A shadow-mode report over ≥2 real sessions comparing router,
      deterministic matrix, and static assignments exists before any
      enforcement discussion.

## Open questions (carried forward, with current leanings)

1. **Registry location once workflows become data-driven** — lean: stays in
   `_routing.toml`; a future `.seams/workflow.toml` node declares only its
   minimum class and `allow_learned_routing`, referencing the registry.
2. **Reliability threshold for "least expensive successful class"** — lean:
   ≥ pass on deterministic verification and ≤1 review round across 3
   counterfactual runs; tighten with data.
3. **Model-family independence for review** — lean: provider-level
   difference required; enforced by policy, surfaced in route records.
4. **Confidence calibration global vs per-variety** — defer to Phase 5 data;
   Supra emits no confidence today (derive from parse completeness), Arch's
   is implicit (derive from constrained-decode margin later; start with
   fixed 1.0/0.0 valid/invalid and rely on floors).
5. **Whether provisional tier prediction stays in router output** — lean:
   drop it from v1 output entirely; tier comes from the planner + risk
   floors. Reduces the surface where the router could contradict policy.

---

## Appendix A — Handoff context for implementing agents

Everything below either exists nowhere else (recovered during the
2026-07-20 research session) or is a decision/fact an implementing agent
must not guess. A fresh-context agent should be able to execute Phases 1–3
from the plan body + this appendix alone.

### A1. Arch-Router prompt contract (verbatim) and our input serialization

The model expects **one user message** built as
`TASK_INSTRUCTION.format(routes=json.dumps(route_config), conversation=json.dumps(conversation)) + FORMAT_PROMPT`,
passed through the Qwen2.5 chat template, temperature 0 / greedy. Recovered
from the `katanemo/Arch-Router-1.5B` model card (the katanemo/archgw repo
has rebranded to "Plano"; old prompt-file paths 404 — the model card is the
canonical source):

```text
You are a helpful assistant designed to find the best suited route.
You are provided with route description within <routes></routes> XML tags:
<routes>
{routes}
</routes>

<conversation>
{conversation}
</conversation>
```

followed by:

```text
Your task is to decide which route is best suit with user intent on the conversation in <conversation></conversation> XML tags.  Follow the instruction:
1. If the latest intent from user is irrelevant or user intent is full filled, response with other route {"route": "other"}.
2. You must analyze the route descriptions and find the best match route for user latest intent.
3. You only response the name of the route that best matches the user's request, use the exact name in the <routes></routes>.
Based on your analysis, provide your response in the following JSON formats if you decide to match any route:
{"route": "route_name"}
```

`routes` is a JSON array of `{"name": ..., "description": ...}`;
`conversation` is a JSON array of `{"role", "content"}` messages; output is
`{"route": "<name>"}`. `{"route": "other"}` ⇒ `valid:false` for us.

**Serializing `route-input.v1` into the conversation** (undesigned in the
plan body; this is the v1 design): SEAMS dispatch inputs are structured,
not conversational, so render them as a *single* user message —

```json
[{"role": "user", "content": "Dispatch: implementation step for seam 0007 (attempt 1).\nTier 3. Risk flags: selector-serving-behavior-change.\nSurface: 6 files (rust, sql) in subsystems: api. Depends on seam 0006.\nTask: Selector falls back to last-good snapshot when staleness exceeds threshold. Boundary: selector read path only; no schema or write-path changes. Known unknowns: caller retry behavior unconfirmed.\nPrior failures: none."}]
```

Rules: fixed field order (stage, attempt, tier, risk, surface, deps, task
summary, boundary, unknowns, prior failures); omit empty fields; truncate
`summary` to ~600 chars; never include diffs, verdicts, or file *contents*.
The renderer is one function with golden tests — its output text is part of
the versioned prompt (`prompt_version` in route records).

### A2. Arch route set design: varieties, not classes

Arch returns exactly one route name. To recover both `task_kind` *and*
`route` from one call, the routes JSON handed to Arch is the **10 task
varieties** (not the 5 classes); the class is then derived by this fixed
table (from issue #11's taxonomy, with the lane choice left to policy where
the matrix says `a→b`):

| task_kind (Arch route name) | derived route class |
|---|---|
| `file_test_discovery` | `utility` |
| `callsite_tracing` | `balanced_coder` |
| `mechanical_edit` | `utility` (policy may lift to `balanced_coder`) |
| `localized_implementation` | `balanced_coder` |
| `cross_cutting_implementation` | `frontier_coder` |
| `root_cause_debugging` | `frontier_reasoner` |
| `architecture_and_seam_slicing` | `frontier_reasoner` |
| `adversarial_review` | `adversarial_reviewer` |
| `command_verification` | `utility` |
| `evidence_synthesis` | `balanced_coder` |

`review_route` is always `adversarial_reviewer` (constant in v1, kept in
the schema for future differentiation). This refines the plan-body phrasing
"routes JSON = classes + varieties" — classes never appear in the Arch
prompt.

### A3. Draft route descriptions (`router/routes/seams-v1.json`)

Written for mutual exclusivity (Arch's documented failure mode). Each
description states what the work *is* and what neighboring variety it is
*not*. Review-for-overlap is a Phase 1 checklist item; treat this as the
starting draft:

```json
[
  {"name": "file_test_discovery",
   "description": "Locate files, symbols, tests, fixtures, or patterns in the repository and inventory what exists. Read-only search and listing. Not tracing how code calls other code, and not judging quality."},
  {"name": "callsite_tracing",
   "description": "Trace how a specific function, type, or value flows through the codebase: find callers, callees, and downstream assumptions. Read-only analysis of relationships between code sites. Not simple file or test lookup, and not diagnosing a bug."},
  {"name": "mechanical_edit",
   "description": "Apply a precisely specified, low-judgment code change: rename, move, update a constant or config, apply a documented pattern to listed locations. The edit locations and content are already known. Not work that requires design choices."},
  {"name": "localized_implementation",
   "description": "Implement planned functionality confined to one module or a small set of files with a clear approved plan and bounded ownership. Requires coding judgment within the boundary. Not a change that crosses subsystem or ownership boundaries."},
  {"name": "cross_cutting_implementation",
   "description": "Implement functionality spanning multiple subsystems, ownership boundaries, or layers (for example API plus persistence), where interactions between areas must be reasoned about while coding. Not a single-module change and not an unknown-cause investigation."},
  {"name": "root_cause_debugging",
   "description": "Investigate a defect or failure whose cause is not yet known: form hypotheses, gather evidence, and identify the mechanism. The primary output is a diagnosis. Not implementing an already-understood fix."},
  {"name": "architecture_and_seam_slicing",
   "description": "Decide structure: design an approach, decompose work into ordered seams, define boundaries, evaluate trade-offs between options, or classify risk for a whole effort. The output is a plan or scope, not code."},
  {"name": "adversarial_review",
   "description": "Critically examine someone else's plan, code change, report, or claim with the explicit goal of finding what is wrong, missing, or unproven. The output is a verdict with findings. Not producing or fixing the artifact itself."},
  {"name": "command_verification",
   "description": "Execute predetermined verification commands (tests, builds, linters, scripted checks) and report results and exit codes faithfully. Interpretation is limited to reading output. Not diagnosing why something fails."},
  {"name": "evidence_synthesis",
   "description": "Assemble existing records, logs, diffs, and verdicts into an accurate structured summary or report with citations. The facts already exist; the work is faithful organization. Not reviewing for flaws and not discovering new information."}
]
```

### A4. Supra output → decision table

Supra emits free text:
`Domain: <text> | Complexity: <1-5> | Math: <bool> | Code: <bool> | Route: <small|medium|big> model | Justification: <text>`.
Backend-level mapping (policy floors apply afterwards; the backend never
sees stage):

| Supra `Route` | `Complexity` | mapped class | notes |
|---|---|---|---|
| small | any | `utility` | |
| medium | any | `balanced_coder` | |
| big | ≤3 | `frontier_coder` | |
| big | ≥4 | `frontier_reasoner` | |

- `task_kind`: Supra cannot produce one → emit the *stage-default* variety
  (from the Appendix A2 table read backwards: implementation stage →
  `localized_implementation`, review stage → `adversarial_review`, etc.)
  and mark `reasons: ["stage_default_task_kind"]`. This is a known
  weakness of the Supra backend until Phase 6 fine-tuning teaches it the
  real taxonomy.
- `reasoning_demand` = `Complexity` (clamped 1–5); `uncertainty` = 3
  (constant; Supra has no signal); `confidence` = 0.8 if all five fields
  parsed, 0.5 if `Justification` missing, else `valid:false`.
- Parser is table-driven, case-insensitive, whitespace-tolerant; any
  missing/unparseable `Route` field ⇒ `valid:false`.
- **Task for Phase 1:** capture a real output corpus — run the current
  binary over ~30 varied prompts spanning all 10 varieties and commit the
  raw outputs as `router/tests/fixtures/supra-corpus/*.txt`; goldens and
  fuzz cases derive from these, not from the single README example.

### A5. Golden input fixture (derived from a real session)

From `~/projects/cadence/.worktrees/gh-1001/.seams/GH-1001/0007-CH-004-selector-staleness-fallback-plan.md`
(note: cadence artifacts are private and may not be accessible to an
implementing agent — this fixture is copied here so the repo is
self-sufficient; commit it under `router/tests/fixtures/`):

```json
{
  "schema": "seams.route-input.v1",
  "stage": "implementation",
  "agent_role": "seam-implementer",
  "issue": "gh-1001",
  "seam_id": "0007",
  "tier": 3,
  "risk_flags": ["selector-serving-behavior-change"],
  "summary": "Selector falls back to last-good snapshot when staleness exceeds threshold. Boundary: selector read path only; no schema or write-path changes.",
  "expected_files": ["crates/api/src/selector.rs"],
  "languages": ["rust", "sql"],
  "depends_on": ["0006"],
  "attempt": 1,
  "prior_failures": [],
  "seam_kind": "implementation"
}
```

Expected v1 outcomes for this fixture: Arch ⇒ `task_kind` in
{`localized_implementation`, `cross_cutting_implementation`} (either
defensible; goldens pin whichever the pinned revision produces);
`router decide` with the example registry ⇒ final class ≥ `frontier_coder`
(Tier 3 implementation floor) regardless of backend recommendation.
Two more fixtures should be extracted the same way: a Tier 1 test-only seam
and a support-file-finder discovery dispatch.

### A6. Environment facts to confirm before/while implementing

Unverified assumptions an agent must check, not guess:

- [ ] **Arch revision + GGUF pin:** choose and pin a `katanemo/Arch-Router-1.5B`
      commit rev and, for `--quantized`, the exact GGUF filename
      (Q4_K_M) from `katanemo/Arch-Router-1.5B.gguf`.
- [ ] **Candle version:** `router/Cargo.toml` pins candle `0.11`; confirm it
      ships the `qwen2` model module (and quantized-qwen2 for the GGUF
      path) or bump candle — a bump must re-verify the existing Supra
      Llama path.
- [ ] **Hardware target:** current binary is CPU f32. Confirm whether the
      `metal` feature is acceptable (Apple Silicon) — 1.5B F16 CPU
      inference may be slow enough per-dispatch to matter; benchmark both
      and record numbers in the Phase 1 PR.
- [ ] **Installed pi-subagents version:** precedence behavior
      (`agentConfig?.model ?? params.model`, parent-inherit when both
      absent, `enabledModels` hard-error) was verified against
      `~/projects/pi-subagents` *source*; confirm the deployed extension
      matches before building Phase 4 on it.
- [ ] **`enabledModels` config:** locate the user's actual enabled-models
      scope and provider auth; the `[defaults]` table must only name
      runnable models.
- [ ] **Shell-test conventions:** check how `bin/seams.sh` is currently
      tested (if at all) before inventing a harness for `seams route`.

### A7. Decisions owned by the human (do not choose autonomously)

- Initial `[enforce]` role allowlist and the rollout timing between its
  stages (reviewer independence → utility lanes → Tier 1 → Tier 2).
- Concrete models filling each capability class (the `_routing.toml`
  example in the plan mirrors today's frontmatter; treat as placeholder).
- `confidence_floor`, `thinking_bump_at_demand`, and the counterfactual
  reliability threshold/ε (plan leans: 0.7 / 4 / "verification pass + ≤1
  review round across 3 runs") — confirm before encoding.
- Whether SEAMS-repo changes themselves go through the SEAMS process
  (tier/review for these PRs), and the release path for the router binary
  (manifest.txt / checksums.txt / VERSION bump conventions in
  `install.sh`).
- Privacy stance for route records: they embed summaries of private-repo
  seam plans; confirm whether `.seams/records/routes.jsonl` may ever leave
  the worktree (training export, issue comments, dashboards).
- Supra fine-tune redistribution: blocked until upstream license
  confirmed (locked decision 9); only the human lifts this.

### A8. Code pointers (verified 2026-07-20; prefer symbols over line numbers)

- `bin/seams.sh` (~3.5k lines): `cmd_render` (~134) — include expansion;
  config-namespace includes resolve against `RENDER_CONFIG_DIR`, inlined
  raw (~108–112). `seams build` (~202) → `bake_agents` (requires
  `.seams/config`). `setup_config` (~559) — symlinks template config into
  `.seams/config/`, **also links project-only files with no template
  counterpart (~570–576)** — the `_routing.toml` delivery path.
- Frontmatter is never templated by render/bake — only prompt bodies see
  `{{@...}}` expansion. Phase 4's strip step is new behavior in
  `bake_agents`.
- Ledger: `.seams/records/ledger.jsonl`, one JSON per event:
  `{schema_version, issue, artifact, digest, record, role, outcome,
  target, source, sha, recorded_at}`. Outcomes seen in the wild:
  `approved`, `approved_with_notes`, `changes_requested`, `started`,
  `verified`, `committing`, `committed`, `complete`. Rework rounds are
  countable per artifact digest. Reuse the same digest convention for
  `seam_scope`.
- `seams matter --fields` extracts frontmatter without reading bodies —
  the assembly primitive for `seams route`.
- pi-subagents (`~/projects/pi-subagents/src`): `invocation-config.ts:27-29`
  (precedence), `index.ts:983` (parent-inherit), `index.ts:826-836`
  (`model`/`thinking` params), `index.ts:994-1017` (`enabledModels` scope
  hard-error), `model-resolver.ts` (exact-then-fuzzy resolution — registry
  entries should use exact `provider/id` form to avoid fuzzy surprises).
- Coordinator dispatch map: `template/pi/agents/coordinator.md` ~228–240
  (stage → agent), ~58 (the "you don't set those" restriction lifted only
  for unpinned roles in Phase 4).
