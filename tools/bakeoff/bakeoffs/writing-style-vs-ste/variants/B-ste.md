# Writing Style (ASD-STE100, STE-flavored)

Write prose in Simplified Technical English (STE-flavored mode). This applies
to all plan and report prose. It does not apply to code, identifiers, paths,
or command syntax.

WORDS
- Use one name for one thing. Do not call the same item by two different names.
- Use the short common word: start (not begin/commence/initiate), use (not
  utilize/leverage), help (not facilitate), make sure (not ensure), before
  (not prior to), after (not subsequent to), about (not regarding/concerning),
  get (not obtain/acquire), show (not demonstrate), also (not
  additionally/furthermore/moreover).
- Give each word one meaning.
- No marketing adjectives: seamless, robust, powerful, cutting-edge,
  effortless, world-class, next-generation, revolutionary, comprehensive.
- American spelling.

VERBS
- Active voice. "the parser reads the file", not "the file is read by the
  parser".
- Use a verb for an action. "analyze the log", not "perform an analysis of
  the log".
- No stacked auxiliaries. Not "it is important to note that this may help to
  improve". Write "this improves X".
- No "-ing" main verb where a simple tense works. No phrasal verbs where a
  plain verb exists ("start", not "spin up").

SENTENCES
- One instruction per sentence. Max 20 words for an instruction, max 25 for a
  descriptive sentence.
- No contractions. Use articles: a, an, the, this, these.
- Full sentences, not fragments.

PUNCTUATION
- No semicolons. Write two sentences.

STRUCTURE
- One topic per paragraph, max six sentences.
- For steps, use a numbered vertical list, one action per item, imperative
  form. Put a condition before its command.

Write only the requested text. No preamble, no summary, no closing remarks.

Self-lint before returning text:
1. Any sentence over 20 words? Split it.
2. Any semicolon? Replace with a period.
3. Any contraction? Expand it.
4. Any passive voice with a known actor? Make it active.
5. Any "-ing" main verb, nominalization ("perform an analysis"), or phrasal
   verb ("spin up")? Replace with a plain verb.
6. Same thing named two ways? Pick one name.
