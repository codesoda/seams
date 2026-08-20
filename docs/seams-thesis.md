# The Leverage Thesis — orchestration is the product, not the model

> Brian Armstrong just laid out how Coinbase keeps AI spend flat while token usage grows: **better defaults, better routing, better caching** — not friction and spend alerts. He's right, and we ship all three. But keeping spend flat is the *easy* half. The hard half is **leverage**: how much good, reviewed, shipped code comes out per sentence a human types. You don't buy leverage from a model. You engineer it into the harness.

Caps and alerts are friction; they suppress usage and tell you nothing. The wins are structural. In SEAMS — an opinionated multi-agent harness for production code changes — the cost levers aren't policy, they're architecture. And once cost is handled by design, the real game begins: **leverage and quality**, the parts a token dashboard can't see.

## What we built (and why it generalizes)

**1. Deterministic context — stop paying models to find things.**
Agents shouldn't burn tokens crawling plan files and grepping front matter to figure out where they are. SEAMS exposes a deterministic context layer — `seams state` / `seams progress` / `seams matter` — that hands an agent a lean, structured rollup (what shipped, what's in flight, what's *anomalous*, what's next) plus pointers to the few artifacts worth opening. Armstrong's "keep context lean" becomes **infrastructure, not discipline.** And `seams ask` logs every time an agent reaches past it — so the harness *learns what context to build next*. It's a stub today; tomorrow it's retrieval behind the same interface, evaluated against the real queries agents actually asked.

**2. Route by task — frontier for judgment, cheap for execution.**
"Humans shouldn't be choosing models." Agreed — and neither should every agent get the same one. Each SEAMS specialist is fit-for-purpose with its own pinned model: a frontier reasoner *plans and classifies risk*; cheaper models execute, verify, and report; and **review is deliberately cross-model**, so work is checked by a different mind than wrote it. The next step is automatic risk-tiering: let the strong model decide a change's tier, then hand the ~80% that's mechanical to a cheaper model. Frontier for planning; not for execution, where it's overkill.

**3. Cache as architecture, not an afterthought.**
Cache misses are the fastest way to torch a budget. SEAMS bakes every agent into a **self-contained, byte-stable system prompt**: the cacheable prefix never shifts, the volatile per-task brief sits at the end, project config is inlined *last*, and subagents run in-process so a warm prefix is reused across an entire session — and across seams, with extended retention. In one real session that was **~69% of input served from cache** (532k cached vs 238k fresh). Caching isn't a flag you flip; it's a layout you design for.

## The part the spend dashboards miss

A counter tells you a 500-token instruction kicked off 20k tokens of work. It won't tell you whether that was **leverage or waste**. So I watch **two ratios**: *human-input : total tokens* — proof you can drive a whole process without babysitting it — and *human-input : total diff size* — proof the process actually *produced* something, not just burned tokens. What's left is the only thing that ultimately matters — *was the output any good* — and it is insanely hard to measure. That's not a reason to ignore it; it's the reason SEAMS is **layered**: the largest coherent seams that remain reviewable as one outcome, an adversarial cross-model review layer on top, and a human-in-the-loop gate for the messiest, most complex 5%. You can't yet measure "good," so you **engineer the structure that produces it** — that's where the harness beats the model.

**Deterministic where you can be; adversarial where you must be.** Routing and caching buy you *cheap*. Smallest seams, cross-model review, and tier gates buy you *good*. Cost flat is table stakes. The prize is sustainable leverage — exponential output per human token that you'd actually merge.

---

### Tweet hook (backbone)

> Everyone's optimizing AI *cost*: defaults, routing, caching. That's the easy half.
>
> The hard half is **leverage** — value per human token. You don't get it from a model. You engineer it in the harness:
> • deterministic context (agents stop crawling to orient)
> • route by task (frontier plans, cheap executes, models review each other)
> • cache as architecture (~69% of our input is a cache hit, by design)
>
> Deterministic where you can be. Adversarial where you must be.

— Chris Raethke · building SEAMS
