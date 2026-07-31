---
artifact: seam_plan
issue: RL-412
seam_id: "0004"
title: "CH-004 preflight decision gate: zone inventory, ruleset decision, token capability check"
tier: 3
tier_rationale: "Tier 3 per **Approval Tiers**: the seam handles the prod Cloudflare token against the live zone, the secrets-domain flag prod-cloudflare-token-secret-handling floors routing at Tier 3, and Locked Decision 7 defaults RL-412 to Tier 3."
commit_slots: 2
checklist_ids: ["CH-004"]
branch: "rl-412/0004-ch-004-preflight-decision-gate"
pr_strategy: "independent seam PRs to main"
seam_pr_shape: independent_pr
merge_strategy: "Independent to main — branch from origin/main, PR targets main"
plan_doc: docs/plans/2026-07-24-origin-https-hardening.md
description: "Seam 0005 cannot choose its strict-mode Terraform mechanics until OQ-1 is answered and the token's write grant is tested; this seam exists to close that gate with a read-only, evidence-bound procedure whose every possible outcome is pre-authorized, so no live result forces a re-plan."
summary: "Capture the relayhq.io rollback baseline (proxied records, SSL mode, page rules, http_config_settings entry-point ruleset), decide create-fresh vs import-and-preserve on that evidence, and non-mutatingly test PROD_CLOUDFLARE_API_TOKEN for Config Settings Write."
key_points:
  - "Every zone interaction is a GET issued by one audited script: curl -q first-argument always, token never in argv, fail-closed on any unexpected status."
  - "All OQ-1 branches (exists / absent / indeterminate) and all four token-test outcomes are pre-authorized decision branches with pinned gate effects on seam 0005."
  - "Verification is offline (shim self-test + shellcheck); the live run is operator-executed only after the Tier 3 human plan approval."
depends_on: ["0003"]
expected_files:
  - scripts/rl412-preflight-inventory.sh
  - scripts/rl412-preflight-inventory-test.sh
  - docs/runbooks/rl412-ch004-preflight-decision.md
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

# Seam Plan: 0004 - CH-004 preflight decision gate

Front matter above is the skim index; sections below are the reviewable body.

## Human Summary

This seam completes the go/no-go homework for turning on strict SSL for relay's origin: it takes a read-only snapshot of everything on the relayhq.io Cloudflare zone that the later change could disturb, uses that snapshot to lock the choice between creating a fresh configuration ruleset and importing an existing one, and tests whether the production API token actually has the permission the later change needs. It runs now because seam 0005 is forbidden by OQ-1 and Locked Decision 5 from choosing its Terraform mechanics until this gate is complete. Nothing user-visible changes; the zone is untouched and the output is a committed decision record plus operator tooling.

Tier 3 detail: the risky action is an operator-run inspection of the live production zone authenticated with the production Cloudflare token, carried by `scripts/rl412-preflight-inventory.sh` in Proposed Code Changes. Blast radius: zero Cloudflare objects change — the procedure is GET-only by construction and self-tests that property offline; the only writes are two commits of docs and scripts, and the untracked root `preflight.sh`, all `infra/*.tf`, and all token rotation remain untouched.

## Discovery Summary

- The entry-point read `GET /zones/{zone_id}/rulesets/phases/{phase}/entrypoint` returns 404 both for a missing entrypoint ruleset and for some authorization failures, so a bare 404 cannot prove absence.
- `GET /zones/{zone_id}/pagerules` defaults its `status` filter to a single value, so one unfiltered call silently omits either `active` or `disabled` rules; legacy page rules carry SSL actions and take precedence over configuration rules, so a missed rule is a live hazard for seam 0005.
- `GET /user/tokens/{token_id}` and `GET /user/tokens/permission_groups` are tagged `API Tokens Read`, a user-scoped permission a zone-scoped token does not carry; only `GET /user/tokens/verify` is guaranteed callable with the token under test.
- GitHub environment secrets cannot be read back through any API; the only retrievable copy of the prod token is the AWS Secrets Manager entry `relayhq-prod/cloudflare-api-token`, which was created as a single-space placeholder with no record of later synchronization. `aws sts get-caller-identity` on this checkout is the prod admin, so retrieval is possible here.
- Two local hazards shape the procedure: `curl` reads `~/.curlrc` (which can inject methods and bodies) unless `-q` is the first option, and `scripts/prod-db-dump.sh` documents that argv is world-readable via `ps`, which forbids passing the token on a command line.
- Repo hygiene: an untracked root `preflight.sh` would be staged by `git add -A`; `.gitignore:7` ignores `.seams/`, making it the right home for uncommitted raw evidence.
- CI routing: `scripts/affected.mjs:119-136` triggers deploys only for `infra/`; `scripts/affected.mjs:150-165` matches nothing under `docs/**` and only `scripts/deploy-*.sh` under `scripts/`; no job references `*-test.sh`. This seam's diff therefore triggers no CI deploy or lint.
- The runbook `docs/runbooks/cloudflare.md` already publishes the zone ID, account ID, and all five DNS record IDs, which fixes the redaction floor: those identifiers are committable, the token value never is.

## Seam Boundary

- **Smallest slice now**: two commits — c1 adds the GET-only inventory script, its offline shim self-test, and the decision-record skeleton; c2 fills the decision record from the single operator-run live inventory. Every zone interaction in between is a read; the one token test is the non-mutating ladder pinned in Design Decision 2.
- **Checklist coverage**: CH-004, partial — the preflight decision gate only.
- **Explicit non-scope**: the `cloudflare_ruleset` / strict-mode Terraform, its tfvars gate, and the prod apply (seam 0005); any `terraform apply`, plan-file gate, or Locked Decision 6 digest procedure; importing the entry-point ruleset into state; any zone-wide SSL change (permanently forbidden by Locked Decision 5); `downloads.relayhq.io` strict-validity; CH-005/CH-006/CH-007 beyond this baseline; the untracked root `preflight.sh` (not staged, modified, or deleted); rotating, re-scoping, or creating any Cloudflare token.
- **Why this is not smaller**: the decision record is meaningless without the run that produces it, and the run is unreviewable without the pinned procedure; splitting them across seams would leave OQ-1 open across a seam boundary while seam 0005 stays blocked. The two-slot split already separates the reviewable tooling from the live-run evidence.

## Tier Rationale and Gates

- **Tier evidence**: Tier 3. Locked Decision 7 defaults RL-412 to Tier 3; the Tier 2 argument requires the seam to "verifiably change no live behavior", and this seam cannot meet the *verifiably* bar: its read-only discipline is enforced by procedure and self-test, not by any credential restriction (risk flag `read-only-discipline-enforced-by-procedure-not-by-tooling`), and the run authenticates to the live prod zone with the prod token. The scope's own tier reasoning states the secrets-domain flag `prod-cloudflare-token-secret-handling` floors Tier 3 routing regardless of the declared tier, so declaring Tier 2 would buy nothing while understating the human gate. The gate output also binds Tier 3 seam 0005 (flag `decision-gate-output-binds-a-later-tier-3-seam`).
- **Gate impact**: reviewer approval plus a `/discuss` human plan approval before implementation, covering both declared slots; report-reviewer approval plus a `/discuss` human approval before the final commit c2 and any publication. The operator live run occurs only after the human plan approval.
- **Risk alignment**: every row in Identified Risks is either a prod-token-handling or accidental-mutation scenario; the tier is high for one coherent reason, not for bundled concerns, so no split is indicated.

## Design Decisions

### 1. Final tier: 3, not the provisional 2

- **Options considered**: keep the scope's provisional Tier 2; declare Tier 3.
- **Approach chosen**: Tier 3.
- **Rationale**: given in Tier Rationale and Gates; the deciding facts are the secrets-domain routing floor and the failure of the Locked Decision 7 "verifiably changes no live behavior" test.

### 2. Token capability test: introspection ladder with fail-closed outcomes

- **Options considered**: (a) `terraform plan` with the full prod variable set; (b) a deliberately-invalid write probe against a `Config Settings Write` endpoint; (c) a read-only ladder — `GET /user/tokens/verify`, then `GET /user/tokens/{token_id}` + `GET /user/tokens/permission_groups` if the token permits, else fail-closed.
- **Approach chosen**: (c).
- **Rationale**: both seam-0005 branches need `Config Settings Write` — create-fresh uses `POST /zones/{zone_id}/rulesets` and import-and-preserve must subsequently manage the ruleset via `PUT .../phases/{phase}/entrypoint` — so Write is the test target regardless of the OQ-1 outcome. Option (a) loses because `terraform plan` exercises only provider reads: a successful plan cannot distinguish a Read-only token from a Read+Write token, so it produces zero evidence about Write while creating a plan file Locked Decision 6 classifies as a sensitive artifact that must not be committed or pasted. Option (b) loses because the boundary requires the test to be non-mutating by construction: the pack shows Cloudflare's status mapping is unreliable (the entrypoint read returns 404 for some authorization failures), so a 4XX from an invalid write could not be attributed to authorization versus validation, and an accidentally-valid body would be an outage-level mutation. Option (c) is GET-only, and its known limitation — `API Tokens Read` is user-scoped, so a zone-scoped token cannot introspect itself — is converted from a re-plan risk into a pre-authorized outcome (`UNRESOLVED-BY-READ`, below).

Pinned ladder and outcome contract (all calls authenticated with the AWS-copy token value):

1. `GET /user/tokens/verify` — must return `.success == true` and `.result.status == "active"`; record `.result.id` as `TOKEN_ID`. Failure, or a retrieved secret value equal to the single-space placeholder, ⇒ outcome **TOKEN-COPY-INVALID**: the AWS copy was never synchronized; the entire live run is blocked; gate output directs the operator to synchronize per the runbook's "Token rotation" section (out-of-band, per non-scope) and re-run.
2. `GET /user/tokens/{TOKEN_ID}` with the same token. On success, resolve `.result.policies` permission-group ids against `GET /user/tokens/permission_groups`: an allow-effect policy containing the `Config Settings Write` group with a resource covering zone `8b31c6f0d9a24e7f5c08b2ad61e97f43` ⇒ **CONFIRMED-HAS**; otherwise ⇒ **CONFIRMED-LACKS**. An authorization failure ⇒ **UNRESOLVED-BY-READ**.
3. Successful zone-ruleset reads earlier in the same run (Proposed Code Changes) independently prove the token holds `Config Settings Read`, and are recorded as such.

Gate effects, pre-authorized: **CONFIRMED-HAS** ⇒ seam 0005 unblocked on the token axis. **CONFIRMED-LACKS** ⇒ decision record states the token lacks `Config Settings Write`; operator token action is out-of-band per non-scope; seam 0005 blocked until an operator records it done. **UNRESOLVED-BY-READ** ⇒ treated as not confirmed, fail-closed; decision record states that no in-scope non-mutating test can resolve the effective grant and directs the operator to confirm the token's scope in the Cloudflare dashboard before seam 0005's apply. **TOKEN-COPY-INVALID** ⇒ as in step 1. No outcome forces a re-plan.

Identity caveat, pinned: even **CONFIRMED-HAS** binds only the AWS Secrets Manager copy. GitHub environment secrets cannot be read back, so equality of the AWS copy and the `PROD_CLOUDFLARE_API_TOKEN` environment secret Terraform actually uses is unprovable here. The decision record must carry `TOKEN_ID` and this caveat verbatim, and seam 0005's plan must treat the caveat as an input.

### 3. OQ-1 answer procedure: entrypoint read with mandatory list-read disambiguation

- **Options considered**: trust the entrypoint read alone; entrypoint read corroborated by the zone rulesets list read.
- **Approach chosen**: corroborated read; absence is only ever concluded from two agreeing calls.
- **Rationale**: the entrypoint read's 404 is ambiguous between "no entrypoint ruleset" and "authorization failure", and locking create-fresh on an authorization 404 would lead seam 0005 to create a ruleset against a zone that already has one — the exact `single-entry-point-ruleset-clobber-risk-downstream` flag. The rulesets list read is a `Config Settings Read` operation like the entrypoint read, so its success proves read authorization in the same run.

Pinned decision branches:

- **Branch A — exists**: entrypoint read returns 200 with the `http_config_settings` ruleset ⇒ `Decision: import-and-preserve`. The record must capture the ruleset id, `kind`, `name`, `phase`, and the complete `rules` list (every rule's id, `action`, `expression`, `action_parameters`), because Terraform manages every rule of a ruleset it declares and deletes any rule omitted from configuration on apply; the captured list is seam 0005's clobber-prevention baseline. The record cites the import syntax `terraform import cloudflare_ruleset.example 'zones/<zone_id>/<ruleset_id>'` for 0005; performing the import is state mutation and stays in 0005.
- **Branch B — absent**: entrypoint read returns 404 AND the rulesets list read succeeds in the same run AND shows no ruleset with phase `http_config_settings` ⇒ `Decision: create-fresh`. A zone holds at most one entry-point ruleset per phase, so these two agreeing reads are conclusive.
- **Branch C — indeterminate**: any other combination (entrypoint 404 with list-read failure, non-200/404 status, disagreement between the two reads) ⇒ `Decision: blocked — <reason>`; no create-vs-import decision is locked, honoring OQ-1's "no decision until this inventory is complete".

### 4. Procedure shape: audited script plus offline shim test, not inline runbook commands

- **Options considered**: commands inline in the decision-record doc; a seam-owned script with an offline self-test.
- **Approach chosen**: `scripts/rl412-preflight-inventory.sh` plus `scripts/rl412-preflight-inventory-test.sh`.
- **Rationale**: the top risk flag is `read-only-discipline-enforced-by-procedure-not-by-tooling`; a script converts the two lethal local hazards — curlrc method injection and token-in-argv exposure — from per-command operator discipline into properties assertable by an offline test, using the exact shim pattern `scripts/kill-ports-test.sh` already establishes (fake executables in a `fake_bin` dir prepended to `PATH`, exit-code and output assertions, no live dependency). Inline commands lose because no test can assert their invariants and each transcription re-opens the injection surface. CI cost is nil: `scripts/` paths other than `scripts/deploy-*.sh` appear nowhere in `affected.mjs` and no job references `*-test.sh`. The script is named to avoid any association with the out-of-scope untracked root `preflight.sh`.

### 5. Evidence split and redaction rules

- **Options considered**: commit raw API responses; commit nothing and keep everything local; split committed-summary / local-raw.
- **Approach chosen**: split, with a pinned redaction table and digest binding.
- **Rationale**: the gate output must be durable in-repo to bind seam 0005, but raw responses contain origin addresses the runbook does not publish, and `.seams/` is already ignored at `.gitignore:7`, giving raw evidence a home that cannot leak via normal staging.

Pinned rules:

- **Committable** (already published in `docs/runbooks/cloudflare.md` or config-not-secret): zone ID, account ID, DNS record IDs, record names, types, and proxied flags; the zone SSL mode value; ruleset id/kind/name/phase and full rules content; page-rule ids, statuses, targets, and actions; `TOKEN_ID` and token status.
- **Local-only**, under `.seams/RL-412/evidence/<UTC-run-stamp>/`: complete raw JSON responses, including DNS record content values (origin addresses). Never staged; `git add -f` against the `.seams/` ignore is forbidden.
- **Never anywhere**: the token value, any `Authorization` header, any command line containing credentials, any Terraform plan file (Locked Decision 6).
- **Digest binding**: the script prints the SHA-256 of every stored evidence file; the decision record lists each filename with its digest, making the uncommitted bundle tamper-evident and referencable.

### 6. Decision-record location: new runbook file

- **Options considered**: append to `docs/runbooks/cloudflare.md`; a file under ignored `.seams/`; a new `docs/runbooks/rl412-ch004-preflight-decision.md`.
- **Approach chosen**: the new file.
- **Rationale**: `.seams/` is ignored so nothing there is durable in-repo; appending to `cloudflare.md` entangles a one-shot decision record with a living runbook; `docs/**` is matched by nothing in `affected.mjs` and carries no lint config, so a new docs file is CI-inert and reviewable in isolation.

## Proposed Code Changes

### `scripts/rl412-preflight-inventory.sh` (new) — CH-004

Operator-run, GET-only inventory and token-test script. Pinned contract; body is the implementer's:

- House style per `scripts/prod-db-dump.sh`: docstring header, `set -euo pipefail`, usage block.
- Token read from stdin, never argv (`prod-db-dump.sh`: "argv is world-readable via ps"); written to a mode-0600 header temp file consumed via curl's header-from-file form and removed by an exit trap.
- Every curl invocation is exactly `curl -q --fail-with-body -sS ...` with `-q` as the first argument (curlrc injection defense); the flags `-X`, `-d`, and `--data` appear nowhere in the file; every request is a GET.
- Every response asserted with `jq -e '.success == true'` (pattern per the CH-002 probe style), except the entrypoint read, which captures the HTTP status separately: 200 and 404 are the two legal outcomes and any other status is a FAIL — `--fail-with-body` alone would abort under `set -e` on the legitimate 404 branch.
- Call set, in order: (1) zone DNS-record list read — assert all five documented record IDs from the runbook are present and capture each record's proxied flag; the pack does not name this endpoint's path, so the implementer sources it from current Cloudflare API docs under the hard invariant that it is a GET; (2) zone SSL setting read — same sourcing rule, same GET invariant; records the current mode verbatim as the Locked Decision 5 baseline; (3) page rules, exactly twice: `GET /zones/{zone_id}/pagerules?status=active` and `?status=disabled` — a single unfiltered call returns only one status; (4) entrypoint read `GET /zones/{zone_id}/rulesets/phases/http_config_settings/entrypoint`; (5) zone rulesets list read (a `Config Settings Read` operation) — always run, both for Branch B disambiguation and as the read-grant proof; (6) the token ladder of Design Decision 2.
- Outputs: raw JSON per call into `.seams/RL-412/evidence/<UTC-run-stamp>/`, a per-check `PASS`/`FAIL` line, per-file SHA-256 digests, the computed branch (A/B/C), and the token outcome; nonzero exit on any FAIL. Zone ID `8b31c6f0d9a24e7f5c08b2ad61e97f43` is baked in as a constant, matching the runbook.
- The script never invokes `terraform`.

### `scripts/rl412-preflight-inventory-test.sh` (new) — CH-004

Offline self-test on the `scripts/kill-ports-test.sh` shim pattern: temp dir, fake `curl`/`jq` in a `fake_bin` prepended to `PATH`, no live dependency. Assertion targets are pinned in Test Plan.

### `docs/runbooks/rl412-ch004-preflight-decision.md` (new) — CH-004

c1 commits the skeleton; c2 commits the populated record. Pinned sections: run metadata (UTC timestamp, operator, evidence filenames + SHA-256 digests); proxied-record baseline table (name, type, id, proxied flag — content values redacted per Design Decision 5); SSL mode baseline; page-rule surface for both statuses, with any page rule carrying an SSL action explicitly flagged as a precedence hazard for seam 0005 (page rules override configuration rules); entry-point ruleset finding with the Branch A rules table when it exists; token capability outcome (one of the four named outcomes) with `TOKEN_ID` and the identity caveat verbatim; a single machine-checkable line `Decision: create-fresh`, `Decision: import-and-preserve`, or `Decision: blocked — <reason>`; a "Binding effect on seam 0005" section restating the chosen branch's obligations, the `downloads.relayhq.io` hazard (proxied desktop-updater host that the hostname-scoped rule must not cover, per master plan Out of Scope), and any flagged page-rule hazards.

### Commit hygiene (both slots)

Staging is by explicit path only — `git add scripts/rl412-preflight-inventory.sh scripts/rl412-preflight-inventory-test.sh docs/runbooks/rl412-ch004-preflight-decision.md`; `git add -A`, `git add .`, and `git add -f` are forbidden. This keeps the untracked root `preflight.sh` and the ignored `.seams/` evidence out of the seam.

## Planned Commits

| Slot | Scope | Files | Verification |
| --- | --- | --- | --- |
| c1 | GET-only inventory script, offline shim self-test, decision-record skeleton | `scripts/rl412-preflight-inventory.sh`, `scripts/rl412-preflight-inventory-test.sh`, `docs/runbooks/rl412-ch004-preflight-decision.md` | bash scripts/rl412-preflight-inventory-test.sh && shellcheck scripts/rl412-preflight-inventory.sh scripts/rl412-preflight-inventory-test.sh |
| c2 | Decision record populated from the operator-run live inventory | `docs/runbooks/rl412-ch004-preflight-decision.md` | grep -E '^Decision: (create-fresh\|import-and-preserve\|blocked)' docs/runbooks/rl412-ch004-preflight-decision.md && ! grep -riE 'authorization:\|bearer ' docs/runbooks/rl412-ch004-preflight-decision.md |

## Production Deploy Safety

The diff is `docs/**` plus two non-deploy `scripts/` files: `scripts/affected.mjs:119-136` routes only `infra/` into the deploy reasons, `scripts/affected.mjs:150-165` matches neither `docs/**` nor any `scripts/` path other than `scripts/deploy-*.sh`, and no job references `*-test.sh` — merging to `main` triggers no plan, apply, or deploy. No `infra/*.tf` file changes. The live inventory run happens outside CI, operator-executed after the Tier 3 human plan approval, and is GET-only per the script contract; no strict SSL mode reaches the zone in any form.

## Test Plan

- `scripts/rl412-preflight-inventory-test.sh` — offline shim test; expected outcomes:
  - every fake-`curl` invocation received `-q` as its first argument;
  - no fake-`curl` argv contains `Authorization`, `Bearer`, or the test token value (stdin/header-file path holds);
  - no invocation contains `-X`, `-d`, or `--data`;
  - both page-rule calls occur, once with `status=active` and once with `status=disabled`;
  - shimmed entrypoint 404 routes to Branch B/C disambiguation and any other non-200 status yields FAIL and nonzero exit;
  - shimmed rulesets-list failure after an entrypoint 404 yields Branch C, not Branch B;
  - a single-space token on stdin yields **TOKEN-COPY-INVALID** and nonzero exit before any zone call;
  - any failed check produces nonzero exit and no `Decision:` output.
- `shellcheck` on both scripts (local tooling; CI runs no shellcheck).
- Slot verification commands as pinned in Planned Commits; c2's grep pair asserts a decision line exists and no credential material was committed.
- Slow-path: the live operator run itself is the seam's real verification and is mandatory — it executes after human plan approval, and its evidence digests are bound into c2.

## Identified Risks

| Scenario | Consequence if wrong | Decision level | Status |
|----------|---------------------|---------------|--------|
| `~/.curlrc` injects a method/body into an inventory call | Outage-level mutation of the prod zone | Agent may decide | Addressed — `-q` first-argument invariant, shim-asserted |
| Token value leaks via argv, history, evidence, or the committed record | Prod credential exposure | Agent may decide | Addressed — stdin + 0600 header file + redaction rules + shim and c2 grep assertions |
| Entrypoint 404 caused by auth failure read as absence | 0005 creates a ruleset and clobbers the existing single entry-point | Agent may decide | Addressed — Branch B requires an agreeing rulesets-list read; disagreement ⇒ Branch C blocked |
| Single-status default hides page rules from the inventory | A hidden SSL-action page rule silently overrides 0005's configuration rule | Agent may decide | Addressed — dual `status=active`/`status=disabled` reads pinned and shim-asserted |
| AWS token copy is not the GitHub environment secret CI uses | Gate confirms capability of the wrong credential | Agent must confirm with user | Addressed — identity caveat + `TOKEN_ID` pinned into the decision record and into 0005's inputs; surfaced at the Tier 3 gate |
| AWS copy is still the single-space placeholder | Test result would be meaningless | Agent may decide | Addressed — **TOKEN-COPY-INVALID** pre-authorized branch, fail-closed before any zone call |
| `git add -A` stages the untracked root `preflight.sh` | Non-scope file enters the seam; reviewer flags scope excess | Agent may decide | Addressed — explicit-path staging pinned; `-A`/`.`/`-f` forbidden |
| Branch A captures the ruleset's rules incompletely | 0005's import config omits a rule and apply deletes it | Agent may decide | Addressed — full `rules` list is a mandatory record section; Terraform deletes omitted rules is the cited reason |
| Write grant remains unprovable by read (`UNRESOLVED-BY-READ`) | 0005's apply could fail at first write | Agent must confirm with user | Addressed — fail-closed outcome with pinned out-of-band operator confirmation step before 0005's apply |

## Dependencies

- Seam `0003` committed (`depends_on`).
- Operator checkout holds prod AWS credentials (`aws sts get-caller-identity` returns `arn:aws:iam::731408225964:user/admin`) to retrieve `relayhq-prod/cloudflare-api-token`; retrieval must pipe directly into the script's stdin without echoing the value.
- Tier 3 human plan approval recorded before the live run begins.
