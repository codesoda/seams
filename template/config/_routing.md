# Capability Routing

Routing and tiers answer different questions. Keep them separate:

- **SEAMS tier** (see **Approval Tiers**) — consequence and blast radius: who must approve, what verification is mandatory, when a human is in the loop. Tiers are authoritative and never change because of routing.
- **Capability route** — what kind of work a single dispatch is (task variety, difficulty, uncertainty, breadth, reasoning need) and therefore the least expensive capability class that can do it reliably.

A route selects an abstract **capability class**, never a provider-specific model. The five classes — `utility`, `balanced_coder`, `frontier_coder`, `frontier_reasoner`, `adversarial_reviewer` — map to concrete `(model, thinking)` pairs in `_routing.toml`. Updating a preferred model is a registry edit, not a prompt or process change.

Every selection is a **(writer, reviewer) pair**, never a writer alone. The reviewer is the safety net that makes cheap or low-effort writers safe, so reviewer strength keys off the pair's risk — a downshifted or utility/balanced writer, Tier 3, risk flags, or escalation pressure selects the registry's **strong reviewer rung** — and the reviewer's model family always differs from the writer's (independence outranks strength when the two conflict). Outcomes in the ledger are pair outcomes; that is what makes the route corpus usable for router fine-tuning and prompt improvement later.

## What routing may and may not do

Routing **may**:
- Recommend a cheaper capability class for low-consequence work (mostly Tier 1–2 implementation, discovery, and verification lanes).
- Raise thinking effort within a class before escalating a whole class.
- Take a class's declared **downshift rung** — a cheaper `(model, thinking)` pair within the same class, often the same model at lower effort — but only when every pressure signal is absent: low reasoning demand, confident classification, first attempt, no prior failures, no floor applied, tier below 3. Any pressure blocks the downshift; escalation undoes it first.
- Escalate **effort-first** (cheapest rung first): a low-confidence classification raises writer thinking one rung and strengthens the reviewer; a failed attempt or prior failure escalates one full class up the registry's declared `escalates_to` chain (the issue's locked rule); both together do both.

Routing may **never**:
- Remove a human gate, reduce mandatory verification, or lower a tier.
- Route below a deterministic floor: Tier 3 planning runs `frontier_reasoner`, Tier 3 implementation runs at least `frontier_coder`, review always runs `adversarial_reviewer`.
- Downgrade because a task "looks easy": risk-flag domains (auth, authz, schema, billing, permissions, secrets, migrations) force Tier 3 floors regardless of the router's opinion.
- Choose a reviewer from the same model family as the artifact's author.

## Failure behavior

Every dispatch always gets a usable selection. If the router's output is invalid, missing, or the router binary is absent, the dispatch **fails closed** to the role's registry default — which mirrors the role's static frontmatter assignment exactly. `enabled = "off"` in `_routing.toml` disables routing entirely and reproduces today's behavior byte-for-byte.

`shadow` mode records what the router *would* have chosen without changing any dispatch; `enforce` mode applies routed selections only to the roles explicitly allowlisted in `[enforce]`.

## The reflection corpus

Every dispatch leaves a measurable trail regardless of routing enablement: the carve scope (`seam_scope`), the plan/report artifacts, the ledger's review/verification rounds, the route records (recommendation + policy overrides + actually-used model), and the **usage records**. `seams usage --collect` reads the persisted pi session files directly — session id and file path, model and thinking (from the session's own change events), per-message token counts (input/output/cache/reasoning), and dollar cost — so the numbers come from the store, never from a model's self-report. Joined per seam and lane, these answer the questions that decide the setup's future: which `(model, thinking)` pairs complete which task varieties reliably, at what measured cost, and where cheaper rungs would have held — evidence, not sticker prices.
