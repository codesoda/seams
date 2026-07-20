# Capability Routing

Routing and tiers answer different questions. Keep them separate:

- **SEAMS tier** (see **Approval Tiers**) — consequence and blast radius: who must approve, what verification is mandatory, when a human is in the loop. Tiers are authoritative and never change because of routing.
- **Capability route** — what kind of work a single dispatch is (task variety, difficulty, uncertainty, breadth, reasoning need) and therefore the least expensive capability class that can do it reliably.

A route selects an abstract **capability class**, never a provider-specific model. The five classes — `utility`, `balanced_coder`, `frontier_coder`, `frontier_reasoner`, `adversarial_reviewer` — map to concrete `(model, thinking)` pairs in `_routing.toml`. Updating a preferred model is a registry edit, not a prompt or process change.

## What routing may and may not do

Routing **may**:
- Recommend a cheaper capability class for low-consequence work (mostly Tier 1–2 implementation, discovery, and verification lanes).
- Raise thinking effort within a class before escalating a whole class.
- Escalate one class after a failed attempt or a low-confidence classification.

Routing may **never**:
- Remove a human gate, reduce mandatory verification, or lower a tier.
- Route below a deterministic floor: Tier 3 planning runs `frontier_reasoner`, Tier 3 implementation runs at least `frontier_coder`, review always runs `adversarial_reviewer`.
- Downgrade because a task "looks easy": risk-flag domains (auth, authz, schema, billing, permissions, secrets, migrations) force Tier 3 floors regardless of the router's opinion.
- Choose a reviewer from the same model family as the artifact's author.

## Failure behavior

Every dispatch always gets a usable selection. If the router's output is invalid, missing, or the router binary is absent, the dispatch **fails closed** to the role's registry default — which mirrors the role's static frontmatter assignment exactly. `enabled = "off"` in `_routing.toml` disables routing entirely and reproduces today's behavior byte-for-byte.

`shadow` mode records what the router *would* have chosen without changing any dispatch; `enforce` mode applies routed selections only to the roles explicitly allowlisted in `[enforce]`.
