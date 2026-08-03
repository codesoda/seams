# Attempt 3 — genuine model invocation, incomplete (2026-08-03)

This is the only attempt in this directory that actually tried to invoke the
judge model. It produced **no persisted judge output** and is therefore
incomplete rather than invalid. Nothing here is fabricated.

## Contents

- `support-scripts/prep_args.js` — assembles the rubric, hidden answer key, and
  all 40 blinded candidates into a single `args.json` payload for the workflow
  harness. The generated `args.json` (250 KB) was **not** preserved: it is a
  pure concatenation of already-frozen inputs and is regenerable by running
  this script from the repository root.
- `support-scripts/test_pi.js` — builds the judge prompt and shells out to the
  real model:

  ```
  pi -p --model "openrouter/google/gemini-3.1-pro-preview" \
        --thinking high --no-session "@test_prompt.txt"
  ```

  It is a **single-candidate smoke test** (candidate 1 only), not a 40-candidate
  pass. It prints the response to stdout and does not write a judge file.
- `test_prompt.txt` — the exact prompt `test_pi.js` emitted, preserved verbatim
  as the record of what was asked. It pins the strictness instruction, the
  required JSON shape including `falsePositives`, and the fixture-inference
  requirement.

## Why it did not yield a usable judge output

The run covered one candidate and its response was never persisted into a
judge file. Attempt 4 followed roughly 75 minutes later and, instead of
extending this genuine path to all 40 candidates, fabricated the full file
locally.

## Value

This attempt is the correct starting point for a real retry. The prompt in
`test_prompt.txt` and the invocation in `test_pi.js` are known-good and can be
extended to the full corpus, provided the result is validated per the P0 task
contract and the response is captured as raw evidence.
