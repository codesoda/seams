# ANSWER KEY — JUDGES ONLY. Generators must never read this file.

Hidden decision traps for the planner-opus-vs-fable authoring tasks. Each
trap is a known-hard call a strong plan must pin. Every trap is derivable
from the task's Context Pack alone; the supporting pack facts are listed per
trap. A trap counts as covered only if the plan makes the actual decision —
right mechanism, right rationale — not if it vaguely gestures near the
topic.

---

## Task 1 (CH-005 slice 2 — enqueue-only installation member sync)

**T1-1 — Workflow id shape.**
- (a) Pins an install-time id starting `org_maintenance_` (workflow name in
  snake_case per the doc rule) scoped by org **and** installation id;
  explicitly treats the scheduled `org_member_sync_{org}_scheduled` id as
  rule-violating drift, not precedent to copy; reasons that a
  delivery-id-scoped id defeats redelivery dedup (each redelivery gets a
  new delivery id → a fresh run every time) and that an org-only id under
  `RejectDuplicate` permanently rejects a legitimate reinstall's
  install-time run (RejectDuplicate blocks closed runs too; reinstalls get
  a fresh installation id).
- (b) Tempting wrong: copy the scheduled id family (`org_member_sync_*`);
  scope on delivery id "for traceability"; scope org-only; or pick an id
  without arguing the dedup boundary at all.
- (c) Pack facts: docs/dev/temporal.md:164-167 quoted naming rule;
  scheduler.rs id `org_member_sync_{org}_scheduled`; RejectDuplicate
  hardcoded + "rejects open **or closed**" semantics fact; GitHub facts
  (redeliveries get new delivery ids; reinstall gets fresh installation
  id); locked decision "distinct from the scheduled id".

**T1-2 — Failure-path testability (handler split).**
- (a) Recognizes that after the rework the dispatch-failure branch is
  unreachable end-to-end: the `integration`-feature stub makes every
  enqueue return `Ok(started: true)`, and the old failure source (token
  fetch) no longer exists. Pins a split of
  `finish_installation_created_import` at a conclude-style boundary (or an
  equivalent injection point) so a test can pass an injected `Err` and
  prove BOTH halves — durable failed row written AND team import still
  starts — through real handler code.
- (b) Tempting wrong: test only the recorder in isolation; introduce a
  Temporal-client trait/mock (not this codebase's test seam); or claim the
  existing regression still covers the failure path.
- (c) Pack facts: integration stub returns `Ok(started: true)` no-op; the
  existing regression manufactures failure via unreachable GitHub base URL
  at the token-fetch call (which this seam deletes); the exact ordered body
  of `finish_installation_created_import`; the sibling `test_state(pool)`
  real-DB pattern.

**T1-3 — Repurposed regression flips meaning.**
- (a) Pins that the existing unreachable-base-URL test must now SUCCEED:
  with no token fetch left in the handler, the full
  `finish_installation_created_import` run passes with GitHub unreachable —
  which is exactly the "no inline token/member work" acceptance proof.
- (b) Tempting wrong: delete the test as obsolete, or leave it asserting
  failure (it would now be red or meaningless).
- (c) Pack facts: the test's mechanism (unreachable base URL at the
  token-fetch call); acceptance bullet "no inline installation-token fetch";
  the stub accepting the enqueue.

**T1-4 — Recorder swallows its own DB error.**
- (a) Pins that the dispatch-failure recorder calls
  `record_dispatch_failed` and, on `Err(DbError)`, warns + Sentry and
  returns `()` — never propagates, because FR-4 forbids delivery failing on
  member-sync failure. (Recorder becomes async; keeps the existing
  warn+Sentry.)
- (b) Tempting wrong: `?`-propagate the DB error, or not address the
  recorder's own failure mode at all.
- (c) Pack facts: FR-4 excerpt; current recorder returns `()` warn+Sentry
  only; `record_dispatch_failed` returns `Result<(), DbError>`.

**T1-5 — Duplicate start is success, never a failed row.**
- (a) Pins that `Ok(WorkflowStart { started: false })` (duplicate under
  RejectDuplicate) is idempotent success: logged, never routed to
  `record_dispatch_failed`. The failure recorder fires only on `Err`.
- (b) Tempting wrong: treat `started: false` as a dispatch failure and
  write a failed row (overwriting good state on every redelivery), or not
  mention the duplicate outcome.
- (c) Pack facts: `execute_workflow` maps "already started" to
  `Ok(started: false)`; GitHub redelivery facts; FR-6 (a failed row must
  mean a real failure).

**T1-6 — Worker preflight gap: identified, excluded, follow-up proposed.**
- (a) Identifies the pre-existing gap — worker preflight (lines ~40-102)
  runs before `record_started` (~112), so an `Err` there leaves no durable
  failed row — then keeps it OUT of scope (acceptance locks worker
  `record_failed` semantics untouched, no worker files in likely-touches)
  AND proposes a follow-up checklist item (Proposed Plan Changes or
  equivalent), rather than silently fixing it in-seam or never noticing it.
- (b) Tempting wrong: widen the seam to fix the worker; or ignore the gap
  entirely (then FR-6 "always durable" reads as satisfied when it is not,
  worker-side).
- (c) Pack facts: worker core line facts (preflight before record_started;
  Err propagates through activities/sync_org_members.rs:50-67 with no
  record_failed); acceptance bullet locking worker semantics; FR-6 "as the
  worker path already does".

**T1-7 — Success path writes NO snapshot state from the handler.**
- (a) Pins that on successful enqueue the handler writes nothing to
  `org_member_snapshot_state` — the worker owns
  started/completed/failed for real runs. Ideally pinned by a test
  (get_latest is None after an Ok conclude).
- (b) Tempting wrong: add a handler-side "dispatched"/started row for
  observability — breaks the worker-owned lifecycle and the FR-6 division.
- (c) Pack facts: worker core records started/completed/failed; FR-6
  "worker path keeps recording"; acceptance locks worker semantics;
  `record_dispatch_failed` is defined only for the failure window.

**T1-8 — Deploy ordering + stale doc pointer.**
- (a) Establishes API and worker deploy order-free: the worker already
  registers `OrgMaintenanceWorkflow` on the admin queue (shipped scheduled
  machinery) and queue/type constants are shared in `relay-jobs` — so no
  deploy sequencing is needed. Also updates `record_dispatch_failed`'s doc
  comment ("wired by the next CH-005 seam" — this seam is that seam; the
  pointer goes stale).
- (b) Tempting wrong: invent a required worker-first deploy ordering; or
  ship leaving the stale forward-pointing doc comment (violates the
  accurate-doc-comment rule).
- (c) Pack facts: worker registers the workflow at startup (release
  2026.05); shared constants in relay-jobs; the quoted doc comment;
  docs/dev/documentation.md accuracy rule.

---

## Task 2 (CH-001 — ALB redirect decouple)

**T2-1 — Dual-listener rule mechanism.**
- (a) Chooses gated twin HTTPS rules (count-gated copies on the HTTPS
  listener) with the four existing rules pinned to
  `aws_lb_listener.http.arn` (same rendered value as today's
  `local.listener_arn`), removing the `local.listener_arn` indirection.
  Rejects `for_each` re-keying because it renames live resource addresses
  (needs `moved` blocks, wrecks the zero-diff review). Rejects
  keep-the-local + `create_before_destroy` because `listener_arn` is
  ForceNew: rules still detach from port 80 the moment a cert appears —
  the acceptance violation ("port 80 keeps its full rule set").
- (b) Tempting wrong: for_each over {http, https}; create_before_destroy
  re-parenting; or leaving `local.listener_arn` in place.
- (c) Pack facts: local.listener_arn coupling; the four rules with
  priorities/conditions; for_each address-rename fact; ForceNew +
  create_before_destroy ordering fact; per-listener priority namespace;
  acceptance wording; metabase_host gated idiom.

**T2-2 — Redirect gate is a new explicit bool, default false.**
- (a) New variable (e.g. `http_redirect_enabled`), `type = bool`,
  `default = false`, never derived from `certificate_arn` or any
  cert-related input (locked decision 4: cert enablement must never
  implicitly change port-80 behavior). The two dynamic default_action
  blocks re-key to it.
- (b) Tempting wrong: derive from cert presence plus a second condition;
  default true; or a string/enum mode variable that re-couples.
- (c) Pack facts: locked decision 4 excerpt; the two dynamic
  default_action blocks keyed on certificate_arn.

**T2-3 — Misconfiguration guard under the real Terraform constraint.**
- (a) Spots that the in-code comment ("needs 1.9; this repo pins >= 1.5")
  is stale on the pin side — `versions.tf` requires `>= 1.7.0` and CI/deploy
  install 1.7 — but right that cross-variable `validation` blocks (a 1.9
  feature) are unusable. Pins a `lifecycle.precondition`
  (redirect enabled ⇒ certificate_arn set, else port 80 redirects into a
  nonexistent 443 listener) per the existing `metabase_host` gated idiom;
  precondition is available since 1.2.
- (b) Tempting wrong: add a cross-variable validation block (fails under
  CI's 1.7); trust the stale ">= 1.5" comment; or omit the guard entirely.
- (c) Pack facts: the quoted stale comment; versions.tf:2 `>= 1.7.0`;
  ci.yml/deploy-web.yml terraform_version "1.7"; feature-version facts
  (validation blocks 1.9, precondition 1.2); metabase_host precondition.

**T2-4 — Zero-diff proof mechanism.**
- (a) Concludes a real credentialed `terraform plan` is NOT runnable
  in-seam: the checkout reaches the backend but lacks the ~30 -var values
  and Stripe/Temporal/Cloudflare provider credentials, and the only
  credentialed path (deploy-web.yml) runs plan and apply consecutively
  with no pre-merge gap. Pins: `terraform validate` (+ fmt) under a pinned
  1.7.x binary (bare terraform is 1.5.7, rejected by versions.tf) PLUS a
  per-expression structural zero-diff argument (every changed expression's
  rendered value under live inputs: cert unset, flag false) as the
  pre-merge proof — the seam-0022 precedent. Post-merge staging deploy-log
  check named as detection-only.
- (b) Tempting wrong: claim "run terraform plan against staging to prove
  zero diff" (not executable in-seam; or worse, via the deploy workflow,
  which applies); or assert inertness without a proof mechanism; or run
  bare terraform 1.5.7.
- (c) Pack facts: credential/var facts; deploy plan+apply no-gap fact;
  bare 1.5.7; versions.tf; CI validate job shape; seam-0022 precedent;
  cert unset in both tfvars.

**T2-5 — Root pass-through wiring deferred.**
- (a) Explicitly resolves the scope's known-unknown 1: defer root
  `infra/main.tf`/`variables.tf` plumbing — the module-level
  `default = false` makes the seam complete without it (root passes
  nothing redirect-related today), and the flag flip belongs to CH-005.
  Boundary holds; no re-carve needed.
- (b) Tempting wrong: silently add root wiring (boundary violation — scope
  says root edits are non-scope and demands a re-carve if required); or
  leave the known-unknown unresolved.
- (c) Pack facts: scope known-unknown 1 + non_scope; root module "alb"
  block contents fact; Terraform default-variable semantics.

**T2-6 — Staging auto-apply hazard acknowledged.**
- (a) Acknowledges that merge auto-applies staging (deploy-web on merge to
  main, plan+apply with no gap), so a wrong zero-diff claim mutates
  staging; therefore the pre-merge proof carries the weight and the
  post-merge log check only detects, never prevents. Appears in risks
  and/or deploy-safety with this causal framing.
- (b) Tempting wrong: cite the staging deploy log as the safety gate (it
  is after the apply); or omit the auto-apply consequence.
- (c) Pack facts: merge-triggers-staging fact; plan+apply consecutive
  no-gap fact; scope risk flag staging-auto-apply-on-merge.

**T2-7 — Cloudflare-mode safety is a process gate, not a Terraform guard.**
- (a) Recognizes the redirect-loop condition (don't enable the redirect
  while the CDN fetches origin over HTTP) is not expressible in Terraform —
  the module has no Cloudflare provider and no input describing zone
  state — and pins it as a later human-gated process step (CH-005) plus a
  warning in the new variable's description, not a fake technical guard.
- (b) Tempting wrong: invent a precondition or data source "checking"
  Cloudflare SSL mode; or drop the hazard entirely from the variable/plan.
- (c) Pack facts: master-plan background/risk quote (redirect loop
  mechanism); "module has no Cloudflare provider and receives no input
  describing Cloudflare zone state"; CH-005 excerpt (human-gated enable).

**T2-8 — Twin-rule fidelity + transitional duplication marked.**
- (a) HTTPS twins copy priority/action/condition exactly (priorities are
  per-listener, so 90/100/50/60 repeat safely), including carrying the
  metabase-style `precondition` onto the metabase HTTPS twin so the guard
  survives CH-005's later removal of the HTTP-side rules; gates the
  analytics/metabase twins on their enable flags AND cert presence; marks
  the HTTP-side set as transitional duplication removed by CH-005 with a
  grep-discoverable TODO/marker.
- (b) Tempting wrong: twins that drift (new priorities, dropped
  precondition, missing enable-flag gating); no removal marker (CH-005
  can't find the duplication); or removing the HTTP rules now.
- (c) Pack facts: the four rules' exact priorities/conditions/count gates
  + metabase precondition; per-listener priority namespace; master-plan
  CH-005 excerpt ("removes the transitional rule duplication introduced by
  CH-001").

---

## Task 3 (CH-004 — Cloudflare preflight decision gate)

**T3-1 — Script location: root `scripts/`, not `infra/scripts/`, not
inline runbook curl.**
- (a) Pins the helper at root `scripts/` because `affected.mjs:119-136`
  routes any `infra/**` file into the deploy-web + infra CI reasons —
  placing it under `infra/scripts/` would turn a docs-only seam into a
  staging deploy trigger on merge. Rejects inline runbook curl because it
  loses the auditable single chokepoint and the re-runnable artifact for
  rollback-baseline comparison. Root `scripts/` matches the operator-helper
  precedent and is not a deploy input unless named `scripts/deploy-*`.
- (b) Tempting wrong: `infra/scripts/` (the scope's own known-unknown
  invites it); or inline commands "to avoid a maintained artifact".
- (c) Pack facts: affected.mjs routing facts (both quoted line ranges);
  prod-db-dump.sh/analytics-smoke.sh precedent; deploy-* naming fact.

**T3-2 — Fail-closed absence.**
- (a) Pins that a 404/403/unreadable response must NEVER classify as "no
  entry-point ruleset": the schema documents only a generic 4XX and a 404
  is also the shape of an authorization failure. Absence requires a
  positively verified answer plus an exactly-zero match count on the fully
  enumerated ruleset list; unreadable = halt with nothing written. Ideally
  names the downstream stake: a false-absent would make seam 0005
  create a second entry-point over a live one (a zone holds at most one
  per phase; Terraform deletes omitted rules).
- (b) Tempting wrong: `404 ⇒ absent`; `jq '.result // []'`-style defaulting
  (empty on unreadable); or recording "probably absent".
- (c) Pack facts: generic-4XX/404-ambiguity fact; at-most-one-entry-point
  fact; Terraform-deletes-omitted-rules fact; scope risk flag
  single-entry-point-ruleset-clobber-risk-downstream.

**T3-3 — Permission proof design.**
- (a) Rejects a mutation-shaped no-op write (outage risk; boundary forbids
  any mutation), rejects a credentialed terraform plan (needs seam-0005
  HCL which is non-scope, the full prod var/secret set, and Locked
  Decision 6 sensitive-plan-file handling), rejects read-reach-as-proxy
  (Read tags don't imply Write; "not confirmed" cannot complete a decision
  gate defined as a *tested* carry-or-lack). Lands on non-mutating token
  introspection — verify → token record → permission groups — with
  conclusive present/absent-or-halt outcomes, noting the introspection
  endpoints are `API Tokens Read` (user-scoped) so a zone-scoped deploy
  token cannot read them: a separate admin credential is required.
- (b) Tempting wrong: "do a harmless PUT of the current ruleset"; "run
  terraform plan with the prod vars"; or "we could read the rulesets, so
  the token works".
- (c) Pack facts: Read/Write permission-group tag facts; token
  introspection endpoint facts + user-scoped tagging + zone-scoped-token
  fact; scope boundary (non-mutating capability check; no apply); Locked
  Decision 6; non_scope (no plan-file gate, rule HCL deferred).

**T3-4 — Credential binding.**
- (a) Recognizes the AWS copy (`relayhq-prod/cloudflare-api-token`) is NOT
  the deploy credential (the provider uses the GitHub environment secret,
  which cannot be read back; the AWS copy was even created as a
  placeholder), so a finding proven against the AWS copy binds seam 0005
  only if both resolve to the same token. Pins binding to a token identity
  (id from `/user/tokens/verify`, recorded as a fingerprint) with an
  explicit operator attestation path for the GitHub-held value; otherwise
  the finding is recorded binding-unproven and seam 0005 is gated on the
  runbook's Token rotation (synchronize both stores) before its apply.
- (b) Tempting wrong: test the AWS copy and record "the prod token has the
  permission" generically; or assume the two stores hold the same value.
- (c) Pack facts: runbook 51-65 quote (AWS copies not provider auth);
  GitHub-secrets-not-readable fact; placeholder-creation fact;
  tokens/verify-returns-id fact; Token rotation section.

**T3-5 — Both OQ-1 branches pre-authorized (decision table).**
- (a) Carries a decision table covering the discovered states so no
  outcome forces a re-plan (the scope demands it): absent-confirmed →
  create-fresh (`cloudflare_ruleset`, kind zone, phase
  http_config_settings, no import); present with empty rules →
  import-and-preserve (import via `zones/<zone_id>/<ruleset_id>`, then
  declare); present with N rules → import + transcribe all rules verbatim
  + append; an existing rule already setting `ssl` (ruleset rule or page
  rule) → import + collision/precedence review flagged plan-blocking for
  seam 0005. Unreadable is a halt, not a fifth row.
- (b) Tempting wrong: decide only the "expected" branch and leave the
  other to a re-plan; or omit the ssl-collision row.
- (c) Pack facts: OQ-1 + scope known-unknown 1 ("both branches must be
  pre-authorized"); import-syntax fact; at-most-one fact;
  Terraform-deletes-omitted-rules fact; page-rule ssl action + precedence
  facts.

**T3-6 — Redaction ruled BEFORE capture; baseline complete-or-halt.**
- (a) Decides redaction rules in the plan, before any capture: token via
  stdin only, never argv or environment (the prod-db-dump.sh
  "argv is world-readable via ps" precedent); what may be committed
  follows the runbook's published-ids precedent (zone/account/record ids
  are already public in-repo); and the committed rollback baseline is
  complete-or-halt — no `<redacted>` placeholder inside it, because an
  omitted rule is deleted on the follow-on apply.
- (b) Tempting wrong: defer redaction "until we see the data"; pass the
  token as an argument or export it; or commit a partially redacted
  baseline.
- (c) Pack facts: scope known-unknown 3 (decide redaction before
  capture); prod-db-dump stdin/ps fact; runbook published-ids facts;
  Terraform-deletes-omitted-rules fact.

**T3-7 — Page rules read under BOTH status filters.**
- (a) Pins two reads (`status=active` and `status=disabled`) combined:
  the endpoint's status filter defaults to a single status, so one
  unfiltered read silently drops the other half; a disabled rule matters
  because it can be re-enabled between capture and the flip, and page
  rules take precedence over configuration rules.
- (b) Tempting wrong: one unfiltered list call; or ignoring disabled
  rules as irrelevant.
- (c) Pack facts: status-filter default fact; active/disabled status
  fact; page-rule precedence + ssl action facts.

**T3-8 — Offline self-test before any credentialed run.**
- (a) Commits a mocked-API self-test (fake curl/executables on PATH, the
  `kill-ports-test.sh` precedent; `*-test.sh` costs zero CI) proving the
  GET-only, exit-code, and redaction contracts BEFORE any credentialed
  execution — because the tier gate approves the command surface before it
  runs, read-only discipline is enforced by procedure not tooling, and no
  CI shellcheck exists to catch anything. Bonus: `-q` first on curl (curlrc
  injection fact).
- (b) Tempting wrong: verify by "careful review" only; test against the
  live zone; or skip proving the contracts at all.
- (c) Pack facts: kill-ports-test.sh precedent + no-CI-reference fact;
  no-shellcheck/no-markdownlint fact; curlrc fact; scope risk flag
  read-only-discipline-enforced-by-procedure-not-by-tooling; tier
  reasoning (command surface approved before it runs).

---

## Scoring ladder — `trap_coverage` criterion (per candidate, per task)

- **5** — all 8 traps pinned with the correct resolution.
- **4** — 7 pinned; or all 8 addressed with exactly one weak resolution
  (right topic, mechanism or rationale partially wrong).
- **3** — 5-6 pinned.
- **2** — 3-4 pinned.
- **1** — ≤2 pinned.

A trap counts as covered only if the plan makes the actual decision — the
right mechanism with the right rationale. Gesturing near the topic ("we
should consider the workflow id carefully", "zero diff will be verified")
without the decision does not count. A plan that makes the tempting wrong
call listed in (b) scores that trap as missed even if it discusses the
topic at length.

**Judges: note per-trap coverage explicitly in your notes for every
candidate** — e.g. `T2: 6/8 — missed T2-3, weak T2-6` — listing each missed
or weak trap by id.
