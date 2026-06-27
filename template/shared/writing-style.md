# Writing Style

How SEAMS agents write. Two targets, two rules.

## Instruction/process prose (these prompt + config files)

Terse. Drop articles, filler (just/really/basically/simply), hedging, and
pleasantries. Fragments fine. Short synonyms (big not extensive, fix not
"implement a solution for"). Say each rule once; link instead of repeating. Never
drop a technical rule, exact path, command, flag, field name, or tier semantic to
save words.

## Artifact bodies (seam plans + seam reports)

Same terse prose **plus** tier-proportional depth. Write the body so the
implementer can follow it closely with zero architecture decisions left open —
keep every exact file, symbol, signature, data shape, error mapping, and
verification command. Cut everything that is not load-bearing: no decorative
restating, no re-explaining what front matter already says, no narrating intent
the code makes obvious.

Reference shared rules and project config **by name** — **Approval Tiers**,
**Verification Policy**, **Branching Strategy**, **Boundary Drift Rules**, etc.

**Depth scales with tier** (**Approval Tiers**):

- **Tier 1** — docs/config/test-only. Discovery and Design Decisions 1-3 lines
  each; skip "options considered" when one approach is obvious; risk matrix may be
  "None material."
- **Tier 2** — mechanical/no-behavior-change. Short Discovery; Design Decisions
  only for the one real choice.
- **Tier 3** — behavior/schema. Full rigor: complete Discovery, options-considered
  Design Decisions, full risk matrix, and the Tier 3 Callout.

Reviewers flag artifacts whose length is disproportionate to their tier.
