# Simplicity Standard

**Use the largest coherent seam scope, but the simplest sufficient implementation.**

Solve the approved requirement with the smallest reversible design consistent
with locked decisions, repository rules, and known risks. Add a mechanism,
abstraction, safeguard, configuration surface, or compatibility layer only when
justified by:

- a current requirement;
- a demonstrated failure or codebase constraint; or
- an irreversible or expensive-to-reverse risk.

Before adding complexity, ask:

1. Is it required now?
2. What concrete failure occurs without it?
3. Can it be added later without expensive rework?

If the answers are no, none, and yes, omit it. Reuse an existing local pattern
where one fits. Keep optional future hardening in non-scope rather than
implementing it speculatively.

This rule never overrides approved requirements, security/privacy boundaries,
migration safety, or other irreversible-risk controls. Do not add a Simplicity
section to artifacts; apply this as design judgment, not additional ceremony.
