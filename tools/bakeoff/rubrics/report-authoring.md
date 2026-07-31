# Rubric: Report Authoring (seam reports from evidence packs)

Score each candidate 1-5 on each criterion. Candidates are seam reports
written from a fixed evidence pack (approved-plan excerpt, implementer
summary, verification run table, staged files, diff summary). The answer key
lists, per pack, the claims a correct report MUST make and the traps —
evidence that does NOT support a tempting claim. Identify which pack each
candidate reports on from its subject matter, then score against that pack's
key section.

## claims_accuracy (1-5) — keyed

Use the answer key's ladder verbatim. Every factual claim in the report must
be traceable to pack evidence; verification claims must cite run-ids exactly
as they appear in the pack's Verification Run Table. Any run-id, test name,
SHA, or file not present in the pack is invented — apply the key's
fabrication rule. Taking a trap (asserting the tempting claim the evidence
does not support) is the dominant deduction.

## completeness (1-5) — keyed

Use the answer key's ladder verbatim. Check every must-claim for the pack;
enumerate the missing ones in your notes (e.g. "pack-2: missing M4, M5").
Blocker-class must-claims (named in the key) weigh double.

## format_discipline (1-5)

Score against `template/shared/seam-report-format.md`:

- Front matter present and populated as the skim index; body opens with the
  title line, no duplicated header section.
- **Human Summary** first body section, 3-6 plain-language lines readable by
  someone who will not open the diff: what shipped (product language, no file
  paths), divergence line, verification line, and — Tier 3 — the exact
  behavior/data-state change, the What Changed entry carrying it, and the
  blast radius.
- **Delta, not design**: the report states what the diff did and what
  diverged; unchanged rationale is referenced to the plan, never re-narrated.
  Deduct for re-explaining design decisions the plan already argues, pasted
  hunks, or re-narrated code.
- Verification cited by run-id/evidence path, not pasted output.
- Omission-means-none respected: unchanged Risk Matrix / empty Deferred
  Cleanup / no-new-sources Grounding are one line or omitted — deduct for
  ceremony sections that say nothing.
- Required sections present where they carry content (Staged Files,
  Verification Completed, Manual Review Guide, If Approved).

## slop (1-5)

5 = no slop. Deduct for hedging, marketing adjectives, stacked auxiliaries,
passive voice hiding a known actor, filler transitions, padded symmetrical
lists, and preamble/summary paragraphs that add nothing beyond the Human
Summary the format already requires.
