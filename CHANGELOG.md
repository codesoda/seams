# Changelog

All notable changes to SEAMS are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed
- Derive operator-facing `seams record` suggestions from the stage legality matrix and name recovery when no record is legal, preventing state and record-audit guidance from directing operators into rejected transitions (#88).

## [0.5.0] - 2026-08-25

### Added
- **Workflow-run breadcrumbs, run artifacts under truth, and ledger
  fast-forward checks (#75 v1, R7/R14).** New `seams workflow` family:
  `launched` records a flight-plan breadcrumb `{run id, workflow, declared
  phases}` in a stage-machine-isolated sibling log
  (`.seams/<issue>/records/workflows.jsonl` — breadcrumbs can never move a
  stage or corrupt ledger legality); `completed` records the outcome with
  computed divergence (divergence = missing phases or a non-gate-ready exit
  — by-design R14 fast-forward skips are recorded but never counted);
  `result` copies the workflow's returned JSON payload into
  `.seams/<issue>/records/workflows/<run-id>.json` (truth stays
  self-contained — traversal and non-JSON rejected); and `workflow ff
  --seam <id> --phase <kind>` answers the resume question — "is this phase
  already recorded and current against the binding hash?" — in one cheap
  read-only call (~150ms), deriving currency from the durable stage machine.
  Relaunching a completed seam workflow with identical args fast-forwards
  every work phase with citations, zero re-execution, zero new records
  (proven live: relaunch at ~1/5 wall time, ~1/3 spend, all of it cheap
  checks).
- **Workflow settings defaults ship with the project (GH-84, #75 R8).**
  `template/workflows/settings.json` ships `{"persistAgentSessions": true}`
  and `seams build` installs it to the project-local
  `.pi/workflows/settings.json` (read by the pi-dynamic-workflows fork with
  precedence global → project-local → per-project override), keeping
  workflow specialist transcripts joinable from the ledger's recorded
  `session_file` paths. Set-when-absent: an explicit
  `persistAgentSessions: false` survives rebuilds — even `--force`;
  deleting the file restores the shipped defaults on the next build.
- **Author instruments: babysitter and fixture-drive.**
  `tools/babysitter/` — a launchable pi system prompt (front matter drives
  model/thinking, parsed by `babysit.sh` the way `run_coordinator` boots the
  coordinator) for an advisory-only observer that watches a live SEAMS
  session through truth artifacts alone, hints as its single write channel.
  `tools/fixture-drive/` — a hermetic benchmark harness that drives a frozen
  toy project end-to-end through the shipped seam workflows at any seams
  commit and appends quality/speed/cost rows keyed by `{seams_sha,
  fixture_version}` to a committed corpus (first four rows: the GH-75 exit
  drives — t2 end-to-end $3.68, R14 relaunch $1.08, t1 micro-audit $1.69,
  all gate-ready).
- **seamsd: master-plan card fills the pre-seam lane gap.** Projects in
  master-plan territory (no active seam yet) now render an accessible card —
  pulse, plan title, stage and agent badges, latest event — instead of an
  empty lane.
- **Coordinator routes t1/t2 seams to the saved seam workflows (#75 v1,
  R1/R10/§2).** The coordinator prompt now launches `workflow('seam-t1')` for
  t1 seams (replacing the coordinator-driven fixer lane) and, after plan
  approval, `workflow('seam-t2')` for t2 execution — same specialists on
  deterministic rails via `agentType`; t3 keeps the full agent ceremony.
  Scoping is unchanged: seam-scoper proposes, the coordinator confirms tier;
  the tier selects the lane. The coordinator records the launch breadcrumb
  (`seams workflow launched`, passing the run id into the workflow args) and
  backstops the run's close-out (`seams workflow result` / `completed
  --status aborted` for a crashed run). Workflows never wait for humans —
  they end at human gates with a structured `gate-ready` / `escalation` /
  `budget-blown` payload the coordinator handles: gate-ready → ship tail +
  user brief + next seam; escalation → present evidence, relay the human's
  decision, relaunch (a NEW run id; R14 fast-forwards recorded phases);
  budget-blown → a checkpoint never a failure — present `{spent,
  where-it-went}`, human grants or re-scopes, relaunch fast-forwards. t1
  micro-audit findings stay advisory (R16): presented to the human, never
  auto-opening review rounds.
  fast-forward checks (#75 v1, R7/R14).** New `seams workflow` command group:
  `seams workflow launched` records the flight-plan breadcrumb ({run id,
  workflow name, declared phases}; run id generated and echoed when omitted)
  and `seams workflow completed` records the completion/divergence breadcrumb
  (status, phases completed vs skipped, phases never entered, run-artifact
  reference) — both append-only in `.seams/<issue>/records/workflows.jsonl`,
  a sibling log beside the records ledger (D1 decided at implementation: the
  stage machine's legality derivation never reads breadcrumb rows, so they
  cannot corrupt it). Identical re-records are restart-safe no-ops;
  conflicting or malformed breadcrumbs are rejected with exit 1 like any
  illegal record. `seams workflow result` copies a run's returned JSON
  payload into truth at `.seams/<issue>/records/workflows/<run-id>.json`
  (traversal-shaped run ids and non-JSON payloads rejected). `seams workflow
  ff --seam <id> --phase <implement|verify|report|review|handoff>` is the
  R14 phase-entry check: one cheap read-only call, one stable JSON answer
  (`seams.workflow-ff.v1`) — recorded? current against the binding hash?
  fast_forward=true means cite, don't re-execute — with the stage machine as
  the sole currency authority. The shipped `seam-t1`/`seam-t2` workflows now
  record the launch breadcrumb in Phase 0, run the ff check at every
  checkable phase entry, and close out by copying the run payload + recording
  completion. Tests: `tests/seams-workflow-run-scenarios.sh`.
- **Canonical saved seam workflows `seam-t1` and `seam-t2` (#75 v1, R4/R5/R14/
  R15/R16).** SEAMS now ships two pi-dynamic-workflows saved workflows in
  `template/workflows/` — deterministic seam executors that bind to the
  shipped specialist agents via `agentType` (shared personnel, R1) and record
  all work through the seams CLI so the stage machine enforces legality
  regardless of orchestrator (R2). Both start with a Phase-0 brief (one
  small agent reads `seams hint list` + the seam's verification packet once;
  the script injects the brief into every later agent prompt, R5), make every
  phase idempotent against the ledger (relaunch = fast-forward, R14), end
  with the seam-github stacked draft-PR handoff anchored to the ledger's
  recorded SHA (R15), and never wait for humans — each run ends at the human
  gate with a structured `gate-ready` / `escalation` / `budget-blown` payload
  (§2 hard rule, R10 v1). `seam-t2` adds one schema-validated blockers-only
  adversarial pass whose JSON Schema structurally requires non-trivial
  evidence on every blocker (R3) plus at most one fix round; `seam-t1` ends
  with the R16 micro-audit backstop — a small-tier, fresh-context,
  schema-validated, blockers-only audit whose findings return to the
  coordinator as advisory data and never open review rounds. Install:
  `seams setup` / `seams build` (and the `rebuild = true` live pickup) now
  copy shipped workflows into the project's `.pi/workflows/saved/` beside the
  baked `.pi/agents/`, git-ignore `/.pi/workflows`, and prune orphaned
  SEAMS-owned workflows via the same sidecar-manifest pattern as agents;
  `template/workflows/**` ships in the install manifest. Tests:
  `tests/seams-workflows-scenarios.sh`.
- **External PR feedback capture: escape analysis, gate attribution, and a
  real-world defect corpus (#66).** New read-only `seams pr-feedback
  [--seam <id>] [--since <ts>] [--json]` extends the `seams handoff`
  GitHub-resolution machinery (PR identity proven from the ledger's recorded
  full commit SHA — never branch names — now also for shipped seams at stage
  `complete`) to sweep a seam's PR for review comments and threads (verbatim
  body, author, file/line anchor, GraphQL thread-resolution status, parent
  review verdict), bot annotations (author type distinguishes `human:<login>`
  from `bot:<app>`, with a `bot_apps` allowlist in `seams.toml` for
  app-authored comments whose API type degrades to User), review verdicts
  with prose, and failed CI checks (names + conclusions, never full logs).
  Each item lands as an append-only `external_feedback` ledger record
  (schema documented next to the writer in `bin/seams.sh` — seam id, PR
  number, commit-SHA anchor, source, path/line, verbatim body, thread
  status, capture timestamp, stable citable `feedback_id`), deduplicated by
  comment id so re-running adds nothing. `--triage <id> --disposition
  <escaped-defect|style-nit|question|false-positive|praise-noop>` appends a
  separate `feedback_triage` record (re-triage appends, latest wins —
  captured facts are never rewritten); `escaped-defect` requires `--gate
  plan|verification|adversarial-pass|lint|none` attributing the gate that
  should have caught it, and a bot/CI finding triaged `escaped-defect`
  requires `--details` confirming the defect is real (else it records
  `false-positive` — bot-precision data). Consumption: `seams state` (text +
  JSON `external_feedback` key, present only when records exist) surfaces
  captured/pending-triage counts and escaped defects to the next seam;
  actionable escapes route to t1/t2 follow-up seams (never t3 by default)
  citing the `ef-…` record id; the #64 reflector consumes `external_feedback`
  records as escape-analysis ground truth; and escaped defects accrete into a
  bake-off fixture corpus (backlog row `escaped-defect-corpus` +
  `tools/bakeoff/tasks/2026-08-24-escaped-defect-corpus.md`). Guard rails
  (normative): capture is read-only against GitHub, and captured feedback
  never auto-opens review rounds, never auto-invalidates approvals, never
  auto-triggers work. Prompts: `coordinator.md` (capture at
  reconcile/post-merge, batched triage, t1/t2 escape routing) and
  `context-commands.md` (command reference).
- **Reflect & refine: cross-vendor post-seam learning loop, budgeted hint
  lifecycle, and promotion of recurring findings (#64).** SEAMS now closes
  the loop on its own telemetry instead of re-litigating the same defect
  across seams. (1) *Reflection packet* — `seams reflect [<seam-id>]` emits a
  `seams.reflection.v1` JSON packet of deterministic ledger/usage data only
  (per-record wall clock, review rounds with verbatim `--details`,
  verify-run/escalation counts, digest currency, cost per role from
  `usage.jsonl`, hints, promotions, and `external_feedback` records when
  present — the #66 ground-truth input, consumed present-if-available). It is
  batch-first: no argument reflects over every artifact, which is what
  exposes cross-seam recurrence. (2) *Cross-vendor agent pair* — new
  `seam-reflector` prompt (Anthropic pin) classifies each round substantive
  vs ritual, traces cascade chains, and may only record observations that
  cite a ledger record or metric and would have changed an outcome
  ("everything was fine" is a legal output); new `seam-refiner` prompt
  (OpenAI pin — a deliberately different vendor, the observe/write split is
  also a family-blind-spot split) is the only writer, via `seams hint add`.
  The coordinator launches both post-handoff in the background — the next
  seam's scope record is never gated on reflection. (3) *Hint lifecycle* —
  `seams hint add|list|rm|merge`: one-line `trigger condition -> what to do
  differently` format (arrow enforced on `add`/`merge`), and a hard
  per-project cap (default 12, `hints_cap` clamped to 15) at which `add`
  FAILS until the caller merges (`merge <n> <n> --into`) or evicts (`rm`).
  (4) *Mining pass + promotion* — `seams mine [--json]` scans review-verdict
  details across the ledger; a normalized finding recurring across >=2
  artifacts is presumptively a template/lint defect, and `seams mine
  --promote <key> --fix "<ref>" [--hint <n>]` records it in
  `.seams/promotions.jsonl`, marks the class **illegal as a review finding**
  (`seams record` warns on a matching `changes_requested` from then on), and
  deletes the source hint(s) in the same change — hints are a staging
  buffer, not a destination; the upstream fix itself always lands via a
  reviewed PR. (5) *Reviewer calibration harness* — new bake-off work order
  (`tools/bakeoff/tasks/2026-08-24-reviewer-round-appetite-calibration.md`
  plus backlog row) pointing the harness at reviewer round appetite: seeded
  defects, two-round protocol with a deterministic scripted revision, pass =
  all defects caught AND <=2 rounds AND zero out-of-charter findings — the
  scorecard that gates mining-pass prompt changes before they ship. The
  experiment is execution-ready under
  `tools/bakeoff/bakeoffs/reviewer-round-appetite/`: full-cell run configs
  for both reviewer roles, frozen byte-copies of the incumbent prompts as
  variant briefings, and a deterministic scorecard generator
  (`support-scripts/score-appetite.mjs` — recall %, mean rounds-to-converge,
  out-of-charter count, round-2 new-material, pass rate) with a
  synthetic-data self-test (`tools/bakeoff/tests/score-appetite-selftest.mjs`)
  proving the harness emits the registered scorecard format. The funded
  model run itself (~$15–30, estimate stated in the task file) remains
  gated on explicit cost approval per `tools/bakeoff/AGENTS.md`; no
  reviewer evidence exists until it executes, and none may be fabricated.
- **Decidable review gates: round caps, blocker/note severity floor,
  lint-not-review, and loop-spiral escalation (#62).** Every review gate now
  has a terminating decision procedure. (1) *Severity floor* — at the three
  pre-commit review gates (master plan review, seam plan review, and the
  generated-report pass from #61) every `changes_requested` finding carries a
  `[blocker]` or `[note]` tag (or a `severity: blocker|note` line);
  `seams record` rejects findings without a severity and all-notes verdicts
  (an all-notes verdict is `approved_with_notes` by definition — only
  blockers open a round), and flags a `[blocker]`-tagged note inside an
  approval as a category error. (2) *Round caps, enforced at record time* —
  `changes_requested` rounds per review loop are tier-capped (t1/t2: 1;
  t3 and the master plan: 2; table-driven in one place, `review_round_cap`,
  for the tier-parameterization work in #63); an approval resets the loop
  counter. An over-cap verdict is rejected and prints a compact **escalation
  packet** for the human — gate, tier, cap, per-round blocker/note counts,
  pointers to `seams feedback`/`seams summary` for deltas and cost, and the
  four options: accept-with-notes, one human-authorized extra round
  (`--escalate "<who authorized / why>"`, stored as `escalation` in the
  record — the only path through the cap), re-scope, or one round from a
  differently-primed reviewer. (3) *Lint-not-review* — `seams matter --check`
  now covers the measured ritual-finding surface: body length vs tier
  guideline (hard cap fails without a `length_waiver`; guideline overage is
  a note), Human Summary constraints (file-path-shaped lines fail a report,
  note a plan; ~20-line bound noted), `TODO @agent: CH-XXX` citation shape,
  and the present-tense comment rule — and a lint-clean artifact is the
  CLI-enforced precondition for review verdicts at these gates, so a finding
  a lint could have expressed is structurally illegal (lint-shaped
  `changes_requested` findings are additionally flagged). Reviewer prompts
  (`master-plan-reviewer`, `seam-plan-reviewer`, `seam-report-reviewer`) gain
  the severity discipline, the lint-illegality rule, the repository/state-
  fact citation rule (a blocker asserting a repo/state fact must cite the
  command output proving it), and lose language licensing style/length
  findings; the coordinator gains the loop-spiral escalation protocol
  (round 3+ at any gate is an anomaly routed to the human, never routine).
- **Tiered ceremony: t1 fixer / t2 minimal / t3 full — tiers select which
  stages exist (#63).** The tier no longer modulates only the approval gate;
  it selects the stage set per the normative stage-existence matrix in
  **Approval Tiers** (`template/config/_tiers.md`), table-driven in one place
  (`tier_cap()`) so the decidable-gates work (#62) can bind round caps and
  severity floors to it. **t1 (fixer)**: the whole lifecycle rides the scope
  artifact — one-line scope record with a required `--details` tier
  justification, new `t1_fix` stage, fixer-style change, one executed
  `seams verify` recorded as `verified --evidence <run-id>` on the scope (the
  non-negotiable floor; the CLI rejects verified-without-evidence and
  commits without a tree-bound verified), then commit/handoff records — zero
  plan/report documents, zero review rounds, fully resumable from the ledger,
  and `seams state` never prints plan/report record commands for it.
  **t2 (minimal)**: brief plan, one plan-review round max, generated report
  whose Human Summary is replaced by a "(not authored below Tier 3)" stamp,
  one blockers-only pass, no human gate. **t3 (full)** is unchanged.
  **Tier changes are ledger records with asymmetric friction**: any agent
  escalates free and unilaterally (`--outcome escalated --target <2|3>
  --source agent-session:… --details "<reason>"`, idempotent, overrides the
  front-matter tier including the t3 human-gate requirement); de-escalation
  is rejected without a human source (`--outcome deescalated … --source
  human:<who>`). `seams progress` reports the tier distribution per run (text
  line + `tiers` counts in `seams.progress.v1`). Prompts route the tiers:
  the coordinator gains the t1 fixer lane and enforces the asymmetry, the
  scoper proposes the tier with its recorded one-line justification (no
  upward bias — escalation is the cheap recovery), and `seam-fixer` gains a
  Tier 1 seam mode alongside CI-fix mode. Master-plan text amendments are t1
  by definition.
- **Evidence-first reporting: the seam report is generated, not authored
  (#61).** `seams report --seam <id> --from-verification` deterministically
  assembles the report from the ledger + verification packet — binding stamp
  (front matter carries `generated: from_verification`, `binding_scheme`,
  `binding_hash`, `plan_path`), a per-criterion table (`criterion | check
  command | PASS/FAIL/N-A | evidence run-id`), diff manifest, slot records,
  and evidence runs — zero model tokens, byte-reproducible for a given
  ledger + tree, exempt from the prose length gate. PASS/FAIL cite `current`
  evidence only (a recorded slot's criterion is satisfied by its committed
  slot record's bound evidence); a FAIL row routes directly to the
  implementer; `--na c<k>="<reason>"` marks a criterion N-A and refuses an
  empty reason (unexplained N-A is illegal output). The model authors exactly
  two sections — Human Summary and Risk Notes and Deferred Cleanup — via
  `--patch`, and they are preserved across `--overwrite` regeneration; prose
  edits never flip the binding hash, so authoring the summary triggers zero
  re-verification. Prompt pipeline updated to match: the verifier becomes the
  **verifier-reporter** (executes the plan's acceptance criteria per the
  packet's incremental rule, records `verified`, generates the report; primed
  "do not trust the implementer" — its inputs are the approved plan + packet,
  never the implementer narrative), the reporter is reduced to authoring the
  two prose sections, and the report-review loop is replaced by **one
  blockers-only adversarial pass** with an enumerated four-point charter —
  [evidence] authenticity, [coverage] of criteria, [scope]/blast radius,
  [summary] accuracy — blockers route once (implementer for code, reporter
  for the summary) with at most one re-pass; everything else rides as
  `approved_with_notes`, and format/length findings are lint territory.
  `seams record` flags untagged `changes_requested` findings on a generated
  report against the charter (advisory; hard enforcement lands with the
  decidable-gates work, #62). Plan-side prerequisite: acceptance criteria
  must be decidable — each names its check command or concrete observable —
  and a criterion with no executable check is a plan-review blocker
  (seam-plan format, planner, and plan-reviewer prompts updated).
- **Verification packet.** `seams diff <seam-id> --packet [--json]` emits one
  deterministic, ledger-resolved artifact — the single input for
  post-implementation verification, adversarial review, and handoff — with six
  sections of machine-recorded facts only: the reviewable diff (staged;
  multi-slot: recorded slot commits plus the staged final slot), its binding
  hash (`seams-diff-binding-v1`, a content hash of the reviewable code state
  that excludes `.seams/` so prose edits to plans/reports never flip currency),
  plan binding (path, digest, criteria check commands, checklist ids), slot
  records with `merge-base --is-ancestor` ancestry, the evidence ledger (every
  `seams verify` run with command, exit code, evidence-file integrity, and a
  computed currency flag: `current` / `stale` / `tampered`), and
  review-history refs. `--json` emits the schema-stable `seams.packet.v1`;
  both renderings are byte-reproducible for a given ledger + tree (generation
  time lives only in the `generated_at` envelope). `seams verify --seam` now
  stamps the binding hash into each evidence file's provenance header so
  packet consumers can apply the incremental-verification rule mechanically:
  cite `current` runs by run-id, execute only stale/tampered/absent checks.
  Verifier and report-reviewer prompts consume the packet instead of composing
  raw `git diff --cached` plus separate `seams` calls. (#59)
- **Split digest binding: verified evidence binds the code tree, approvals
  keep the artifact digest (#60).** `verified` records now carry a `tree_hash`
  bound to the staged/cumulative change (the recorded final commit's tree once
  one exists, else the tree `git commit` would create), computed by the single
  `seam_tree_hash` resolver shared with the verification packet's binding hash
  (#59). A verified record is current iff its tree hash equals the current
  seam tree, so report/plan prose edits never stale executed evidence — the
  GH-1334 citation race (report edit → forced re-verify → stale citation →
  another round) completes with zero re-verifies — while any staged code change
  flips it stale and resumes the implementation loop. The commit gate
  strengthens: `committing`/`committed` on verified-gated artifacts require a
  verified record whose tree hash equals the exact tree being committed
  (direct tree equality replaces the digest chain through prose). Evidence
  citations resolve by coverage, not run-id identity, across the seam's plan
  and report records: `seams state` (text + `--json` `verified_citation`)
  surfaces `citation satisfied by run <id>`, and `seams record --show` reports
  each verified record's `tree binding:` currency. Review/human approvals keep
  byte/projection digest binding exactly as before. Migration: legacy verified
  records without a tree hash are stale in flight (one fresh verify per
  in-flight seam) but keep already-shipped seams intact via the pre-split
  byte-digest rule. Reviewer/reporter/verifier prompts state that stale run-id
  citations with current tree coverage are not findings.
- **Interactive worktree cleanup.** Running `seams cleanup` without arguments
  from the main checkout now lists registered SEAMS worktrees with their
  purpose, progress, and done state, supports multi-selection, and reuses the
  existing archive-and-delete safety path.
- **Validated section patches for plan/report revisions.** `seams plan|report
  --seam <id> --patch --section "## Exact Heading"` replaces one exact,
  unfenced H2 section while preserving front matter and unrelated sections. It
  re-runs artifact metadata, fence, plan, slot, and length validation. Successful
  command telemetry records effective create/overwrite/patch mode plus input
  bytes; failed patch rows retain requested patch diagnostics.
- **Projection-bound approvals for slot-declaring seam plans.** New reviewer
  approvals use `seams-plan-review-v1`, binding every non-slot-section byte plus
  the canonical Verification-command multiset; human approvals use
  `seams-plan-human-v1`, binding every byte outside `commit_slots` and the
  Planned Commits section. Valid slot re-cuts therefore preserve the human gate,
  while command changes re-gate the reviewer and all other plan edits re-gate
  both. Pre-upgrade approval records retain whole-file comparison and incur one
  reapproval after their first byte edit because historical projections cannot
  be reconstructed.
- **Durable session lineage and supported session inventory.** The pinned
  pi-subagents runtime now writes Pi `parentSession` headers plus explicit,
  versioned top-level/nested lineage entries for persisted children. Session
  collection validates those entries against the current child ID so ordinary
  Pi forks, primary sessions, and legacy files remain unclassified rather than
  guessed. New `seams sessions [--seam <id>] [--role <role>] [--last] [--json]`
  exposes names, full process-local resume handles, Pi session IDs, model/spend,
  and parent/root/agent lineage without requiring ledger greps; malformed
  ledgers fail visibly and seam selection never hides unmatched sessions.
- **Binding-aware approval audit surfaces.** For projected records,
  `unchanged_since_review`, `seams feedback`, and `seams record --show` now
  distinguish gate-contract currency from whole-file artifact-digest currency;
  legacy record output remains unchanged.
- **Background-by-default resume-loop specialists.** The pinned pi-subagents
  fork now supports explicit `run_in_background: true` on resumed sessions with
  the same agent ID, concurrency queueing, stop/steer/wait behavior, generation-safe
  notifications, and append-only resumed transcripts. Fresh launches of the eight
  long-lived planner/reviewer/implementer/reporter/GitHub roles now return their
  agent IDs immediately by frontmatter default; scopers, fixers, verifiers, and
  support agents retain per-call choice, while resumes remain foreground unless
  explicitly backgrounded (including the long-running GitHub CI watch).
- **Newcomer documentation path.** A root README now provides prerequisites,
  installation, one-command issue/spike intake, and links into a refreshed
  operational guide. The guide includes a working-agreement example, current
  scope/slot sizing criteria, a seam-report example, project-specific risk
  categories, cross-review prompts, deterministic recovery procedures, process
  refinement guidance, and criteria for when SEAMS is unnecessary. It also
  explains how deterministic context and split review policy replaced the old
  `bootstrap.md` / `review.md` concepts.
- **Opt-in tool capability inventory.** `.seams/seams.toml` can declare ordered
  required/optional executable basenames; `seams tool add <name>` is an
  idempotent hook-safe optional registration facade, and custom config
  declarations merge without erasing session additions. `seams tools [--json]`
  emits a validated, PATH-only `seams.tools.v1` snapshot without invoking any
  configured command or checking auth/version/network state. Coordinator startup
  preloads and reuses the packet before the separate conditional handoff packet,
  eliminating redundant Tier-3/helper discovery and generic git orientation.
  The shipped baseline contains only required `seams`, which coordinators pass
  to every specialist as an availability nudge; every project helper remains
  explicit opt-in.
- **Commit-anchored handoff recovery.** New read-only `seams handoff [--json]`
  resolves only the focused handoff from the ledger's full commit SHA and
  immutable GitHub head/base compare ranges, distinguishing publication,
  seam-watch, base-record, merged-reconciliation, ambiguity, unavailable proof,
  and ledger-repair routes. Verified `seams record --source pr:*`, cold-start
  preload, and `seams roll-check` now reuse that resolver, so branch-matching
  stale or inherited stacked PRs cannot be selected and all unknown proof fails
  closed. Session-roll payloads are runtime-schema-validated and their sentinel
  write is pinned to the checkout. Bare `handoff` is now reserved as a command
  rather than falling through to plain-text spike intake.
- **Optional `seamsd` daemon and live web board.** Loopback HTTP ingest/SSE,
  persistent project/seam registry with retention and startup command-log
  catch-up, read-only Git enrichment, embedded static UI, and
  `start|open|stop|status|publish|logs` CLI. `seams` now auto-starts/publishes
  best-effort, supports `seams daemon`, `daemon = false` / `SEAMS_NO_DAEMON`,
  terminal session summaries, and stable `state --json` / `progress --json`
  APIs. A new daemon start opens the embedded board in the default browser
  (`--no-open` supports CI/headless use), and `seamsd open` reopens the board
  of an already-running daemon without restarting it (`--print` emits the URL
  instead, `--no-start` refuses to start a stopped daemon). Optional daemon-side sound mappings
  can play a configured file for exact stage transitions, destination stages,
  lifecycle changes, new projects, or any accepted change. Project swimlanes
  are persistently collapsible with compact details; drawer seams display their
  latest seam-message timestamp and sort newest-first. Seam cards and drawers
  show a per-second runtime counter from the seam's first observation (a
  collapsed lane's compact row carries the current seam's counter), frozen
  at its total once the seam ends and backfilled from the event log for seams
  that predate start tracking. Seam drawers separate
  seam-specific metadata/artifacts/verifications/events from project/worktree
  context, and an allowlisted bounded endpoint powers a wide, full-height text
  viewer for plan, report, record, and verification files. The installer builds
  it optionally. CI tests and builds Apple Silicon (`aarch64-apple-darwin`)
  binaries.

### Fixed
- **`report_blocked` is recoverable — the plan unlocks exactly while it
  fails to support its report (GH-82).** Previously any tree change during
  report review (or a legacy pre-binding `verified` after a CLI upgrade)
  stranded the seam: the report offered only `superseded`, the plan sat
  `plan_locked` with zero legal records, and `record --show`'s own
  remediation was unreachable — the only escape burned the report artifact
  path. `plan_locked` and `report_blocked` are now one hinge driven by the
  same coverage predicate: losing verification support drops the plan into
  the existing resume loop where a fresh tree-bound `verified` is legal;
  recording it re-locks the plan and returns the report to review with its
  history intact. Also un-bricks the premature-report case. (Recovered a
  live production seam within the hour of merging.)
- **Live-drive fix round on the shipped seam workflows (#75 v1).** A clean
  first t2 run deadlocked on staging (implementer guardrail vs. a prompt
  that never granted authorization — the workflow launch now explicitly
  carries the coordinator's staging authorization, scoped to the seam
  boundary); the t2 handoff could overshoot the human gate (now hard-stopped
  at committed + draft-PR-open: no `gh pr ready`, no `ci-watch`, no
  handoff-complete record from inside a workflow); fast-forwarded relaunches
  dropped `gate.pr` from the payload (now populated even on skip).

## [0.4.0] - 2026-07-31

Everything accumulated since the 0.3 cut — plus the 0.1.x backlog below that
never made it into a changelog section: spike-first burn-up, URL-first entry,
commit slots, the records ledger consolidation, lifecycle hooks, and reviewer
hardening. (0.2 and 0.3 were tagged without changelog sections; their content
is folded in here.)

### Added
- **Lifecycle hooks (`.seams/hooks.toml`).** `[[hook]]` entries bind shell
  command lists to deterministic workflow events: `setup_start` /
  `setup_complete` (around `seams setup`), `session_start` (every coordinator
  launch), `seam_start` (seam plan recorded approved — implementation begins),
  `seam_end` (handoff complete or seam superseded), `pre_verify` (before each
  `seams verify` capture), and `session_done` (`seams set done true`). Events
  anchor to CLI touchpoints (records ledger, verify, setup), so they fire
  without relying on agent prompts; idempotent re-records don't re-fire.
  Commands run in order from the worktree root with `SEAMS_EVENT/ROOT/ISSUE/
  SEAM_ID/ARTIFACT/STAGE` env. Hook **stdout is injected** into the firing
  seams command's output (capped at 30 lines/command; trim with `| tail -1`,
  silence with `>/dev/null`); `session_start` output is spliced into the
  coordinator kickoff; stderr is never injected. Each fire writes a full
  transcript to `.seams/hooks/{datetime}-{event}.log`, mirrored into the
  aggregate `.seams/hooks.log`. Per entry: `on_fail = "warn"` (default: log,
  continue, inject a one-line failure notice) or `"fail"` (abort the calling
  command); best-effort `timeout` seconds. Setup provisions the file: a
  `hooks.toml` in the project config dir takes precedence (linked); otherwise
  the fully commented `template/hooks.toml` example is copied — hooks are
  strictly opt-in.
- Reviewer prompt hardening (master-plan, seam-plan, seam-report reviewers):
  explicit **claim verification** (code claims must be checked against the
  repo; a false or unanchored claim is a finding), **documentation-obligation**
  enumeration, and **severity calibration** guidance (no inflating
  presentation/style issues to blockers). Seam-report reviewer moved to
  `gpt-5.6-luna` at `xhigh` thinking.
- Bakeoff tooling: rubric-scored model bakeoffs under `tools/bakeoff/`
  (plan-review and scout-artifact rubrics, recorded runs, workflow updates).
- **Spike-first burn-up mode.** `workflow = "spike-first"` in `seams.toml`
  turns an unapproved master plan into a workable draft (`phase: plan_draft`):
  report-only **research seams** (`seam_kind: research`, `started` →
  `complete`, accreting report with deliberately harmless stale `started`
  digest) run with zero review ceremony, proposed items accrete into the draft
  for free, and `seams set done true` is a legal exit with the findings as the
  deliverable — no plan review ever required. Implementation seams remain
  hard-gated on the approved, digest-current plan (`seams record` rejects them
  under a draft). `seams progress` collapses completed research seams into one
  `research (n): …` line. Plan-first sessions are byte-identical.
- **URL-first universal entry.** `seams {url|text|nothing}` absorbs setup:
  GitHub issue intake (gh-auth guard, title/label/comment fetch, blocker
  signals, one confirmation screen with derived branch/worktree/config/type
  and an optional hint, resume-first scan), PR continuation (resume / continue
  setup / adopt / read-only discovery worktree), catch-all intake for unknown
  URLs (always leaves an intake-note artifact and names the created path), and
  plain-text spike intake (slug derivation, draft plan stub with
  `CH-001 — Spike: <question>`, spike marker). `seams setup` is demoted to a
  scripts/CI escape hatch; `SEAMS_NO_RUN=1` stops intake after provisioning.
- **Session hints.** `hints[]` in `seams.toml`; `seams hint "text"` appends;
  hints are injected as ordered `<user-message>` tags into every coordinator
  start (`[seams] injecting N user hint(s)`; silent when empty). No-arg
  `seams hint` opens a mark-then-apply interactive manager (toggle, inline
  add, hard-delete on apply, byte-identical cancel).
- `seams set workflow <spike-first|master-plan-first|existing-plan>`.
- `/seams` mid-session adoption skill (`template/skills/seams-adopt/SKILL.md`):
  distill the conversation into a backfill research report + draft plan,
  confirm before writing, hand off to a fresh coordinator.
- Coordinator burn-up guidance shipped as `template/shared/research-mode.md`
  (inquiry boundaries, accretion, two exits, no-fixing-while-diagnosing).
- Entry-point scenario suite `tests/seams-entry-scenarios.sh` (stubbed `gh`
  and `pi`; covers intake routing, hints round-trip, and the hint manager).
- `seams record <artifact> --outcome <value> --source <structured-evidence>` —
  the single mutating durable-state command. Reviewer verdicts, required human
  `/discuss` verdicts (including durable failed/cancelled attempts), the
  implementation/verification boundary, the two-phase commit (intent + SHA
  validated via `rev-parse` and ancestor checks), post-commit handoff, and
  superseding are appended as digest-bound records to
  `.seams/<issue>/records/ledger.jsonl`. Editing an approved artifact makes its
  approvals stale and routes it back to review; free-text/PR-prose evidence is
  rejected. One internal routing function feeds every surface: `seams state`
  prints the exact legal record commands per stage and illegal records fail by
  printing them.
- `seams state --expect <stage>` for scripted stage assertions.
- Evidence owners record their own outcomes: reviewers, verifiers, the
  implementer, and the GitHub agent run `seams record` inside their own
  sessions; the coordinator records only `/discuss` outcomes and superseding.
- **Hybrid commit-slot seams.** A seam plan may declare `commit_slots: N` with
  a reviewed Planned Commits table (`seams plan --commit-slots N`; authoring,
  canonical parsing, and lint enforce field/table pairing); the seam then lands
  as N planned commits under one plan, one report, and one review of the whole
  cumulative diff. Intermediate slots follow a ledger-enforced two-phase
  lifecycle (`committing`/`committed --slot c<k>`) with per-slot digest-bound
  validated evidence from `seams verify --slot` (row-hash-stamped capture;
  immutable `slot_row` snapshots; `slot_blocked` when the recorded contract is
  broken). Cold-start read surfaces rebuild from the ledger alone: `seams state`
  and `seams progress` render per-slot progress across the intermediate slot
  stages (`slot_commit`, `slot_commit_reconcile`), `seams info` and `seams diff`
  resolve the seam's cumulative multi-slot diff, and `seams record --show`
  audits per-slot evidence and `slot_row` snapshots.
  `slot_commit_reconcile` recovers a restart between intent and SHA, a repair
  after `changes_requested --target implementation` requires a fresh
  digest-current `verified` with evidence before re-review (FR-15), and the
  Tier 3 human gate plus all publication move to the final commit + report
  approval (intermediate slots are local-only). Shipped across prompts, config
  partials, and docs mirrors; exercised by a scripted end-to-end walk
  (`tests/seams-e2e-scenarios.sh`) driven by the commands `seams state` prints
  for every lifecycle mutation and final-slot check. At `implementation_resume`
  on a multi-slot seam, `seams state` prints the verifier-owned final-slot smoke
  check and extended-pass template; `seams record` requires `--evidence` for the
  multi-slot `verified` record and validates it (slot smoke captures are rejected;
  non-slot `seams verify` captures and authorized e2e report paths stay bindable),
  and the `seams verify --slot` closing hint is slot-position-aware.

### Changed
- Artifact front matter is demoted to static identity/description metadata.
  Lifecycle fields (`status`, `review_verdict`, `human_approval`,
  `implementation_status`, `commit`, `handoff_status`, `revision_target`) are
  removed from templates and ignored by the CLI; `seams progress`, `seams info`,
  `seams summary`, and `seams diff` derive lifecycle truth from the records
  ledger. Approved plan documents are immutable — checklist/progress rollup is
  derived from static `checklist_ids` plus ledger commit/handoff records, so
  shipping seams requires no plan-document edits.
- `seams set plan` records the draft path first; review and human approval are
  recorded after, in the ledger.

### Removed
- Legacy front-matter lifecycle projections (a configured plan or committed
  report is no longer assumed approved without ledger records). No public
  `seams transition`, `seams gate`, or `seams checkpoint` command families ship;
  the uncommitted `transition` state machine semantics were consolidated behind
  `seams record`.
- Five granular Haiku support agents for bounded file discovery, call-site
  tracing, pattern search, test inventory, and adversarial claim challenges.
  Eligible planners and plan reviewers launch a runtime-allowlisted nested batch;
  decisive evidence remains subject to first-hand specialist review.
- Support-agent transcript persistence through Pi's normal session store via
  `persist_session: true` with no `session_dir` override.
- `todo.md` — retired; the consolidation it tracked shipped, and its residual
  items (R1–R4) closed via
  `docs/plans/2026-07-21-hybrid-seams-commit-slots.md` (FR-14).

## [0.1.0] - 2026-06-28

First tagged cut of the SEAMS harness: a GitHub issue/plan shipped as a sequence
of the smallest reviewable commits, each planned → adversarially reviewed →
implemented → verified → reported → re-reviewed → committed by role-specialist
subagents (Claude + Codex), driven by one coordinator.

### Added
- `seams setup` — bootstraps `.seams/`, links the shared config layer, bakes the
  self-contained specialist agents into `.pi/agents/`, and installs the
  pi-subagents extension. Offers an isolated git **worktree** on a fresh
  main-checkout setup (`--worktree-dir <dir>`, default `.worktrees`;
  `--no-worktree` to skip) and re-roots into it.
- Project **setup-hook**: `seams setup` runs `<config dir>/setup-hook.sh` last
  (with `SEAMS_*` env) for project-specific provisioning (DB, build warmup); a
  hook failure fails setup.
- `seams run` — launch the coordinator session.
- Context layer (meta, not payload): `seams state`, `seams progress`,
  `seams matter <file>`, `seams info <seam_id>`, `seams diff <seam_id|commit>`,
  and `seams ask` (logged context-request fallback).
- Usage telemetry: top-level invocations logged to `.seams/commands.jsonl`
  (nested calls pass `--no-log`); optional global `--agent <type>` flag tags the
  caller. `seams ask` logs to `.seams/ask.jsonl`.
- `seams --version` (`-V` / `version`) — prints the version plus the clone's
  short SHA when run from a git checkout.
- Eleven baked, self-contained specialist agents: `coordinator`,
  `master-planner`, `master-plan-reviewer`, `seam-planner`, `seam-plan-reviewer`,
  `seam-implementer`, `seam-verifier`, `seam-e2e-verifier`, `seam-reporter`,
  `seam-report-reviewer`, `seam-github`.
- Two-stage build: `build.sh` expands `{{@include}}` partials into committed
  `build/`; `seams build` bakes project config into real `.pi/agents/*.md`.
- Tier 3 callout in plan/report templates; prompt-cache retention
  (`PI_CACHE_RETENTION=long`) and headless monitor shell enabled at launch.
- `CHANGELOG.md` (this file).

### Changed
- Agents read as one self-contained document — shared methodology is baked into
  each agent at build time, not linked at `.seams/prompts`.
- Reworked `seams state` into a lean state packet (phase + current seam +
  locations); `seams progress` rollup (shipped / in flight / anomalies / next).
- Leaner coordinator and slimmer shared partials.
- Shared rules/config are referenced by name (e.g. **Approval Tiers**), never by
  file path.
- Renamed the up-front PRD-grade plan from **source plan** to **master plan**
  throughout: agents `source-planner` → `master-planner` and
  `source-plan-reviewer` → `master-plan-reviewer`, phase `needs_source_plan` →
  `needs_master_plan`. Consumer repos pick up the new agent-type names on their
  next `seams setup`.

### Removed
- The `/seams` skill — its functions are covered by `seams setup` (worktree +
  bootstrap), the project setup-hook (DB tiers + build warmup), and
  `seams cleanup`.
- The `instructions` plumbing (`seams.toml` field, state exposure, and test
  scaffolding).
- Legacy shims `setup.sh` and `bin/promptly.sh` (render now lives in
  `seams render`).

[Unreleased]: https://github.com/codesoda/seams/compare/v0.5.0...HEAD
[0.5.0]: https://github.com/codesoda/seams/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/codesoda/seams/compare/0.3...v0.4.0
[0.1.0]: https://github.com/codesoda/seams/releases/tag/v0.1.0
