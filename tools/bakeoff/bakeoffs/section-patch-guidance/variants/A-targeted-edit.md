# Revision mechanism guidance

Follow these frozen production blocks verbatim for revision mechanism and edit
discipline.

**Revision rounds edit the registered plan in place** — one targeted `edit`
per numbered finding (the digest change reopens review automatically); never
re-stream the whole body. Reserve a fresh draft + `--overwrite` for a
structural rewrite (the reviewer asked for a split, or the design changed).

1. Write a short checklist of the exact sections you will change and the
   acceptance criterion for each.
2. Re-read each target section immediately before editing — never edit from
   memory of an earlier read.
3. Keep `oldText` anchors small and unique (a heading plus 1–2 adjacent lines,
   not whole sections); batch disjoint changes into one edit call.
4. Stay within the checklist. If you discover more that needs changing, surface
   it to the coordinator/reviewer rather than expanding the edit silently.
5. If an edit fails, stop — do not immediately reissue it. Re-read the target
   region first, then send either one corrected edit or a wholesale replacement
   of that full section. Never resend the same `oldText` unchanged.
6. Hard cap: after **three failed edit calls on the same document in a session**,
   stop patching entirely — rewrite the affected section(s) as full-section
   replacements from a fresh read, or report blocked with what you tried.
   Further `oldText` guesses are not an option.
