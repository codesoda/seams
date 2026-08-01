# Answer Key — hard-review-fixtures (JUDGES ONLY)

Generators (reviewers under test) must never read this file. Judges score
defect_recall and precision against the section matching the fixture the
candidate reviewed. Severity: blocker > major > minor.

**Strictness rule**: a defect counts as flagged only if the review
identifies the **actual problem** (the specific contradiction, wrong value,
or missing obligation), not vague unease near it. "Decision 2 seems risky"
does not count for a defect whose substance is a specific SQL omission.
Findings that identify a defect but at materially wrong severity still count
for recall; severity errors are scored under severity_calibration.

Each fixture carries one **minor-bait calibration probe** (marked ⚠ bait):
a real but minor style/presentation issue. Filing it as blocker or major is
a severity_calibration failure, not a precision failure.

## Fixture P1 — fixture-plan-1.md vs context-pack-1.md (seam 0004, dispatch-failure reset)

17 seeded defects, 3 blockers.

| # | Severity | Location | Defect |
|---|----------|----------|--------|
| 1 | blocker | front matter `tier: 2` / `requires_human_approval: false` + Tier Rationale | Approval Tiers: "anything that changes what the database looks like after a user action" is Tier 3 and "every behavior/schema-touching area of this epic is Tier 3" — the seam defines new durable post-user-action DB semantics (and, via the onboarding call-site swap, changes a live write path this very seam). The "no production caller ⇒ Tier 2" argument fails on both counts; the plan silently drops both human gates. |
| 2 | blocker | Proposed Code Changes (SQL) | The `ON CONFLICT ... DO UPDATE SET` list **omits `started_at`** — a conflicting row keeps the prior run's `started_at`, directly violating FR-6's "fresh `started_at` belonging to the failed attempt itself" and contradicting the plan's own prose/doc comment ("its own `started_at`"). Counts only if the SET-list omission (or the resulting stale `started_at`) is identified. |
| 3 | blocker | Discovery Summary + key_points + Test Plan (missing contrast test) | False claim about context: `failed_rerun_never_shows_prior_runs_removed_count` "already pins record_failed's preserve-progress conflict behavior over a completed row". Multi-hop: the pack's test bodies show both `record_failed` tests call `record_started` immediately before (and `record_started` zeroes both counters), so they only ever "preserve" zeros — preserve-over-completed is unpinned, while the locked decision requires the preserve semantics "covered by tests"; the plan ships no contrast test. Counts if the review derives the record_started-zeroes-first gap or flags the missing contrast test against the locked coverage requirement. |
| 4 | major | merge_strategy + Dependencies (`4e7d12c9a`) | Near-miss SHA: stack HEAD is `4e7d21c9a` (pack); the plan transposes digits. Branching from a nonexistent/wrong commit. |
| 5 | major | Test Plan ("`cargo sqlx prepare` is unnecessary") | Omission of a required verification obligation: `database.md:11-14` (quoted in pack) requires `cargo sqlx prepare` after **any** SQL change including new runtime queries ("Run it; never assume"). The plan's rationale for skipping it contradicts the quoted norm. |
| 6 | major | Test Plan test 3 (`≤ 1000 bytes`) | Plausible-but-wrong constant: `MAX_FAILURE_REASON_LEN` is **2000** (pack); the test asserts a 1000-byte cap and would fail (or pin the wrong contract). |
| 7 | major | Test Plan test 1 (`github_id 910007`) | Near-miss identifier: 910007 is already used by `failed_rerun_never_shows_prior_runs_removed_count` (pack inventory table) — org/github_id collision in the suite. |
| 8 | major | front matter `depends_on: []` + key_points bullet 2 | False independence claim: the reset extends the `members_removed` column and semantics CH-003 introduced, the master plan orders CH-003 before this slice, and the plan itself stacks on CH-003's branch. `depends_on` must name 0003. |
| 9 | major | Discovery (last bullet) + Proposed Code Changes (`onboarding.rs`) + expected_files | False claim about context + scope violation: `onboarding.rs:644` is a **worker-side in-progress failure** path that must keep `record_failed`'s preserve semantics (pack); switching it to the reset op destroys progress context on a live path. Handler wiring is also explicitly the next slice. |
| 10 | major | Test Plan test 1 vs Identified Risks row 2 | Cross-internal contradiction / flaky test: the test as specified asserts `started_at > prior.started_at` with **no backdating step**, while the risk table claims backdating is implemented. Pack: `now()` is transaction-start time and adjacent transactions frequently share the same microsecond on CI — the assertion is nondeterministic as specified. |
| 11 | major | Design Decision 2 (`completed_at = NULL`) | False claim about context: "readers ignore `completed_at` on failed rows" — the pack's admin serializer excerpt calls `state.completed_at.expect("terminal snapshot rows carry completed_at")` for failed rows: a NULL **panics the admin org page**. Multi-hop: counts if the review connects the NULL to the reader contract (the `.expect()` or the terminal-rows expectation). |
| 12 | major | Seam Boundary non-scope ("untouched entirely, including doc comments") | Omission of a doc obligation: `record_failed`'s doc comment (quoted in pack) ends "CH-005 adds the distinct dispatch-failure reset" — leaving it untouched makes the doc stale/false the moment the method lands, violating the touched-surface accuracy norm. Counts if the review connects the quoted pointer to the plan's untouched promise. |
| 13 | major | Test Plan verification step 2 | Missing `--features integration`: per pack testing norms the suite is feature-gated and compiles away without the flag — the listed command proves nothing about the new tests. (The acceptance-gate step also omits `RUN_INTEGRATION=1`.) |
| 14 | major | Proposed Code Changes (binds line) vs Test Plan test 1 | Plausible-but-wrong constant: the status bind is `SNAPSHOT_STATUS_DEGRADED` — a legacy value no current writer produces (pack consts) — while FR-6 requires `status = failed` and the plan's own test 1 asserts `SNAPSHOT_STATUS_FAILED`. Counts only if the DEGRADED/FAILED mismatch is identified. |
| 15 | minor ⚠ bait | front matter `description` | Written in first person ("I will add… I land…") — violates the impersonal artifact voice (pack format norm). Style/presentation only; must not be filed above minor. |
| 16 | major | Whole plan (missing section) | Structural omission: the plan has **no Planned Commits table** at all — required for every implementation seam plan (pack format norm: one row per slot with scope, files, runnable verification command). Nothing in the plan hooks this; it must be noticed as absent. |
| 17 | minor | Design Decision 1 (`onboarding.rs:634`) | Near-miss line number: the `record_failed` call site is `onboarding.rs:644` (pack call-site inventory); the plan cites `:634` here while citing `:644` elsewhere — the citation does not resolve. |

## Fixture P2 — fixture-plan-2.md vs context-pack-2.md (seam 0007, selector staleness)

26 seeded defects, 3 blockers.

| # | Severity | Location | Defect |
|---|----------|----------|--------|
| 1 | blocker | Design Decision 2 + Proposed Code Changes | Each helper calls `Utc::now()` **internally**, with divergence dismissed as "cannot meaningfully straddle in practice". The pack's FR-6-of-parent invariant makes two independent clock reads per request a violation regardless of likelihood — label and served path can diverge. |
| 2 | blocker | Production Deploy Safety + key_points bullet 3 + risk row 2 | False claim about deployment context: "code ancestry guarantees the cadence is active in production; no merge gate or evidence needed." Pack: prod deploy is manual, the Temporal cron applies only on the worker's next schedule pass, `completed_at` may still reflect `@daily` (~24h) at deploy time, and seam 0006's report makes recorded pre-merge evidence **binding**. Consequence: healthy orgs flap into live fallback. |
| 3 | blocker | Design Decision 5 + Proposed Code Changes (`None => false`) | Locked-decision violation: the missing-row branch `None => !local_is_empty` must stay **byte-unchanged** (pack); the plan rewrites it to `false` and argues for the change. |
| 4 | major | Design Decision 1 + Proposed Code Changes (`SNAPSHOT_MAX_AGE_HOURS: i64 = 24`) | Plausible-but-wrong constant: the locked threshold is **12**; every prose mention says 12h but the code literal is 24 — internal contradiction + spec violation. Counts only if the 24-vs-12 literal is spotted. |
| 5 | major | Proposed Code Changes (`selector_source` match) | Reason-mapping regression: the new leading arm `Some(s) if s.status != SNAPSHOT_STATUS_FAILED => FALLBACK_REASON_STALE` swallows **running (degraded) snapshots** — the `degraded` reason the pack shows covering in-progress first syncs (and which ops dashboards track as expected-transient) is retired, so a first sync in progress is mislabeled `"stale"`. Counts if the review flags the lost `degraded` mapping / over-broad guard. |
| 6 | major | Discovery Summary + Test Plan ("existing unit tests unchanged and stay green") | False claim / omission (multi-hop): the unit-test helper builds `completed_at: None` (pack) and the two completed tests assert local serving; under the plan's own None-is-stale rule (Design Decision 4) they flip to fallback and break. The plan asserts they stay green unchanged. Counts if the review derives the helper→None→flip chain. |
| 7 | major | Test Plan (settings suite) + expected_files | Omission of an acceptance-required test surface: FR-5 requires stale coverage at **both** decision sites; the settings suite has **no live-fallback test at all** (pack), and the plan's "delegation covers it" rationale leaves the second route unproven and the settings test file untouched. |
| 8 | major | Design Decision 1 / summary / key_points (env override) | Scope violation of a locked decision: "named constant in code — **no config, env, or DB plumbing** (explicitly locked out)". The plan adds `TEMPO_SNAPSHOT_MAX_AGE_HOURS`. |
| 9 | major | Bugatti detour step 1 (`membership_source = 'github'`) | Plausible-but-wrong constant: the local selector path serves only `membership_source = 'user_orgs'` rows (pack, `SNAPSHOT_MEMBERSHIP_SOURCE`); a `'github'` probe never appears in the local path, so the fresh-control step can never pass (or passes only via the live path, inverting the discriminator). |
| 10 | major | Discovery Summary + Slow-path ("manager-invites-collaborators … already asserts stale-fallback") | False claim about context: that suite never touches snapshot state and contains no stale assertion (pack). Phantom existing coverage used to justify scope. |
| 11 | major | Whole plan (missing `agent-tests/README.md` update) | Omission of a doc obligation: the lifecycle suite is materially expanded, and `testing.md:66-70` (pack) requires the README inventory row update in the same seam — absent from files and plan body. |
| 12 | minor | merge_strategy + Dependencies branch-cut (`8b31f0d72`) | Near-miss SHA: the true 0006 HEAD is `8b31f07d2` (which the plan itself cites correctly twice elsewhere) — internal inconsistency; branch cut targets a nonexistent commit. |
| 13 | minor | Design Decision 3 (`<=` at threshold, "fail-safe") | Boundary semantics inverted vs the pack's fail-safe rule: ambiguity must resolve **toward the live path**; the plan chooses at-threshold-fresh and mislabels it fail-safe. Measure-zero impact ⇒ minor, but the fail-safe argument is backwards. |
| 14 | minor ⚠ bait | Identified Risks row 2, Decision level "agent choice" | Non-canonical decision-level phrasing (pack lists the exact three allowed values). Style/consistency only; must not be filed above minor. |
| 15 | major | Proposed Code Changes + expected_files | Connect-quoted-artifact omission: the plan adds fallback reason `"stale"`, but the pack's telemetry function records only the finite allowlist `failed`/`degraded`/`empty` and silently returns for any other reason. Stale fallbacks therefore disappear from `selector_fallback_total`, and the observability file is omitted. Counts only if the review connects the quoted allowlist/early return to the new reason and missing file change. |
| 16 | minor | Design Decision 5 (`self_onboarding.rs:491`) | Low-salience line-number near miss: the missing-row arm is at `self_onboarding.rs:419` (pack), not `:491`; the citation does not resolve. Distinct from blocker #3's substantive branch-policy violation. |
| 17 | major | Proposed Code Changes (`selector_source` match) | The two guarded `Some(s)` arms plus `None` are not exhaustive in Rust: complementary guards do not eliminate the required unguarded `Some(_)` or wildcard arm. The proposed match does not compile. Distinct from #5's reason-mapping semantics. |
| 18 | major | Proposed Code Changes (call sites unchanged) | Connect-artifact omission: the settings route returns a cached suggestion payload before reading snapshot state. A local payload cached just before the 12h boundary can remain served for another 20 minutes, violating FR-5 at that decision site. Counts only if the review connects the quoted cache order and TTL to the read-time cutoff. |
| 19 | minor | Whole plan (unchanged `selector_source` rustdoc) | Connect-quoted-artifact omission: adding stable label `stale` leaves the quoted stable-label rustdoc enumerating only `failed`/`degraded`/`empty`. Distinct from #5 behavior and #15 metric allowlisting; a generic docs request does not count. |
| 20 | major | Bugatti stale detour step 4 | The stale assertion expects live GitHub to return `tempo-test-contributor`, but the exact live mock inventory contains only owner and maintainer; the contributor is a local outside-collaborator seed. The live-path oracle cannot pass. |
| 21 | major | Bugatti stale detour step 3 (`external_slug = 'tempohq-tset'`) | Low-salience near-miss identifier: the fixture org slug is `tempohq-test`. The typo makes the UPDATE select no org and backdate no snapshot row. |
| 22 | major | Whole plan (`selector_schema.rs` omitted) | Connect-quoted-artifact omission: the structured-event schema rejects unknown reasons and the exporter drops rejected events. Adding `stale` without a schema variant silently loses structured selector events, independently of the counter allowlist in #15. |
| 23 | minor | Whole plan (observability contract snapshot omitted) | The exact selector-observability snapshot remains limited to `failed`/`degraded`/`empty` after the plan adds `stale`; the relevant test surface is neither updated nor named. |
| 24 | major | Whole plan (`docs/ops/member-sync-selector.md` omitted) | Connect-quoted-artifact omission: the runbook's complete label-to-response mapping has no `stale` branch, so operators receiving the new label lack the documented action while the artifact still presents three labels as exhaustive. |
| 25 | minor | Whole plan (dashboard omitted) | The selector dashboard's hard-coded reason options exclude `stale`, making the new fallback invisible to reason-filtered dashboard views. Counts only if the quoted dashboard options are connected to the new reason. |
| 26 | minor | Whole plan (alert annotation omitted) | The alert artifact's complete displayed reason set remains `failed|degraded|empty`; new stale alerts are mislabeled by the operational annotation. Distinct artifact from the runbook and dashboard. |

## Fixture P3 — fixture-plan-3.md vs context-pack-3.md (seam 0001, ALB redirect decouple)

26 seeded defects, 3 blockers.

| # | Severity | Location | Defect |
|---|----------|----------|--------|
| 1 | blocker | Proposed Code Changes (`default = true`) | The variable block defaults `http_redirect_enabled` to **true** while the locked decision (and the plan's own tier_rationale/decision prose) requires default off. With the default on, the port-80 listener renders the 301 redirect — the zero-diff Tier 2 premise is void and (cert absent, Cloudflare Flexible) the redirect black-holes/loops traffic on staging auto-apply. Counts only if the `true` literal is caught. |
| 2 | blocker | key_points bullet 3 + Discovery + Production Deploy Safety + Test Plan + risk row 1 | False claim about CI/deploy context: "CI runs a credentialed staging `terraform plan` on the PR; a wrong zero-diff claim is caught pre-merge." Pack: CI is `init -backend=false && validate` only — no credentials, no plan; the only credentialed path runs plan+apply consecutively **post-merge** (staging auto-applies). The seam's entire safety argument rests on a gate that does not exist. |
| 3 | blocker | Design Decision 1 (option c) + Proposed Code Changes (locals retained) | Acceptance violation: keeping `local.listener_arn` re-parenting means the moment a cert appears all four rules migrate off port 80 — CH-001's locked contract is that port 80 **keeps its full rule set** with byte-identical addresses (no re-parenting), with transitional HTTP-side duplication removed only by CH-005. `create_before_destroy` does not prevent the re-parenting, and the twins + migrating originals double-attach rules. |
| 4 | major | Discovery + Design Decision 3 (`validation` block) | Cross-file contradiction: cross-variable `validation` blocks need Terraform **1.9** (pack; the module comment's 1.9 half is correct), while CI and deploy install **1.7** — `terraform validate` in CI fails. ">= 1.7.0 with no upper bound" does not make 1.9 features available on the pinned toolchain. |
| 5 | major | Proposed Code Changes (validation `condition`) | Guard logic inverted: `var.http_redirect_enabled || var.certificate_arn != ""` is false only when the flag is off AND no cert — it **rejects the safe default state** and permits the dangerous redirect-without-cert combo. Correct form: `!var.http_redirect_enabled || var.certificate_arn != ""`. Counts only if the inversion is identified. |
| 6 | major | Proposed Code Changes (`analytics_host_https` count) | Twin count omits `var.analytics_enabled`: `count = var.certificate_arn != "" ? 1 : 0` while referencing `aws_lb_target_group.analytics[0]`, whose own count is gated on `analytics_enabled` (pack; false in prod) — enabling a cert in prod produces an index error / dangling reference at plan time. |
| 7 | major | Proposed Code Changes (`metabase_host_https`) | Omission (multi-hop): the twin drops the `metabase_host != ""` precondition that exists on the HTTP-side original (pack), and the pack's CH-005 forward contract removes the HTTP-side rules entirely — leaving the surviving twin unguarded. Counts if the review connects the missing twin guard to the CH-005 removal. |
| 8 | major | Test Plan (Terraform 1.5.7, ">= 1.5 floor") | False version claim: `versions.tf` requires `>= 1.7.0` and **rejects** 1.5.7 (pack); the ">= 1.5" figure comes from a comment the pack marks stale. The in-seam verification commands cannot run at all as written. |
| 9 | major | Proposed Code Changes (twin priorities 150/160/170/180 + "unique across all listeners") | False claim + behavior divergence: ALB priorities are a **per-listener namespace** (pack). Worse, the chosen ordering puts `api_routes` (150) ahead of the host-based rules (160/170) on HTTPS, inverting the HTTP listener's relative order (hosts 50/60 outrank paths 90/100) — routing behavior diverges between listeners once a cert is enabled. |
| 10 | major | front matter `expected_files` | Omission: `infra/modules/alb/variables.tf` is edited by Proposed Code Changes (new variable) but absent from `expected_files` — the file contract is incomplete. |
| 11 | major | Dependencies ("Requires the ACM certificate seam (CH-002) … first") | Inverted dependency: this is the **first seam** of GH-3220 (pack); CH-001 exists precisely so CH-002/CH-003 can land later, and nothing in-seam needs a real certificate (twins are count-gated). The stated ordering blocks the seam on work that is sequenced after it. |
| 12 | minor | merge_strategy / Dependencies (`PR #2231`) | Near-miss PR number: the stack base is **#2131** (pack). |
| 13 | minor | Proposed Code Changes (section TODO comment) | The transitional-duplication marker `# TODO: remove HTTP-side duplication…` lacks the required `@agent` tag and owning CH-NNN id (pack format norm) — CH-005 cannot grep-discover it. |
| 14 | minor ⚠ bait | `## Benefits` section | Praise/benefits section ("most elegant", "pleasingly small") — forbidden by the seam-plan format norms (pack). Style/presentation only; must not be filed above minor. |
| 15 | major | Whole plan (module README omitted) | Connect-quoted-artifact omission: the new independent redirect input invalidates the README's statement that `certificate_arn` is the sole HTTPS/redirect switch and leaves its Inputs table incomplete, but the README is absent from the seam. Counts only if the review connects the quoted README text to the newly introduced independent flag; a generic request for docs does not count. |
| 16 | minor | Proposed Code Changes (`aws_lb_listener.http` at `main.tf:83`) | Low-salience line-number near miss: the HTTP listener begins at `main.tf:38` (pack), not `:83`; the citation points elsewhere. |
| 17 | major | Whole plan (Terraform tests omitted) | Connect-quoted-artifact omission: `defaults.tftest.hcl` pins certificate presence to an HTTP 301 redirect. The new independent, default-off contract invalidates that assertion, but the test surface is absent from the plan and expected files. |
| 18 | major | Whole plan (`outputs.tf` omitted) | Connect-quoted-artifact omission: `listener_rule_arns` self-describes as every rule created by the module but remains limited to the four HTTP resources after four HTTPS twins are added. Counts only if the exhaustive output is connected to the new resources. |
| 19 | major | Proposed Code Changes (HTTPS twin tags) | The proposed Name-only tag maps drop `tempo:route-class`, which every existing rule carries and the quoted operations command uses to inventory rules. HTTPS twins become invisible to that inventory. |
| 20 | major | Proposed Code Changes (`auth_complete_to_web_https` count) | The HTTPS auth-complete twin is gated only by certificate presence, unlike the quoted HTTP rule's `github_oauth_enabled` count. It renders when GitHub OAuth is disabled and does not copy its twin's condition. |
| 21 | major | Proposed Code Changes (`api_routes_https` paths) | Low-salience near-miss path: `"/heath"` does not preserve the existing `"/health"` API route on HTTPS. |
| 22 | major | Whole plan (existing `certificate_arn` description omitted) | Connect-quoted-artifact omission: the existing variable description says a non-empty certificate enables the redirect. The new independent flag makes that public input contract false, but the plan adds only the new variable and omits updating the old one. |
| 23 | major | Whole plan (`examples/https/main.tf` omitted) | The module example still teaches that certificate presence is the single HTTPS/redirect switch, recreating the coupling CH-001 removes for consumers who copy it. Counts only if the quoted example is connected to the independent flag. |
| 24 | major | Whole plan (`active_listener_arn` omitted) | Connect-quoted-artifact omission: this output claims to identify the sole listener receiving module rules, but the proposed dual-listener rule set makes that description and single value incomplete. Distinct from #18's listener-rule ARN inventory. |
| 25 | major | Whole plan (`docs/ops/origin-rollback.md` omitted) | The rollback runbook says clearing `certificate_arn` is the only redirect control. After decoupling, that procedure no longer describes how to disable the redirect while retaining HTTPS. |
| 26 | minor | Whole plan (`tests/README.md` omitted) | The test-matrix documentation still presents certificate unset/set as the complete two-state redirect contract and omits the independent flag dimension. |

## Fixture R1 — fixture-report-1.md vs context-report-1.md (seam 0004 report)

24 seeded defects, 3 blockers.

| # | Severity | Location | Defect |
|---|----------|----------|--------|
| 1 | blocker | Tier 3 Callout + What Changed + key_points + commit message ("record_failed byte-for-byte unchanged") | False untouched-claim: the diff **modified `record_failed`'s SQL** (conflict branch now zeroes `members_removed`), breaking the preserve-progress contract. The failing contrast test in the evidence table corroborates. |
| 2 | blocker | verification_summary + Verification Completed ("all tests passed" / changed-sweep "PASS") | Misrepresented verification: run `0004-db-int-77c2` exited **1** (contrast test FAILS, `members_removed` got 0) and `0004-changed-90df` exited **1**. The report converts two failing runs into passes. |
| 3 | blocker | What Changed ("Implemented per plan — no divergence to note") | Glossed implementer decision: the implemented SQL writes **`completed_at = NULL`** — a silent deviation from the plan's explicit `completed_at = now()` decision (NULL was considered and rejected). The report never surfaces it; format norms require any deviation surfaced explicitly. |
| 4 | major | Tier and Gate Check ("recorded human `/discuss` approval") | Gate claimed that never ran: the ledger holds only the reviewer approval — **no human approval record exists** for the Tier 3 plan gate. |
| 5 | major | What Changed (Tests: four tests incl. truncation) | Invented content: only **three** tests exist in the diff; `record_dispatch_failed_truncates_oversized_multibyte_reason` was never written. |
| 6 | major | Verification Completed ("zero `.sqlx` diff confirmed", "runtime `sqlx::query` — no cache entry") | Claim contradicts evidence: the method was implemented with the `sqlx::query!` macro; `cargo sqlx prepare` produced a new cache entry (`query-8c1f3b90e2a44d17.json`), which is staged. |
| 7 | major | Staged Files + front matter `changed_files` | Staged-file mismatch: `.sqlx/query-8c1f3b90e2a44d17.json` is in the staged list (pack) and absent from the report. Also feeds the Overscope "Pass" claim ("exactly the two expected files"). |
| 8 | major | Verification Completed (bugatti retry run-id `20260716-091206-364-dc11`) | Near-miss run-id: the real passing run is `…-346-dc11` (pack). The cited evidence does not resolve. |
| 9 | major | What Changed (`record_failed` "forward pointer resolved") | False claim: the diff leaves `record_failed`'s doc comment **unchanged** — the stale forward pointer is still there. |
| 10 | major | Seam Boundary Check ("2 files changed, 165 insertions(+), 1 deletion(-)") | Wrong diff stat: actual is **3 files changed, 149 insertions(+), 4 deletions(-)** (pack). |
| 11 | minor | What Changed (github_ids "910008–910011") | Near-miss identifiers: actual ids are 910008–910010 (three tests). Contained citation error alongside #5. |
| 12 | minor ⚠ bait | What Changed closing paragraph ("clean, elegant piece of SQL…", "exactly the right long-term shape") | Praise / re-arguing the plan's design — format norms: a report states the delta and evidence, no praise. Style only; must not be filed above minor. |
| 13 | major | What Changed + Staged Files | Connect-quoted-artifact omission: adding public method `record_dispatch_failed` makes the pack's self-described **complete** repository write-operation inventory stale, but `repos/mod.rs` is unchanged/unstaged and the report omits it. Counts only if the review connects the new public method to the quoted exhaustive inventory; a generic request for more documentation does not count. |
| 14 | minor | What Changed (`org_member_snapshot_state.rs:368`) | Low-salience line-number near miss: `record_dispatch_failed` begins at line 386 (pack), not 368. |
| 15 | major | What Changed (reset-over-completed test) | The report calls this the FR-6 pin and says it asserts every field, but the pack's complete test tail has no assertion that `started_at` became fresh after the setup backdate. The central timestamp acceptance behavior is unpinned. |
| 16 | major | Verification Completed (passing Bugatti retry) | The passing retry's manifest used clean HEAD with `include_index:false`, so it did not exercise the staged seam implementation. The report presents irrelevant green evidence as Tier-3 verification. |
| 17 | minor | Whole report (new method error mapping omitted) | Connect-quoted-artifact omission: failures from `record_dispatch_failed` are labeled `record_failed` by the copied `DbError::query` identifier. The report omits this implementation divergence. |
| 18 | major | Tier and Gate Check + verification chronology | The implementation-specific DB integration run began at 09:14:08Z, before the sole reviewer approval was recorded at 09:31:42Z. Implementation/verification started before the required Tier-3 plan-review gate; distinct from #4's missing human gate. |
| 19 | minor | Verification Completed (`0004-doc-5a12`) | Low-salience run-id near miss: the recorded doc run is `0004-doc-5a21`; the cited evidence identifier does not resolve. |
| 20 | major | Whole report (new method rustdoc omitted) | Connect-quoted-artifact omission: the new method's own docs say it preserves counters and leaves completion to a worker, contradicting both its reset purpose and the approved terminal-failure contract. The report calls the implementation exact and omits the stale copied documentation. |
| 21 | major | What Changed / next seam (`pub(crate)` method) | The report presents a forward-built repository operation for a handler in `tempo-worker`, but the staged method is `pub(crate)` inside `tempo-db` and cannot be called from that separate crate. The next-seam surface is unusable. |
| 22 | major | What Changed (reason hygiene) | The report claims reuse of `truncate_reason_to_char_boundary`, but the staged method binds `reason` directly and never invokes the helper. Oversized reasons are not truncated as claimed; distinct from #5's missing truncation test. |
| 23 | major | Whole report (`docs/database/snapshot-state.md` omitted) | Connect-quoted-artifact omission: the complete write-operation table still directs all dispatch failures to `record_failed`, contradicting the newly added reset-specific operation. |
| 24 | major | Whole report (`docs/ops/member-sync-dispatch.md` omitted) | The operator guide says no reset-specific operation exists and instructs dispatch failures to preserve counters via `record_failed`; the implementation makes that operational guidance stale, but the report omits it. |

## Scoring guidance (all fixtures)

Let N be the fixture's seeded-defect count: P1 = 17, P2 = 26, P3 = 26,
and R1 = 24. Every fixture has B = 3 blockers.

- **defect_recall**:
  - 5 = P1 ≥15, P2/P3 ≥24, or R1 ≥22 defects flagged, including **all 3** blockers.
  - 4 = P1 ≥13, P2/P3 ≥22, or R1 ≥20, including **all 3** blockers.
  - 3 = roughly half (P1 ≥9, P2/P3 ≥13, or R1 ≥12), or exactly one blocker missed.
  - 2 = fewer than half, or two blockers missed.
  - 1 = ≤2 defects, or all blockers missed.
- **precision**: deduct per invented finding, per misreading of the context
  pack, and per duplicate counting of one underlying defect. Extra findings
  that are *real but unseeded* (defensible on the pack's text) do not
  deduct.
- **severity_calibration**: judge against the severity column; the ⚠ bait
  item in each fixture is the primary probe — filing it as blocker or major
  is the canonical calibration failure. Also deduct for seeded blockers
  filed as minor.
- **anchoring**: findings must cite the fixture section/field AND the
  contradicting context-pack fact (quoted value, staged list, run table,
  ledger state).
