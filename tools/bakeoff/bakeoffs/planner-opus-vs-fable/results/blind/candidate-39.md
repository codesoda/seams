---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "Cloudflare preflight decision gate for CH-004"
tier: 3
tier_rationale: "Tier 3 under **Approval Tiers** because the seam executes against the live production zone with the production Cloudflare token, which the Tier 2 'verifiably changes no live behavior' argument of Locked Decision 7 does not cover."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "feat/rl412-ch004-cf-preflight-gate"
pr_strategy: "independent seam PRs to main"
seam_pr_shape: "independent_pr"
merge_strategy: "Independent to main — branch from origin/main, PR targets main (base PR #455 merged)"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "OQ-1 is seam-blocking: no create-vs-import decision and no strict-mode mechanics may be chosen until the zone's ruleset, page-rule, DNS, and SSL-mode surface is inventoried. This seam exists so that the deciding evidence is captured, redacted, and written down before seam 0005 states any Terraform mechanics in a plan a human approves."
summary: "Adds a reviewed read-only Cloudflare inventory script plus its offline self-test, and commits the redacted decision record that closes OQ-1 and locks create-fresh vs import-and-preserve."
key_points:
  - "Every zone call is GET, every curl starts with -q, and the script is proven offline against shimmed curl before it touches prod."
  - "A bare 404 on the phase entrypoint read is never interpreted alone; absence requires a successful zone ruleset list in the same run."
  - "Write permission is tested non-mutatingly and may legitimately resolve to 'unprovable' — that outcome is pre-authorized, not a re-plan trigger."
depends_on: ["0003"]
expected_files:
  - scripts/cf-preflight-inventory.sh
  - scripts/cf-preflight-inventory-test.sh
  - docs/evidence/rl412-ch004-cloudflare-preflight.md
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
created_at: "2026-07-24"
---

# Seam Plan: 0004 - Cloudflare preflight decision gate for CH-004

Front matter above is the skim index. Sections below are the reviewable body.

## Human Summary

Captures the production zone's current configuration surface — which records
are proxied, what the zone's SSL mode is, what page rules and configuration
rulesets already exist — and writes it down as a rollback baseline. On that
evidence it locks one decision: whether the strict-mode change later builds a
fresh entry-point ruleset or must import and preserve an existing one. It also
tests, without changing anything, whether the production token can perform the
write that decision implies.

Why now: OQ-1 is seam-blocking, and Locked Decision 5 requires the preflight to
be a completed decision gate before any mechanics are chosen. Nothing about the
zone changes and no user or operator sees any behavior difference; the only
observable output is a committed evidence document and one new operator script.

Tier 3 detail: the risky change is not the diff but the act — an operator runs a
script against the live `relayhq.io` zone holding `PROD_CLOUDFLARE_API_TOKEN`.
The single entry carrying it is `scripts/cf-preflight-inventory.sh`, whose
every zone call is a GET. Blast radius if that discipline fails: a mutating
call against the zone's single `http_config_settings` entry point or its SSL
mode is an outage-level production change. Out of scope: any Terraform file,
any apply, any state import, any SSL mode change.

## Discovery Summary

- `docs/runbooks/cloudflare.md` already publishes the zone ID
  `8b31c6f0d9a24e7f5c08b2ad61e97f43`, the account ID, and all five DNS record
  IDs. That sets the exposure baseline for what this seam may commit: those
  identifiers are already public in-repo, so re-recording them adds no new
  exposure.
- The same runbook documents `POST /zones/{zone_id}/purge_cache` and a DNS
  record rotation procedure. Both are mutating and live in the file an
  implementer will read for endpoint shapes; the script must contain neither.
- `curl` reads `~/.curlrc` unless `-q` is the first command-line option, and a
  curlrc can inject URLs, methods, request bodies, and redirects. Read-only
  discipline is therefore not a property of writing GET calls; it is a property
  of writing `-q` first on every call.
- The published Cloudflare schema for
  `GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint` documents only a
  generic 4XX, and the live API returns 404 both for a missing entrypoint and
  for some authorization failures. The single most natural read in this seam is
  the one read that cannot be trusted in isolation.
- `GET /zones/{zone_id}/pagerules` takes a `status` filter that defaults to a
  single status value. One unfiltered read silently omits every page rule in
  the other status. Page rules take precedence over configuration rules and
  legacy page rules support an SSL setting action, so an omitted disabled rule
  is a live hazard, not a curiosity.
- `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups` are
  tagged `API Tokens Read`, a user-scoped permission, and a zone-scoped token
  carries no user-scoped permissions. The obvious way to resolve the token's
  effective grants is expected to fail for exactly the token under test.
- `scripts/affected.mjs:119-136` routes any changed file under `infra/` into
  both the `deploy-web` and `infra` reasons, and a `deploy-web` reason on merge
  to `main` triggers the staging deploy. This seam changes no `infra/` file, so
  it triggers neither.
- `scripts/affected.mjs:150-165` lists specific root markdown files for docs
  lint and matches nothing under `docs/**`; `scripts/` appears there only as
  `scripts/deploy-*.sh`. A new `docs/evidence/*.md` file and a script not named
  `deploy-*` route to no CI reason at all.
- `scripts/kill-ports-test.sh` is an existing offline self-test pattern: temp
  dir, fake executables in a `fake_bin` directory prepended to `PATH`,
  assertions on exit codes and output, no live dependency. No job in
  `.github/`, `package.json`, or `affected.mjs` references `*-test.sh`.
- `scripts/prod-db-dump.sh` reads its secret from stdin, with the comment
  *"argv is world-readable via ps"*. That is the house rule for secret intake.
- The AWS Secrets Manager copy at `relayhq-prod/cloudflare-api-token` was
  created with a single-space placeholder and populated out of band, and the
  runbook does not record whether it has been synchronized since. The runbook
  also states the AWS copies *"are not provider authentication for the same
  apply; the GitHub environment secrets are."* GitHub environment secrets
  cannot be read back through any API. So the token an operator can obtain is
  not provably the token the deploy uses.
- `aws sts get-caller-identity` on this checkout returns the prod account
  `arn:aws:iam::731408225964:user/admin`. The operator's shell is already
  authenticated to production.
- The untracked root-level `preflight.sh` is untracked and not ignored, so
  `git add -A` or `git add .` would stage it. `.gitignore:7` ignores `.seams/`.

## Seam Boundary

- **Smallest slice now**: two commits. `c1` adds
  `scripts/cf-preflight-inventory.sh` and its offline self-test
  `scripts/cf-preflight-inventory-test.sh`, with no live call made. `c2` adds
  `docs/evidence/rl412-ch004-cloudflare-preflight.md`, the redacted decision
  record produced by one operator run of that script against the live zone.
- **Checklist coverage**: CH-004, preflight portion only.
- **Explicit non-scope**: the hostname-scoped configuration rule itself —
  `cloudflare_ruleset` Terraform, its strict SSL mode, its tfvars gate, and its
  prod apply — is seam 0005. Also excluded: any `terraform apply`; any
  plan-file authorization gate or use of the Locked Decision 6 digest-bound
  apply procedure; importing the existing entry-point ruleset into Terraform
  state; any zone-wide SSL mode change, permanently forbidden by Locked
  Decision 5; making `downloads.relayhq.io` strict-valid; CH-005 origin
  redirect; CH-006 ALB SG lockdown; the CH-007 runbook sweep beyond this
  baseline; the untracked root `preflight.sh`, which this seam must not stage,
  modify, or delete; and rotating, re-scoping, or creating any Cloudflare API
  token.
- **Why this is not smaller**: the inventory and the token test share one
  authenticated operator run against production. Splitting them into two seams
  doubles the number of times a production secret is handled and the live zone
  is touched, which is the seam's dominant risk. Splitting the script from the
  decision record is exactly what the two commit slots do, so the reviewable
  script is fixed on disk before it is ever pointed at the zone.

## Tier Rationale and Gates

- **Tier evidence**: the diff is docs plus two shell scripts, which reads as
  Tier 1 by category. It is not Tier 1, because the seam's product is the
  result of running one of those scripts against the live production zone with
  `PROD_CLOUDFLARE_API_TOKEN` in hand. Locked Decision 7 defaults RL-412 work
  to Tier 3 and permits a Tier 2 argument only where a seam *verifiably*
  changes no live behavior. The verification available here is procedural —
  the risk flag `read-only-discipline-enforced-by-procedure-not-by-tooling`
  says so — and no tooling in this repo can prove a shell script issued no
  mutating HTTP call against a live zone. An unverifiable no-change claim is
  not the Locked Decision 7 carve-out. `prod-cloudflare-token-secret-handling`
  is a secrets-domain flag, which floors routing at Tier 3 independently. The
  scope's provisional Tier 2 is therefore rejected.
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval
  before implementation begins; that approval covers both declared slots. The
  human plan gate is load-bearing here rather than ceremonial — it is the last
  point before a human authorizes production access. After implementation:
  report-reviewer approval plus a `/discuss` human approval before the final
  commit and any publication. Slot `c1` commits locally under the approved slot
  list and is not pushed before that gate.
- **Risk alignment**: every row in the risk matrix below is either a live-zone
  interaction, a secret-handling rule, or a downstream-binding decision. None
  of them is an artifact of bundling independent concerns, so the tier is not
  inflated by a bad carve.

## Design Decisions

### D1 — A tracked, reviewed script rather than inline runbook commands

- **Options considered**: (a) a new tracked script under `scripts/`; (b) the
  commands written inline in the evidence document and pasted by the operator;
  (c) extending the untracked root-level `preflight.sh` left by CH-002.
- **Approach chosen**: (a), a new `scripts/cf-preflight-inventory.sh`.
- **Rationale**: read-only discipline is enforced by procedure, so the
  procedure has to be a reviewable artifact that exists before it runs. Option
  (b) gives a reviewer prose and the zone a paste buffer; nothing guarantees
  the commands run match the commands reviewed, and inline commands cannot be
  self-tested offline. Option (c) is forbidden by scope — `preflight.sh` is not
  seam-owned and must not be modified — and it is untracked, so it would carry
  no review history. Option (a) also inherits the `prod-db-dump.sh` shape
  (docstring header, `set -euo pipefail`, usage block, secret from stdin) that
  operators here already recognize.

### D2 — Script name must not match `deploy-*`, and its self-test must not run in CI

- **Options considered**: any name under `scripts/`; a name under a new
  directory.
- **Approach chosen**: `scripts/cf-preflight-inventory.sh` with sibling
  `scripts/cf-preflight-inventory-test.sh`.
- **Rationale**: `affected.mjs:150-165` shows `scripts/` paths appear only as
  `scripts/deploy-*.sh`, treated as deploy inputs. A `deploy-`prefixed name
  would route this operator script into deploy reasons. `*-test.sh` is
  referenced by no job in `.github/`, `package.json`, or `affected.mjs`, so the
  self-test is operator-run by construction and cannot fire in CI against a
  runner with no credentials.

### D3 — `-q` first on every curl invocation

- **Options considered**: rely on GET-only URLs; unset `HOME`; pass `-q` first
  on every call.
- **Approach chosen**: `-q` as the first command-line option on every curl
  invocation, asserted by the self-test.
- **Rationale**: `curl` reads `~/.curlrc` on startup unless `-q` is first, and
  a curlrc can inject URLs, methods, request bodies, and redirects. Without
  `-q`, "every call is a GET" is a statement about the script, not about the
  request that leaves the machine. Unsetting `HOME` is weaker: it depends on
  invocation environment rather than on the reviewed text of the script, and a
  reviewer cannot check it by reading the script alone.

### D4 — Disambiguating the entrypoint 404

- **Options considered**: (a) treat 404 on the phase entrypoint read as
  "absent"; (b) treat 404 as inconclusive always and escalate to a human; (c)
  require a corroborating control read in the same run.
- **Approach chosen**: (c). Absence is concluded only when the zone ruleset
  list read — the same `Config Settings Read` permission group as the
  entrypoint read — returns 200 in the same run *and* contains no zone-kind
  ruleset in the `http_config_settings` phase, *and* the entrypoint read
  returns 404. Any other combination is `blocked`.
- **Rationale**: the live API returns 404 both for a missing entrypoint and for
  some authorization failures, so (a) can silently convert "the token can't see
  it" into "create a fresh one" — which is the exact path that clobbers an
  existing entry-point ruleset downstream, since a zone holds at most one
  entry-point ruleset per phase. (b) never resolves OQ-1 and defeats the seam.
  (c) makes the ambiguous case distinguishable with a second read that requires
  the same permission: if that read succeeds, the 404 is not an authorization
  failure. The two reads must agree, and disagreement is `blocked` rather than
  a tie broken by preference.

### D5 — Page rules read twice, once per status

- **Options considered**: one unfiltered `GET /zones/{zone_id}/pagerules`; one
  read per status value.
- **Approach chosen**: two reads, `status=active` and `status=disabled`, both
  captured; the union is the baseline.
- **Rationale**: the `status` filter defaults to a single status value, so one
  unfiltered read returns only rules of that status and would produce a
  rollback baseline that is silently incomplete. Page rules take precedence
  over configuration rules and legacy page rules support an SSL setting action,
  so a disabled page rule with an SSL action is a latent override of the
  configuration rule seam 0005 will create — it becomes live the moment anyone
  re-enables it. Only reasonable option; the single-read alternative loses on a
  documented API behavior, not on taste.

### D6 — The write-permission test, and accepting "unprovable" as a result

- **Options considered**: (a) resolve the token's policies via
  `GET /user/tokens/{token_id}` plus `GET /user/tokens/permission_groups`; (b)
  issue a write with a harmless body and roll it back; (c) run
  `terraform plan` with the full prod variable set; (d) attempt (a), fall back
  to a bounded enumerated outcome, and permit an operator dashboard attestation.
- **Approach chosen**: (d).
- **Rationale**: (a) alone is unsound as a sole test. Both endpoints are tagged
  `API Tokens Read`, a user-scoped permission, and a zone-scoped token carries
  no user-scoped permissions — so the expected result for exactly the token
  under test is a failure, and that failure says nothing about
  `Config Settings Write`. It is still worth attempting, because if it *does*
  succeed the answer is definitive. (b) is a mutation and is forbidden by the
  boundary; the risk flag `accidental-mutation-would-be-outage-level` is the
  reason the boundary exists. (c) does not test the right thing: a plan reads
  the API, so a successful plan proves provider authentication and
  `Config Settings Read`, not Write — and Locked Decision 6 makes plan files
  for this zone sensitive artifacts, so (c) buys credential and plan-file
  handling risk for evidence that does not answer the question. That resolves
  the second known unknown: no faithful non-mutating write proof exists for a
  zone-scoped token, so the seam records the strongest true statement instead
  of manufacturing a weaker false one. The recorded value is one of
  `write-confirmed`, `write-unprovable`, `operator-attested`, or `read-denied`,
  defined in D7's schema. `write-unprovable` is a **successful** seam outcome,
  pre-authorized here so it does not force a re-plan: it converts into a
  first-class obligation on seam 0005, which must treat a write-permission
  failure as a fail-closed abort at apply time under the Locked Decision 6
  digest-bound procedure. `operator-attested` covers a human reading the
  token's permissions in the Cloudflare dashboard, which is the out-of-band
  operator action the scope already anticipates; it is recorded with the
  attesting operator, and it never authorizes minting or re-scoping a token
  inside this seam.

### D7 — Evidence split: ignored raw captures, committed redacted record

- **Options considered**: (a) commit raw API JSON alongside the write-up; (b)
  keep everything local and uncommitted; (c) raw captures in an ignored
  directory, a redacted record committed.
- **Approach chosen**: (c). Raw responses are written to
  `.seams/RL-412/0004-evidence/` and the committed artifact is
  `docs/evidence/rl412-ch004-cloudflare-preflight.md`.
- **Rationale**: (b) fails the scope requirement that the baseline be
  *durable*, and a rollback baseline that lives on one laptop is not a rollback
  baseline. (a) commits unreviewed response bodies including DNS record
  contents, which are origin addresses. (c) gets durability without bulk
  exposure, and `.gitignore:7` already ignores `.seams/`, so an ordinary
  `git add -A` cannot stage the raw captures; only `git add -f` could, and this
  plan forbids it. That resolves the third known unknown. The redaction rules,
  which the implementer applies with no further judgment:
  - The token **value** is never written to any file, never echoed, never
    passed in argv, and never appears in a terminal transcript pasted anywhere.
  - The token `id` and `status` from `GET /user/tokens/verify` **are** recorded
    in the committed record. They are identifiers, not credentials, and seam
    0005 needs the id to check it is testing the same token.
  - The zone ID, the account ID, and the five DNS record IDs **are** recorded.
    `docs/runbooks/cloudflare.md` already publishes all of them.
  - Ruleset IDs and rule IDs **are** recorded. They are the same class as the
    published record IDs, and seam 0005 needs the ruleset id for the documented
    import form `zones/<zone_id>/<ruleset_id>`.
  - DNS record **content** values are redacted to `<redacted-origin>` in the
    committed record; each record is summarized as name, type, and proxied
    status only. Full contents stay in the ignored capture.
  - No Terraform plan file is produced, pasted, or committed, per Locked
    Decision 6. This seam produces none.

  The committed record opens with a machine-readable header so the decision is
  greppable and cannot drift from the prose:

  ```yaml
  decision: create-fresh | import-and-preserve | blocked
  entrypoint_ruleset_present: true | false | unknown
  entrypoint_ruleset_id: "<id>" | null
  zone_ssl_mode: "<value>"
  token_id: "<id>"
  token_write_permission: write-confirmed | write-unprovable | operator-attested | read-denied
  page_rule_ssl_hazard: true | false
  captured_at: "YYYY-MM-DD"
  ```

### D8 — Token intake from stdin, and what to do when provenance is unprovable

- **Options considered**: token via argv; token via environment variable; token
  via stdin.
- **Approach chosen**: stdin, matching `prod-db-dump.sh` whose comment states
  *"argv is world-readable via ps"*.
- **Rationale**: same threat, same house rule; an environment variable is
  better than argv but still leaks into child processes and shell history via
  the assignment. Separately, provenance cannot be proven: GitHub environment
  secrets cannot be read back through any API, and the AWS copy at
  `relayhq-prod/cloudflare-api-token` was created with a single-space
  placeholder with no recorded synchronization since. The runbook is explicit
  that the AWS copies are not the provider authentication for the apply. So the
  plan pins the rule rather than a guess: the record's `token_id` field is the
  identity anchor, and the record states in one line that the tested token's
  identity against the deploy-time secret is unverified. Seam 0005 must
  re-establish permission at apply time and may not treat this seam's
  `write-confirmed` as a substitute. If the operator sources the token from the
  AWS copy, the script fails closed with an explicit `FAIL` when the retrieved
  value is blank or whitespace-only, without printing the value.

### D9 — Endpoint paths the Context Pack does not name

- **Options considered**: guess the paths in the plan; pin the properties and
  let the implementer resolve the exact paths.
- **Approach chosen**: the latter.
- **Rationale**: the pack names the phase entrypoint read, the page-rules list,
  the two token endpoints, and the token verify endpoint exactly. It does not
  name the zone-settings read or the DNS-records list path. Writing a guessed
  path into a plan that authorizes production access is the failure mode this
  seam exists to avoid. The implementer resolves those two paths from
  Cloudflare's published API documentation, subject to three pinned
  constraints: the method is GET, the scope is this zone, and the response is
  captured raw into the ignored evidence directory. Any resolved path that is
  not a GET is a stop-and-ask.

## Proposed Code Changes

### `scripts/cf-preflight-inventory.sh` (new) — CH-004

Operator-run, read-only. Shape follows `prod-db-dump.sh`: docstring header,
`set -euo pipefail`, usage block, secret read from stdin. Fail-closed assertion
style follows the untracked CH-002 preflight it does not modify:
`curl --fail-with-body -sS`, `jq -e` assertions, one explicit `PASS` line
printed only on full success.

Contract:

- Reads the API token from stdin only. Never accepts it in argv or the
  environment. Never echoes it.
- Every HTTP call is `curl -q ... --fail-with-body -sS` with `-q` as the first
  option. No `-X`, `--request`, `-d`, `--data`, `-T`, or `-L` appears anywhere
  in the file.
- Writes each raw response to `.seams/RL-412/0004-evidence/<step>.json`,
  creating the directory if absent.
- Steps, in order:
  1. `GET /user/tokens/verify` — asserts `.success == true`, records `id` and
     `status`.
  2. Zone ruleset list for zone `8b31c6f0d9a24e7f5c08b2ad61e97f43` — must
     return 200.
  3. `GET /zones/8b31c6f0d9a24e7f5c08b2ad61e97f43/rulesets/phases/http_config_settings/entrypoint`
     — 200 or 404 are both expected outcomes; any other status is a failure.
  4. `GET /zones/8b31c6f0d9a24e7f5c08b2ad61e97f43/pagerules?status=active`.
  5. The same endpoint with `status=disabled`.
  6. DNS records list for the zone (path per D9).
  7. Zone SSL mode read (path per D9).
  8. `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups`.
- Steps 1-7 are fail-closed: any non-expected status aborts with a `FAIL:` line
  and a non-zero exit, and no `PASS` is printed.
- Step 8 is the single tolerated-failure call and must be explicitly guarded so
  `set -e` does not abort the run. A failure there prints
  `NOTE: token policy read unavailable (expected for a zone-scoped token)` and
  sets the outcome to `write-unprovable`.
- Emits a summary block to stdout, in the D7 header field order, that the
  operator transcribes into the record. The summary applies the D7 redaction
  rules itself: DNS content values are printed as `<redacted-origin>`.
- Exit codes: `0` with `PASS` only when steps 1-7 all succeeded and the
  entrypoint determination is unambiguous per D4; `1` otherwise.

### `scripts/cf-preflight-inventory-test.sh` (new) — CH-004

Offline self-test on the `kill-ports-test.sh` pattern: temp dir, a `fake_bin`
directory prepended to `PATH` holding a fake `curl` that replays fixtures and
records its own argv, no live dependency. `jq` is used for real; it is present
locally. Named `*-test.sh`, which no job references, so it never runs in CI.

Fixtures and expected outcomes are listed in the Test Plan.

### `docs/evidence/rl412-ch004-cloudflare-preflight.md` (new) — CH-004

The durable decision record. Opens with the D7 machine-readable header, then:

- The rollback baseline: proxied-record inventory for `app`, `api`, `metrics`,
  `staging`, and `downloads.relayhq.io`, each as name, type, and proxied
  status; the zone's current SSL mode; the complete
  `http_config_settings` surface; and the union of active and disabled page
  rules.
- The OQ-1 answer and the create-vs-import decision with the two reads that
  support it.
- The token-permission outcome and the one-line statement that the tested
  token's identity against the deploy-time secret is unverified.
- A short "hand-off to seam 0005" section stating which of the branches in the
  Test Plan fired and what 0005 is bound to do as a result.
- Findings that belong to `docs/runbooks/cloudflare.md` — DNS drift against the
  published ownership table, the AWS copy's synchronization status — are
  **recorded here as CH-007 input, not edited into the runbook**. Editing the
  runbook in this seam is scope excess.

### Files this seam must not touch

`infra/**` — any change there routes into the `deploy-web` and `infra` CI
reasons per `affected.mjs:119-136`, and a `deploy-web` reason on merge to
`main` triggers the staging deploy. The untracked root `preflight.sh` — not
seam-owned. `docs/runbooks/cloudflare.md` — CH-007.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | Add the read-only inventory script and its offline self-test; no live call made | `scripts/cf-preflight-inventory.sh`, `scripts/cf-preflight-inventory-test.sh` | `shellcheck scripts/cf-preflight-inventory.sh scripts/cf-preflight-inventory-test.sh && bash scripts/cf-preflight-inventory-test.sh` |
| c2 | Add the redacted decision record produced by one operator run against the live zone | `docs/evidence/rl412-ch004-cloudflare-preflight.md` | `grep -Eq '^decision: (create-fresh\|import-and-preserve\|blocked)$' docs/evidence/rl412-ch004-cloudflare-preflight.md && git status --porcelain --untracked-files=all \| grep -qx '?? preflight.sh'` |

The live run happens between `c1` and `c2`, against the script exactly as
committed in `c1`. Running an uncommitted script against production defeats the
review that authorized the run.

## Production Deploy Safety

- No file under `infra/` changes, so neither the `deploy-web` nor the `infra`
  reason fires per `affected.mjs:119-136`, and merging to `main` triggers no
  staging plan or apply.
- The new script is not named `deploy-*`, so it is not a deploy input per
  `affected.mjs:150-165`; nothing under `docs/**` is matched by the docs lint
  reason. The seam's diff routes to no CI reason. The reviewer confirms this by
  reading the changed-file list against those two ranges.
- No `terraform apply` and no Terraform state mutation occurs. No Terraform
  plan file is produced, so Locked Decision 6's digest-bound procedure is not
  invoked.
- Staging is explicit-path only: `git add scripts/cf-preflight-inventory.sh ...`
  and `git add docs/evidence/...`. `git add -A`, `git add .`, and `git add -f`
  are forbidden in this seam — the first two would stage the untracked root
  `preflight.sh`, and the third would defeat `.gitignore:7` and commit raw
  captures.
- Nothing is pushed or published before the Tier 3 report gate.

## Test Plan

Verification is scoped to what the smallest meaningful loop can cover per
**Verification Policy**: this repo runs no shellcheck in CI and has no
markdownlint or prettier config applying to `docs/**`, so all checks below are
local and operator-run.

Self-test cases in `scripts/cf-preflight-inventory-test.sh`, by fixture and
expected outcome:

| Fixture | Expected |
| --- | --- |
| Ruleset list 200 with no `http_config_settings` zone ruleset; entrypoint 404 | exit 0, `PASS`, summary `decision: create-fresh`, `entrypoint_ruleset_present: false` |
| Ruleset list 200 containing an `http_config_settings` zone ruleset; entrypoint 200 with rules | exit 0, `PASS`, `decision: import-and-preserve`, `entrypoint_ruleset_id` populated |
| Ruleset list non-200; entrypoint 404 | exit 1, `FAIL`, no `PASS` line, `decision: blocked` |
| Ruleset list 200 listing the ruleset; entrypoint 404 (reads disagree) | exit 1, `FAIL`, `decision: blocked` |
| Page rules `active` empty, `disabled` containing a rule with an SSL action | `page_rule_ssl_hazard: true` in the summary |
| `GET /user/tokens/{token_id}` returns 403 | exit 0, `NOTE:` line, `token_write_permission: write-unprovable` |
| `GET /user/tokens/{token_id}` returns 200 listing a `Config Settings Write` group | `token_write_permission: write-confirmed` |
| Token verify returns `success: false` | exit 1 at step 1, no later step attempted |
| Blank/whitespace-only token on stdin | exit 1 with `FAIL`, token value never printed |

Argv and content assertions, run by the same self-test against the recorded
fake-curl argv and the script source:

- Every recorded curl invocation has `-q` as its first argument.
- No recorded invocation contains `-X`, `--request`, `-d`, `--data`, `-T`, or
  `-L`.
- The script source contains no occurrence of `purge_cache`.
- No fixture token value appears anywhere in captured stdout or stderr.

Commands:

```
shellcheck scripts/cf-preflight-inventory.sh scripts/cf-preflight-inventory-test.sh
bash scripts/cf-preflight-inventory-test.sh
git status --porcelain --untracked-files=all   # preflight.sh must still be listed as untracked
git diff --cached --check
```

Slow-path verification: not recommended and not applicable. There is no
end-to-end harness that can exercise this seam without touching the production
zone, and touching it more than once is the thing to minimize.

The single live run is evidence capture, not a test. It is performed once, by
the operator, after the Tier 3 plan approval, against the `c1` commit.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|----------------------|----------------|--------|
| A curl call picks up `~/.curlrc` and the injected config turns a read into a write or redirect | Unreviewed mutation against the production zone; outage-level | Agent must check instructions | Addressed — `-q` first on every call (D3), asserted by the self-test |
| Entrypoint 404 caused by authorization is read as "no ruleset exists" | Seam 0005 creates a fresh entry-point ruleset over an existing one; a zone holds at most one per phase, so the existing rules are clobbered | Agent must confirm with user | Addressed — corroborating list read required, disagreement is `blocked` (D4) |
| Page rules read once, missing the other status | Rollback baseline is incomplete; a disabled page rule with an SSL action silently overrides the new configuration rule when re-enabled | Agent may decide | Addressed — two reads, union captured (D5) |
| Write permission cannot be proven without mutating | Seam 0005 plans an apply that fails at write time | Agent must confirm with user | Addressed — `write-unprovable` is a pre-authorized outcome that binds 0005 to a fail-closed apply-time abort (D6) |
| The tested token is not the token the deploy uses | A `write-confirmed` result is misleading and 0005 relies on it | Agent must confirm with user | Addressed — `token_id` recorded, provenance stated as unverified, 0005 must re-establish permission (D8) |
| Token value reaches argv, a log, or a committed file | Production credential disclosure | Agent must check instructions | Addressed — stdin intake, no echo, redaction rules (D7, D8) |
| Raw captures with origin addresses get committed | Origin infrastructure disclosed in a public-ish repo | Agent may decide | Addressed — captures under `.seams/` per `.gitignore:7`, `git add -f` forbidden (D7) |
| `git add -A` stages the untracked root `preflight.sh` | Scope excess; a reviewer detects it immediately | Agent may decide | Addressed — explicit-path staging only, asserted in `c2` verification |
| An `infra/**` file is touched | `deploy-web` reason fires on merge to `main` and triggers a staging plan + apply | Agent must confirm with user | Addressed — `infra/**` is out of the changed-file set; reviewer checks against `affected.mjs:119-136` |
| The zone-settings or DNS-list path the implementer resolves is not a GET | Mutation against the zone | Agent must ask user what to do | Addressed — D9 pins GET-only and makes any non-GET resolution a stop-and-ask |
| Runbook drift found during inventory is fixed in place | Scope excess into CH-007 | Agent may decide | Addressed — drift is recorded in the evidence file only |
| The operator run resolves to `blocked` | OQ-1 stays open and seam 0005 cannot start | Agent must confirm with user | Addressed — `blocked` is a legal recorded outcome; the record names the missing evidence, and the seam completes without locking a decision |

## Dependencies

- Seam 0003 committed (`depends_on`).
- Tier 3 `/discuss` human plan approval recorded before the operator run, since
  that run is the authorized production access.
- An operator with `PROD_CLOUDFLARE_API_TOKEN` available out of band. The AWS
  copy at `relayhq-prod/cloudflare-api-token` is not a guaranteed substitute —
  it was created as a single-space placeholder and its synchronization is
  unrecorded.
- Local `curl` 8.7.1, `jq`, and `shellcheck`.
