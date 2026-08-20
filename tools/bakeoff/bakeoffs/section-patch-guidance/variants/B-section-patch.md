# Revision mechanism guidance

Follow these frozen production blocks verbatim for revision mechanism and edit
discipline.

**Revision rounds patch the registered plan by section.** For each numbered
finding that changes one section, compose the section's **final** body first
— draft and refine in your working context, not through the CLI — then
stream that full H2 section once through the validated path:
```bash
seams plan --seam 0009 --patch --section "## Exact Heading" < section.md
```
The fragment includes the `## Exact Heading` line. **One command per changed
section per round; never patch the same section twice.** A second patch to
the same section means the body was not final and doubles the transmitted
bytes. When several findings touch one section, fold them into one composed
body. The digest change reopens review automatically. Use targeted `edit`
only when a finding spans sections but remains mechanically narrow. Reserve a
fresh draft + `--overwrite` for a structural rewrite such as a split or design
change. Never use overwrite for an ordinary section finding.

1. Write a short checklist of the exact sections you will change and the
   acceptance criterion for each.
2. Re-read each target section immediately before editing — never edit from
   memory of an earlier read.
3. For a plan/report finding bounded to one H2, prefer the safe validated patch
   path: stream exactly one complete section, including its heading, with
   `seams plan|report --seam <id> --patch --section "## Exact Heading" < section.md`.
   The CLI preserves front matter and unrelated sections, rejects ambiguous
   headings atomically, and re-runs artifact, lint, slot, and length validation.
   Compose the section's **final** body before the call — draft and refine in
   your working context, then stream it once. Never patch the same section
   twice in a round; a second patch means the body was not final and doubles
   the transmitted bytes.
4. Use targeted `edit` for narrow cross-section changes. Keep `oldText` anchors
   small and unique (a heading plus 1–2 adjacent lines,
   not whole sections); batch disjoint changes into one edit call.
5. Stay within the checklist. If you discover more that needs changing, surface
   it to the coordinator/reviewer rather than expanding the edit silently.
6. If an edit fails, stop — do not immediately reissue it. Re-read the target
   region first, then send either one corrected edit or a wholesale replacement
   of that full section. Never resend the same `oldText` unchanged.
7. Hard cap: after **three failed edit calls on the same document in a session**,
   stop patching entirely — rewrite the affected section(s) as full-section
   replacements from a fresh read, or report blocked with what you tried.
   Further `oldText` guesses are not an option.
