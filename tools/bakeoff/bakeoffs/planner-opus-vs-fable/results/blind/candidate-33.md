---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "CH-004 preflight decision gate: zone inventory, baseline, create-vs-import lock"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the seam executes an operator procedure against the live production Cloudflare zone with a production secret, and the secrets risk-flag domain forces the Tier 3 floor regardless of the docs-only diff."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "feat/rl412-ch004-cloudflare-preflight-gate"
pr_strategy: "independent_seam_prs"
seam_pr_shape: "independent_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main, listed in base PR #455's nested stack list"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "CH-004 is split because Locked Decision 5 requires the preflight to be a completed decision gate before strict-mode mechanics are chosen, and OQ-1 is seam-blocking: the create-vs-import decision cannot be stated in a plan a human approves before the deciding evidence exists. This seam produces that evidence and locks the decision so seam 0005 can be planned against facts."
summary: "Capture the relayhq.io proxied-record, SSL-mode, page-rule, and http_config_settings entry-point baseline read-only, test the prod token's write capability non-mutatively, and commit a durable decision record that binds seam 0005."
key_points:
  - "Every zone call is a GET issued by one reviewed script; the script is committed at slot c1 before it is run, so the text that touches prod is the text that was reviewed."
  - "OQ-1's 404 is ambiguous by API behavior, so all three outcomes — exists, absent, indeterminate — are pre-authorized terminal outcomes with distinct binding contracts for seam 0005."
  - "No infra/** path is touched, so scripts/affected.mjs:119-136 raises no deploy-web or infra reason and merging this seam triggers no staging apply."
depends_on: ["0003"]
expected_files:
  - scripts/cf-preflight-inventory.sh
  - scripts/cf-preflight-inventory-test.sh
  - docs/runbooks/cloudflare-preflight-rl412.md
risk_flags:
  - prod-cloudflare-token-secret-handling
  - live-prod-zone-inspection
  - read-only-discipline-enforced-by-procedure-not-by-tooling
  - accidental-mutation-would-be-outage-level
  - single-entry-point-ruleset-clobber-risk-downstream
  - decision-gate-output-binds-a-later-tier-3-seam
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: "2026-07-31"
---

# Seam Plan: 0004 - CH-004 preflight decision gate

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

This seam takes a complete, read-only snapshot of what the relayhq.io Cloudflare zone looks like today, and uses it to decide — on evidence, in writing — whether the coming HTTPS hardening work must create a new configuration ruleset or adopt the one already there. It also tests whether the production Cloudflare token can actually perform the write that decision implies.

It runs now because the strict-mode work cannot be planned honestly until this evidence exists. The master plan's open question OQ-1 blocks every later mechanic, and Locked Decision 5 requires this preflight to be a finished decision gate rather than an assumption inside a bigger plan.

Nothing user-visible changes. No Cloudflare object is created, updated, or deleted, no Terraform runs, and the zone's SSL mode is untouched. The observable output is one new operator script and one new document in the repository.

**Tier 3 detail.** The risky change is that a human operator runs a script against the live production zone `8b31c6f0d9a24e7f5c08b2ad61e97f43` while holding the production Cloudflare API token on stdin. The single Proposed Code Changes entry carrying that risk is `scripts/cf-preflight-inventory.sh`. Blast radius: every request it issues is a GET, so no zone object, no DNS record, no page rule, no ruleset, and no Terraform state changes; the only stored-data change is the two committed files. Out of scope: the ruleset Terraform itself, any apply, any import into state, and any zone-wide SSL change.

## Discovery Summary

The Context Pack contains five facts that change how this procedure must be built, and each is load-bearing below.

`GET /zones/{zone_id}/pagerules` takes a `status` filter that defaults to a single status value, so one unfiltered read silently returns a partial surface. Page rules have status `active` or `disabled`, page rules take precedence over configuration rules, and legacy page rules support an SSL setting action. A partial page-rule read could therefore hide an existing SSL override that would defeat seam 0005's hostname-scoped rule.

The phase entry-point read `GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint` returns 404 both for a missing entry-point ruleset and for some authorization failures, and Cloudflare's published schema documents only a generic 4XX. OQ-1's answer is therefore not directly readable from a single status code.

The token's own policies are not readable by the token in the general case. `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups` are tagged `API Tokens Read`, which is user-scoped, and a zone-scoped token carries no user-scoped permissions. `GET /user/tokens/verify` is callable with the token under test and returns only that token's `id` and `status`.

The token under test may not be the token that matters. `docs/runbooks/cloudflare.md:51-65` states that the GitHub environment secret `PROD_CLOUDFLARE_API_TOKEN` is the provider authentication for the apply, and that "The AWS copies are not provider authentication for the same apply". GitHub environment secrets cannot be read back through any API. The AWS Secrets Manager copy at `relayhq-prod/cloudflare-api-token` was created with a single-space placeholder and populated out of band, and the runbook does not record whether it has been synchronized since.

Two repository hazards sit directly under this seam. An untracked root-level `preflight.sh` from CH-002 would be staged by `git add -A` or `git add .`, and the scope forbids touching it. `.gitignore:7` ignores `.seams/`, so nothing durable can live there without `git add -f`.

CI routing is favourable and must stay that way. `scripts/affected.mjs:119-136` routes any changed file under `infra/` into both the `deploy-web` and `infra` reasons, and a `deploy-web` reason on a merge to `main` triggers the staging deploy workflow's plan and apply. `scripts/affected.mjs:150-165` matches only specific root markdown files for docs lint, so nothing under `docs/**` raises a reason. Entries under `scripts/` appear in `affected.mjs` only as `scripts/deploy-*.sh`.

Finally, `curl` reads `~/.curlrc` on startup unless `-q` is the first command-line option, and a curlrc can inject URLs, methods, request bodies, and redirects. Read-only discipline in this seam is enforced by procedure, not by tooling, so an operator's stray curlrc is a live mutation path.

## Seam Boundary

- **Smallest slice now**: two commits. Slot c1 adds `scripts/cf-preflight-inventory.sh` and its offline self-test `scripts/cf-preflight-inventory-test.sh`. Slot c2 adds `docs/runbooks/cloudflare-preflight-rl412.md`, the captured baseline and the locked create-vs-import decision produced by running c1's script once against the prod zone.
- **Checklist coverage**: CH-004's preflight decision gate only.
- **Explicit non-scope**: the hostname-scoped configuration rule, its `cloudflare_ruleset` Terraform, its tfvars gate and its prod apply, all deferred to seam 0005; importing the existing ruleset into Terraform state; any `terraform apply` or plan-file authorization gate; any zone-wide SSL mode change; making `downloads.relayhq.io` strict-valid; CH-005 origin redirects; CH-006 ALB SG lockdown; the CH-007 runbook sweep beyond this baseline; rotating, re-scoping, or creating any Cloudflare token; and the untracked root-level `preflight.sh`, which is not seam-owned and must not be staged, modified, or deleted.
- **Why this is not smaller**: the inventory and the token-capability test share one authenticated script run and one decision record, and splitting them would produce a decision record whose evidence was captured at a different zone state than its capability test. The two commit slots are the smallest split that preserves the property that the script reviewed is the script executed.
- **No edit to `docs/runbooks/cloudflare.md`**: cross-linking the new record from the existing runbook belongs to the CH-007 runbook sweep, which the scope defers.

## Tier Rationale and Gates

- **Tier evidence**: the diff matches Tier 1's docs/config category, and no runtime code changes. Tier 3 is nonetheless the correct classification for two independent reasons. First, `prod-cloudflare-token-secret-handling` is a secrets-domain risk flag, and risk-flag domains force Tier 3 floors regardless of the router's opinion; Locked Decision 7 also defaults RL-412 to Tier 3 and admits a Tier 2 argument only where a seam "verifiably changes no live behavior", which this seam can assert of its diff but not of its procedure. Second, the seam's output is the binding input to a Tier 3 apply against a production zone, so an error here is not caught by any later review that this plan can name.
- **Rejected Tier 2**: a Tier 2 classification would start implementation on reviewer agreement alone, meaning no human would see the exact request list before it was fired at the production zone. Read-only discipline here is enforced by procedure, and the procedure is the artifact under review, so removing the human gate removes the only control over the risk.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before implementation begins, and that approval covers the declared two-slot list. Slot c1 is a local-only commit sanctioned by the approved slot list. Report-reviewer approval plus a `/discuss` human approval are required before the final slot c2 commit and before any push or PR.
- **Risk alignment**: every row in the risk matrix below is either an accidental-mutation path or an evidence-fidelity path. None is an unrelated concern bundled in, so the tier reflects one coherent risk surface and the seam does not need splitting further.

## Design Decisions

### 1. A committed helper script, not inline runbook commands

**Options considered.** (a) Commands written inline in the decision document and pasted by the operator. (b) A tracked script under `scripts/`. (c) An untracked local script, in the style of CH-002's leftover `preflight.sh`.

**Approach chosen.** (b): `scripts/cf-preflight-inventory.sh`, tracked, committed at slot c1 before it is run.

**Rationale.** The read-only guarantee is the whole safety story of this seam, and only a tracked file makes it reviewable as a diff and re-runnable byte-identically at seam 0005's freshness re-check. Option (a) loses because two of this seam's hazards are per-invocation flag discipline — `-q` as the first curl option, and the `status` filter on `GET /zones/{zone_id}/pagerules` — and pasted commands put both in the operator's hands on every line. Option (c) loses because CH-002's untracked `preflight.sh` is precisely the failure mode this scope has to work around: it is invisible to review and it pollutes `git add -A`. Placing it at `scripts/cf-preflight-inventory.sh` costs no CI: `affected.mjs` references `scripts/` only as `scripts/deploy-*.sh`, and this name is not a deploy input. The file follows the established shape of `scripts/prod-db-dump.sh`: docstring header, `set -euo pipefail`, usage block.

### 2. Token intake on stdin, from the AWS copy, with the source recorded as a caveat

**Options considered.** (a) Token as a command-line argument. (b) Token in an exported environment variable. (c) Token read from stdin into a shell variable and passed to each `curl` through a `--config -` fragment on stdin.

**Approach chosen.** (c). The script accepts the token only on stdin, and no code path writes it to argv, to a file, or to captured output.

**Rationale.** `scripts/prod-db-dump.sh` already reads the DB password from stdin with the comment "argv is world-readable via ps", so (a) is ruled out by an in-repo precedent that applies verbatim to a production Cloudflare token. Passing the token to `curl` as `-H "Authorization: Bearer ..."` would reintroduce the same argv exposure for every request, which is why the header is supplied through a stdin config fragment rather than through argv. Option (b) leaks to any child process and to a shell history dump, for no gain over (c).

**Token source, pinned.** The operator supplies the AWS Secrets Manager copy at `relayhq-prod/cloudflare-api-token`, readable from this checkout, whose `aws sts get-caller-identity` resolves to `arn:aws:iam::731408225964:user/admin`. The GitHub environment secret is the actual provider authentication for the apply and cannot be read back through any API, so the AWS copy is the only machine-readable candidate. The AWS copy was created with a single-space placeholder and its synchronization is unrecorded, so the decision record must state, as a first-class caveat, that the capability result is proven of the AWS copy and is only inherited by the GitHub secret if the two are identical. If an operator holds the GitHub secret value directly, they may re-run the identical script with that value on stdin, and the record notes which source was used.

**Fail-closed source check.** If the value on stdin is empty or whitespace-only, the script exits non-zero with `HALT: token source appears to be the unpopulated placeholder` before issuing any request.

### 3. How the write permission is tested, and what happens when it cannot be proven

**Options considered.** (a) `GET /user/tokens/verify`, then `GET /user/tokens/{token_id}` for policies, then `GET /user/tokens/permission_groups` to map permission-group ids to names. (b) Infer Write from a successful `Config Settings Read`. (c) A deliberately malformed write request to `PUT /zones/{zone_id}/rulesets/phases/{phase}/entrypoint`, discriminating 403 from 400. (d) A `terraform plan` with the full prod variable set against a configuration declaring the ruleset. (e) A three-probe ladder that returns one of three declared outcomes, including a legal `UNPROVEN`.

**Approach chosen.** (e).

**Rationale.** Option (a) is attempted but cannot be relied on: both token-detail endpoints are tagged `API Tokens Read`, which is user-scoped, and a zone-scoped token carries no user-scoped permissions, so for the likely token shape both calls fail together and prove nothing. Option (b) is contradicted by the pack: a token holding Read for a surface does not necessarily hold Write. Option (c) is a write-verb request against the production zone and is forbidden by the boundary irrespective of the operator's intent; the target is the zone's single entry-point ruleset, where a request that turned out to be well-formed would clobber every existing rule. Option (d) has no discriminating power: a plan performs provider reads and refresh and never issues a `Config Settings Write`-tagged request, so it cannot separate Read-only from Read-plus-Write. Option (d) also costs more than it returns — it requires the full prod variable set, it produces a plan file that Locked Decision 6 classifies as a sensitive artifact that must not be committed or pasted, and a configuration declaring the ruleset inside `infra/` would trip `scripts/affected.mjs:119-136` into the `deploy-web` and `infra` reasons.

**The ladder, pinned.**

- **P1 — liveness.** `GET /user/tokens/verify` with the token under test. Outcome `TOKEN-INVALID` and immediate halt unless the response is HTTP 200 with `.success == true` and `.result.status == "active"`.
- **P2 — zone read grant and OQ-1 evidence.** `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint`, tagged `Config Settings Read`.
- **P3 — policy readback, best effort.** `GET /user/tokens/{token_id}` using the `id` returned by P1, then `GET /user/tokens/permission_groups`. A 200 from both is authoritative: the token's `policies` carry permission-group ids, resources, and effect, which resolves whether `Config Settings Write` is granted for this zone. Any non-200 from either is recorded as `policy-readback-unavailable` and is not an error.

**Declared outcomes.** Exactly one of `CARRIES-WRITE`, `LACKS-WRITE`, or `UNPROVEN` is written to the record. `CARRIES-WRITE` and `LACKS-WRITE` require a P3 200 pair. Every other path yields `UNPROVEN`. `UNPROVEN` is an expected, complete, non-failing outcome of this seam, because no non-mutating request in the Context Pack sends a `Config Settings Write`-tagged operation, and the first faithful proof of that permission is therefore seam 0005's own first write. The scope's wording — the token "is confirmed by test to carry (or to lack) the permission" — is satisfied by a test that returns a confirmed verdict or a confirmed absence of evidence, and the plan pre-authorizes all three so no outcome forces a re-plan.

**Contract carried to seam 0005 on `UNPROVEN`.** Seam 0005 must treat a `Config Settings Write` authorization failure at apply time as an anticipated, non-emergency outcome with a named out-of-band operator action, must sequence its apply so the failed write leaves the zone unchanged, and must not treat an authorization failure as evidence of a zone-state problem.

### 4. Resolving OQ-1 against an ambiguous 404

**Options considered.** (a) Read the entry-point once and treat 404 as "absent". (b) Treat 404 as unresolvable and halt. (c) Classify with corroboration, and mark the create-fresh branch as conditional.

**Approach chosen.** (c).

**Rationale.** Option (a) is unsafe in exactly one direction that matters: a zone holds at most one entry-point ruleset per phase, so if a 404 caused by an authorization failure were read as "absent", seam 0005 would attempt a create against a phase that already has an entry point, and Terraform manages every rule of a ruleset it declares, so a rule omitted from configuration is deleted on apply. Option (b) throws away a usable result whenever the token is plainly authorized against the zone. Option (c) records what is actually known.

**Classification, pinned.**

| P2 status | Other zone reads in the same run | OQ-1 verdict | Locked decision |
| --- | --- | --- | --- |
| 200 | any | `EXISTS` | import-and-preserve |
| 404 | all succeeded | `ABSENT-UNCORROBORATED` | create-fresh, conditional |
| 404 | any failed with 4XX | `INDETERMINATE` | blocked |
| 401, 403, or 5XX | any | `INDETERMINATE` | blocked |

A 200 on the DNS-record and page-rule reads proves the token reaches this zone with a live grant, which excludes a dead token and a wrong zone id. It does not exclude a token lacking `Config Settings Read` specifically, because those reads carry different permission groups. `ABSENT-UNCORROBORATED` therefore names exactly that residual, and seam 0005 inherits it as a precondition rather than as a fact.

**Blocked is a shipped outcome.** On `INDETERMINATE` the seam still commits the record, states that OQ-1 is unresolved and that no create-vs-import decision is locked, names the out-of-band action — an operator with dashboard or `API Tokens Read` access confirms the token's policies for zone `8b31c6f0d9a24e7f5c08b2ad61e97f43` — and states that seam 0005 is not authorized to start. Token rotation and re-scoping remain out of scope here.

### 5. Where evidence lives and what is redacted

**Options considered.** (a) Append a section to `docs/runbooks/cloudflare.md`. (b) A new file under `docs/runbooks/`. (c) A file under `.seams/`.

**Approach chosen.** (b): `docs/runbooks/cloudflare-preflight-rl412.md`.

**Rationale.** Option (c) is not durable: `.gitignore:7` ignores `.seams/`, so the record seam 0005 and CH-007 must read would exist only behind a `git add -f`. Option (a) mixes a point-in-time evidence snapshot into a living runbook whose "Token rotation", "Purging cache", and "DNS record rotation" sections are operational procedure, and it grows the diff surface of the document that already publishes the zone, account, and DNS record IDs. Nothing under `docs/**` is matched by `scripts/affected.mjs:150-165`, so either option is CI-free; durability and separation decide it.

**Redaction rules, decided before capture.**

| Datum | Rule | Reason |
| --- | --- | --- |
| Zone id, account id, the five DNS record ids | Commit verbatim | `docs/runbooks/cloudflare.md` already publishes all of them in "IDs and authentication" and the DNS ownership table |
| DNS record `content` for proxied records | Replace with `<origin:{record-name}>` | The origin address of a proxied record is not public, and CH-006 shows the ALB security group is not yet locked down |
| DNS record name, type, proxied flag, TTL | Commit verbatim | This is the decision-relevant surface and it is public for proxied names |
| Zone SSL mode value | Commit verbatim | It is the rollback baseline and the blast-radius denominator for Locked Decision 5 |
| Ruleset id, rule ids, `action`, `expression`, `action_parameters`, rule order | Commit verbatim | Rollback fidelity requires reconstructing every rule, because a rule omitted from configuration is deleted on apply |
| Page rule id, targets, actions, status, priority | Commit verbatim | Precedence over configuration rules makes each one decision-relevant |
| Token value, `Authorization` header, token `id` from P1 | Never write to the record, to a file, or to captured output | The token `id` is the lookup key for the token-detail endpoint and appears in the rotation workflow |
| Token `status`, per-probe HTTP status codes | Commit verbatim | These are the audit trail of the capability verdict |
| Any Terraform plan file or plan output | Never produced by this seam | Locked Decision 6 classifies plan files for this zone as sensitive artifacts that must not be committed or pasted |

Raw API responses are written to a working directory created with `mktemp -d` outside the repository and are never staged. The record carries the normalized, redacted tables plus a SHA-256 digest per captured response, so the freshness re-check at seam 0005 is a digest comparison rather than a re-read of raw JSON.

### 6. Staging discipline

**Options considered.** (a) `git add -A`. (b) `git add` by explicit path.

**Approach chosen.** (b), and this is the only acceptable option: `git add -A` or `git add .` would stage the untracked root-level `preflight.sh`, which the scope forbids touching. `git add -f` is forbidden in this seam for any path.

## Proposed Code Changes

### `scripts/cf-preflight-inventory.sh` (new, slot c1) — CH-004

The single operator entry point. Shape follows `scripts/prod-db-dump.sh`: docstring header stating that every request is a GET and that the token is read from stdin, `set -euo pipefail`, usage block.

Pinned contracts:

- **Zone id is a readonly constant** equal to `8b31c6f0d9a24e7f5c08b2ad61e97f43`, with a comment citing the "IDs and authentication" section of `docs/runbooks/cloudflare.md`. It is not an argument. The script is single-zone by name, and a constant removes the operator-typo path to a different zone.
- **Every `curl` invocation begins with `-q` as its first option**, then `--fail-with-body -sS`. `-q` is mandatory on every call because a curlrc can inject URLs, methods, request bodies, and redirects, which is a live mutation path in a script whose read-only property is otherwise unenforced.
- **No mutating flag appears anywhere in the file**: no `-X`, `--request`, `-d`, `--data`, `--data-raw`, `--data-binary`, `-T`, `--upload-file`, and no `--location`. No URL containing `purge_cache` appears.
- **Auth is supplied through a stdin `--config -` fragment**, never through argv.
- **Every response is asserted fail-closed** with `jq -e '.success == true'` before its body is used, mirroring the CH-002 preflight pattern.
- **Output ends with exactly one terminal line**, either `PASS: <verdict>` or `HALT: <reason>`, and the exit code is 0 only on `PASS`.
- **Exit code is non-zero on every `HALT`**, including `TOKEN-INVALID`, the placeholder-token check, and `INDETERMINATE`.

Captures, in order:

1. P1 `GET /user/tokens/verify`.
2. Zone SSL mode. The read path for the zone setting is not fixed by the Context Pack; the implementer uses the documented GET form for the pinned API surface and records the exact URL used in the evidence file. The plan pins the captured field, which is the zone's current SSL mode value, not the path.
3. Proxied DNS records. The read path is likewise not fixed by the pack and is recorded in the evidence file. Required fields per record: id, name, type, proxied flag, TTL, and `content` under the redaction rule. The capture must cover `app`, `api`, `metrics`, `staging`, and `downloads.relayhq.io`, and the script halts if any of the five is absent from the response.
4. Page rules, as **two** reads of `GET /zones/{zone_id}/pagerules`, one with `status=active` and one with `status=disabled`. A single unfiltered read is a defect, because the `status` filter defaults to a single status value. The script halts unless both reads returned 200. Any page rule carrying an SSL setting action is flagged in the output, because page rules take precedence over configuration rules.
5. P2 `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint`, capturing on 200 the ruleset id, name, kind, phase, and every rule with its id, action, expression, enabled flag, `action_parameters`, and position in the list.
6. P3 `GET /user/tokens/{token_id}` then `GET /user/tokens/permission_groups`, both best-effort, both non-fatal on non-200.

Then classification per the tables in Design Decisions 3 and 4, and emission of the redacted, normalized record body on stdout for the operator to paste into the document.

### `scripts/cf-preflight-inventory-test.sh` (new, slot c1) — CH-004

An offline self-test in the established shape of `scripts/kill-ports-test.sh`: builds a temp dir, shims `curl` and `jq` as fake executables in a `fake_bin` directory prepended to `PATH`, and asserts exit codes and output with no live dependency. No job in `.github/`, `package.json`, or `affected.mjs` references `*-test.sh`, so it adds no CI cost and is run by hand.

The `curl` shim records every invocation's full argv to a file and replays a fixture body chosen by the requested URL. That recording is what makes the two most important assertions possible offline, before the script is ever pointed at production.

### `docs/runbooks/cloudflare-preflight-rl412.md` (new, slot c2) — CH-004

The durable decision record. Required sections, in order:

1. **Run header** — UTC timestamp, operator, the slot c1 commit SHA of the script that was executed, the token source used, and the per-probe HTTP status list.
2. **Zone SSL baseline** — the current SSL mode value, labelled as the rollback baseline and as permanently out of bounds for change under Locked Decision 5.
3. **Proxied-record inventory** — one row per record, redacted per the table above.
4. **Page-rule surface** — both status reads, with any SSL-action page rule called out explicitly.
5. **`http_config_settings` entry-point surface** — the complete ruleset with every rule in order, or the explicit statement that P2 returned 404.
6. **Token capability verdict** — one of `CARRIES-WRITE`, `LACKS-WRITE`, `UNPROVEN`, with the P1/P3 evidence and the mandatory caveat that the result is proven of the token source actually used and is inherited by the GitHub environment secret only if the two are identical.
7. **Locked decision** — one of `import-and-preserve`, `create-fresh (conditional)`, or `blocked`, with its OQ-1 verdict from the classification table.
8. **Binding contract for seam 0005** — written per branch, as specified below.
9. **Freshness contract** — the normalized SHA-256 digest of the captured surface, plus the requirement that seam 0005 re-runs `scripts/cf-preflight-inventory.sh` immediately before its apply and re-plans if the digest differs.

Branch-specific content for section 8:

- **`EXISTS` / import-and-preserve.** Seam 0005 imports with `terraform import cloudflare_ruleset.<name> 'zones/8b31c6f0d9a24e7f5c08b2ad61e97f43/<ruleset_id>'` and must declare every rule captured in section 5, in the captured order, alongside the new hostname-scoped rule. The record states verbatim that Terraform manages every rule of a ruleset it declares and that a rule omitted from configuration is deleted on apply. Import itself is out of scope for this seam; only the instruction is recorded.
- **`ABSENT-UNCORROBORATED` / create-fresh, conditional.** Seam 0005 declares a fresh `cloudflare_ruleset` with `kind`, `name`, and `phase` set, and `rules[].action_parameters.ssl` set to `strict` on a hostname-scoped expression. The condition is stated explicitly: a zone holds at most one entry-point ruleset per phase, the 404 was ambiguous, and the freshness re-run is what converts the conditional decision into an authorized one.
- **`INDETERMINATE` / blocked.** OQ-1 remains unresolved, no create-vs-import decision is locked, seam 0005 is not authorized to start, and the named out-of-band action is recorded.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Add the read-only inventory script and its offline self-test, before any production request is issued | `scripts/cf-preflight-inventory.sh`, `scripts/cf-preflight-inventory-test.sh` | `shellcheck scripts/cf-preflight-inventory.sh scripts/cf-preflight-inventory-test.sh && bash scripts/cf-preflight-inventory-test.sh && ! grep -qE -- '(-X\|--request\|--data\|--upload-file\|--location\|purge_cache)' scripts/cf-preflight-inventory.sh` |
| c2 | Add the captured baseline and the locked create-vs-import decision record | `docs/runbooks/cloudflare-preflight-rl412.md` | `test -f docs/runbooks/cloudflare-preflight-rl412.md && ! git diff --cached --name-only \| grep -q '^infra/' && git status --porcelain \| grep -q '^?? preflight\.sh$'` |

Slot c1 is committed before the production run so the executed script is digest-identified in the c2 record, which mirrors the reviewed-artifact binding Locked Decision 6 imposes on the follow-on apply.

## Production Deploy Safety

No path under `infra/` is added or changed, so `scripts/affected.mjs:119-136` raises neither the `deploy-web` nor the `infra` reason, and merging this seam to `main` triggers no staging deploy plan or apply. `scripts/affected.mjs:150-165` matches no path under `docs/**`, so the new record raises no docs lint reason. Neither new script matches `scripts/deploy-*.sh`, so neither is a deploy input. CI runs no shellcheck, so the c1 verification is a local gate by design and not a CI expectation.

Branch from `origin/main` as `feat/rl412-ch004-cloudflare-preflight-gate`; the PR targets `main` and is listed in base PR #455's nested stack list. Nothing is pushed before the Tier 3 report gate.

## Test Plan

Offline assertions in `scripts/cf-preflight-inventory-test.sh`, by name and expected outcome:

- `every curl invocation starts with -q` — the recorded argv file shows `-q` as the first option of every invocation; fails otherwise.
- `no mutating verb ever reaches curl` — no recorded invocation contains `-X`, `--request`, `--data*`, `-T`, `--upload-file`, or `--location`.
- `token never appears in recorded argv` — the fixture token string is absent from the recorded argv file.
- `entrypoint 200 locks import-and-preserve` — verdict `EXISTS`, exit 0, terminal `PASS` line.
- `entrypoint 404 with all other reads 200 locks conditional create-fresh` — verdict `ABSENT-UNCORROBORATED`, exit 0, and the output does not contain an unconditional create-fresh instruction.
- `entrypoint 404 with a failing zone read blocks` — verdict `INDETERMINATE`, non-zero exit, terminal `HALT` line.
- `entrypoint 403 blocks` — verdict `INDETERMINATE`, non-zero exit.
- `verify returning a non-active status halts before any zone read` — the recorded argv file contains exactly one invocation.
- `whitespace-only token halts before any request` — the recorded argv file is empty.
- `single page-rule status read is rejected` — a fixture where only the `status=active` read succeeds produces a `HALT`.
- `missing proxied record halts` — a fixture omitting `downloads` from the DNS response produces a `HALT`.
- `policy readback 403 does not fail the run` — verdict `UNPROVEN` with exit 0 when P2 succeeded.
- `record output contains no origin content and no token id` — the emitted record body contains the `<origin:` placeholder and none of the fixture origin or token-id strings.

Verification commands are exactly the two Planned Commits rows. Both run offline. The production run itself is operator-executed evidence, not a test, and its captured statuses are recorded in the c2 document.

Slow-path verification is not recommended and no equivalent exists for this seam: there is no runtime behavior to regress, and the only live-system interaction is the read-only run this plan authorizes.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| An operator `~/.curlrc` injects a method or body into a request | A mutating request reaches the production zone under a token that may hold write permission; outage-level | Agent must check instructions | Addressed: `-q` first on every invocation, asserted offline by the argv-recording shim |
| A single unfiltered `GET /zones/{zone_id}/pagerules` read is used | A `disabled` or `active` page rule with an SSL action is missed, and seam 0005's configuration rule is silently overridden by page-rule precedence | Agent may decide | Addressed: two status-filtered reads, both required to return 200 |
| P2's 404 is read as "absent" when it was an authorization failure | Seam 0005 creates a second entry point for a phase that holds at most one, and Terraform deletes every rule omitted from configuration | Agent must confirm with user | Addressed: the `ABSENT-UNCORROBORATED` verdict, the conditional create-fresh contract, and the pre-apply freshness re-run |
| The AWS Secrets Manager copy is stale or is still the single-space placeholder | The capability verdict describes a token that is not the one Terraform authenticates with | Agent must confirm with user | Addressed: placeholder halt, plus the mandatory source caveat in the record |
| The write permission cannot be proven non-mutatively | Seam 0005 is planned on an assumption and fails at apply | Agent must confirm with user | Addressed: `UNPROVEN` is a declared terminal outcome with a binding contract for seam 0005 |
| The captured ruleset surface is incomplete | The rollback baseline cannot reconstruct a deleted rule after seam 0005's apply | Agent must check instructions | Addressed: every rule's id, action, expression, `action_parameters`, and order are captured verbatim |
| `git add -A` stages the untracked root-level `preflight.sh` | Scope excess; a non-seam-owned file enters the diff | Agent may decide | Addressed: explicit-path staging only, asserted by the c2 verification |
| Origin addresses of proxied records are committed | The origin surface is published while CH-006's ALB lockdown is still outstanding | Agent may decide | Addressed: `content` redacted to `<origin:{name}>` |
| The token value or id reaches a committed file or captured output | Production credential exposure | Agent must check instructions | Addressed: stdin-only intake, `--config -` auth, redaction table, and the offline token-leak assertion |
| The zone state changes between this capture and seam 0005's apply | Seam 0005 applies against a stale baseline | Agent may decide | Addressed: normalized digest plus the mandatory pre-apply re-run |
| A read path not fixed by the Context Pack is chosen wrongly by the implementer | The DNS or SSL-mode capture reads the wrong surface | Agent must check instructions | Addressed: the exact URL used is recorded in the evidence file and is reviewable at the report gate |
| The zone-wide SSL mode is changed in any form | Permanently forbidden by Locked Decision 5; strict mode reaching the zone is outage-level for `downloads.relayhq.io` | Agent must ask user what to do | Addressed: no write verb exists in the script, no `cloudflare_zone_setting` resource is added, and no Terraform runs |

## Dependencies

- Seam 0003 committed.
- Base PR #455 merged, so this seam branches from `origin/main`.
- An operator with read access to AWS Secrets Manager `relayhq-prod/cloudflare-api-token` in account `731408225964`, or with the GitHub environment secret value in hand.
- Local `shellcheck`, `jq`, and `curl` present; the pinned local curl is 8.7.1.
- The Tier 3 `/discuss` human plan approval recorded before implementation begins.
