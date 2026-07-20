# SEAMS capability router CLI

Multi-backend router for SEAMS capability routing (issue #11, Phase 1). It
classifies a workflow dispatch and emits a strict, versioned, **fail-closed**
`route-decision.v1` JSON document recommending an abstract capability class —
never a provider-specific model. Tier policy, floors, and escalation are
applied later by the deterministic `router decide` policy step (Phase 2).

Design doc: `docs/plans/2026-07-20-capability-routing-and-router-cli.md`.

## Backends

| Backend | Model (pinned) | Notes |
|---|---|---|
| `supra` | [`SupraLabs/Supra-Router-51M`](https://huggingface.co/SupraLabs/Supra-Router-51M) `@d65abde` | ~104 MB SafeTensors, CPU f32, greedy. Free-text output re-parsed into the decision schema. Fine-tune target (Phase 6). |
| `arch` | [`katanemo/Arch-Router-1.5B`](https://huggingface.co/katanemo/Arch-Router-1.5B) `@5b15689` | Preference-aligned routing; our task varieties are its routes JSON. Zero training. `--quantized` uses the Q4_K_M GGUF (`@bd9b1ca`, ~1 GB) — recommended on CPU. |

Both backends emit the same `seams.route-decision.v1` schema. Malformed model
output **never crashes**: it produces `"valid": false` with nulled
classification fields and exit code 0, and the caller falls back to the
role's registry default. Nonzero exits are reserved for operational errors
(bad arguments, unreadable files, model download/inference failure).

## Usage

```bash
# Structured dispatch input (route-input.v1 JSON):
router route --router arch --quantized --input dispatch.json --json

# Ad-hoc quick form:
router route --router supra "Implement a concurrent HTTP server in Rust"

# Custom route descriptions (defaults to the built-in routes/seams-v1.json):
router route --router arch --routes my-routes.json --input dispatch.json

# Raw model output (debugging / corpus capture):
router route --router supra --raw --input dispatch.json

# Deterministic policy step: floors, escalation, independence, thinking bump.
# Input + backend decision + registry -> final (model, thinking) selection:
router decide --input dispatch.json --decision decision.json \
  --registry .seams/config/_routing.toml [--role seam-implementer] \
  [--author-model anthropic/claude-fable-5] [--json]

# Schema versions, pinned revisions, effective routes:
router describe
```

First run per backend downloads model files to the Hugging Face cache;
later runs reuse them.

## Contracts

- **`seams.route-input.v1`** — point-in-time dispatch snapshot (stage, role,
  tier, risk flags, summary, expected surface, attempt, prior failures).
  Never contains diffs, verdicts, or file contents.
- **`seams.route-decision.v1`** — backend + pinned model rev, enumerated
  `task_kind` (10 varieties) and `route`/`review_route` (5 classes),
  `reasoning_demand`, `uncertainty`, `confidence`, bounded `reasons[]`,
  `valid`.
- **`seams.routing-config.v1`** (`_routing.toml`, template default in
  `template/config/`) — classes → `(model, thinking)`, per-role fail-closed
  `[defaults]` mirroring today's frontmatter, `[minimums]` floors,
  `[policy]` knobs, `[enforce]` allowlist. Ships `enabled = "off"`.
- **`seams.route-selection.v1`** (`router decide` output) — a **(writer,
  reviewer) pair**: final class, model, thinking, `review_model`/
  `review_thinking`, and the policy overrides applied (`fail_closed`,
  `escalation_effort`, `escalation`, `risk_floor`, `tier_floor`,
  `review_floor`, `downshift`, `thinking_bump`, `review_strong`,
  `independence`). Escalation is effort-first: low confidence = thinking up
  one rung + strong reviewer; retry/failure = one class up the declared
  `escalates_to` chain. Classes may declare `downshift = { model, thinking }`
  (cheaper rung, zero-pressure only) and the reviewer class a
  `strong = { model, thinking }` rung (risky pairs). Reviewer family always
  differs from the writer's when a cross-family candidate is configured.
- **`routes/seams-v1.json`** — the 10 task varieties as Arch
  `{name, description}` entries, written for mutual exclusivity. The
  task-kind → capability-class table lives in `src/schema.rs`
  (plan Appendix A2).

The input-serialization contract (`render_dispatch_text`, `src/prompt.rs`) is
versioned as `prompt_version`; change it, bump it.

## Layout

- `src/main.rs` — CLI (`route`, `describe`)
- `src/schema.rs` — the versioned contracts + taxonomy tables
- `src/backend.rs` — `RouterBackend` trait (inference vs pure interpretation)
- `src/supra.rs` / `src/parse.rs` — Supra inference + table-driven free-text parser
- `src/arch.rs` — Arch prompt template (model-card verbatim), qwen2 full +
  quantized GGUF inference, output interpretation
- `src/prompt.rs` — `route-input.v1` → dispatch text renderer
- `src/registry.rs` — `_routing.toml` types + validation, ladders, families
- `src/policy.rs` — `router decide`: the pure-function policy step

## Tests

```bash
cargo test                                            # fast tier: no network, no models
cargo test --release --test live_models -- --ignored  # live tier: runs the pinned checkpoints
```

**Run the live tier locally before committing router changes.** CI only
pins parser behavior against recorded outputs; the `#[ignore]`d live tests
re-run the pinned Supra + Arch checkpoints and fail if their raw outputs
drift from the committed fixtures (i.e. the goldens no longer describe
reality). ~40 s once models are cached; first run downloads them.

- Golden decision tests per backend run against **recorded** model outputs:
  - `tests/fixtures/supra-corpus/*.txt` — 30 raw Supra completions spanning
    all 10 task varieties, generated from the committed
    `supra-corpus-prompts.json` (regenerate goldens after an intentional
    parser change: `UPDATE_GOLDENS=1 cargo test --test supra_corpus`).
  - `tests/fixtures/arch-corpus/*.txt` — raw Arch outputs paired with the
    `route-input-*.json` fixtures they were produced from.
- Parser fuzz cases (garbage never panics, always fails closed), schema
  round-trips, prompt-render goldens, route-set validation.
- Property tests (proptest) over `router decide` against the checked-in
  template registry: never below an applicable floor, low confidence never
  downgrades, fail-closed selection byte-identical to the role default,
  thinking never below the class default, reviewer family ≠ author family.

Observed quirk pinned by fixtures: the Arch Q4_K_M checkpoint emits
Python-style single-quoted dicts (`{'route': '...'}`); the interpreter
normalizes quotes before failing closed.

## Performance and Metal

Metal (Apple Silicon GPU) is a **compile-time cargo feature, not a runtime
flag** — there is no `--metal` option on the CLI. A binary either has Metal
support built in or it doesn't:

```bash
cargo build --release --features metal   # Metal-capable binary
cargo build --release                    # CPU-only binary
```

At runtime a Metal-capable binary picks the GPU automatically and falls
back to CPU when no Metal device is available (`Device::metal_if_available`)
— same weights, same temperature-0 greedy decode on either device, and the
live fixture tests (`cargo test --release --features metal --test
live_models -- --ignored`) verify outputs stay **byte-identical**.

**Check which build you're running** — `router describe` reports the active
device:

```bash
router describe | yq -p json '.device'    # "metal" or "cpu"
```

You normally don't build this by hand: **`install.sh` selects
`--features metal` automatically on Apple Silicon** (CPU elsewhere) when it
builds `~/.seams/bin/router`. If `seams route` feels slow, check the
installed binary first: `seams-router describe | yq -p json '.device'`.

Measured single-dispatch timings (Apple Silicon, model cached):

| Path | Wall time |
|---|---|
| Arch Q4_K_M, CPU | ~9.5 s (~8.3 s is model load + constant prompt prefix) |
| Arch Q4_K_M, Metal (warm) | **~2.3 s** |
| Arch Q4_K_M, Metal (first run) | ~15 s (one-time shader compile) |
| Supra 51M f32 | ~2 s |

The F16 SafeTensors Arch path loads ~3 GB and stays slower — use
`--quantized`. Next lever if per-dispatch latency ever matters more: a
`router serve` daemon holding the model plus a KV cache of the constant
prompt prefix (the routes JSON dominates the ~1300-token prompt and is
identical for every dispatch) — not needed at shadow-mode call rates.

## Packaging

Standalone crate (not a workspace member). `install.sh` ships the crate
sources in the manifest (`~/.seams/router/`), builds the release binary when
cargo is available (Metal automatically on Apple Silicon), installs it to
`~/.seams/bin/router` (where `seams route` looks first), and links
`~/.local/bin/seams-router`. No cargo ⇒ no binary ⇒ routing fails closed;
the install itself never fails on a router build problem. Skip explicitly
with `SEAMS_SKIP_ROUTER_BUILD=1`. Rebuilds stay incremental via the
persistent `~/.seams/.cache/router-target`.
