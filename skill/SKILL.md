---
name: seams
description: >-
  Set up and launch a SEAMS session (Supervised Engineering via Adversarial Model Steps) for a piece of work. With no input, inspects the current worktree/branch for a clear recently-added plan/PRD and uses it; if none is found, provisions SEAMS so its source-plan phase creates and adversarially reviews the plan first. Then bootstraps `.seams/` via `~/projects/seams/bin/seams.sh setup`, optionally pre-warms the cold cargo/pnpm build, and hands off to the user to run `./seams run` in a new tab. The database step offers three tiers: share the dev DB, a worktree-specific clone, or a worktree DB restored from a local dump. Also supports `/seams cleanup` to tear down an existing session (stop its runtime processes, remove `.seams/` and root symlinks). Use when the user types "/seams" or "/seams cleanup", or says "set up seams", "run seams on this", "start a seams session", "clean up seams", or wants to ship an issue/plan as adversarially-reviewed seams.
---

# seams — provision a SEAMS session in a worktree

SEAMS ships a GitHub issue/plan as a sequence of the smallest reviewable commits, each
planned → adversarially reviewed → implemented → verified → reported → re-reviewed → committed
by a team of role-specialised dispatch agents (Claude + Codex). This skill does the **setup** so
the user can launch the session against a **ready-to-go worktree** — one built from the
first-class `seams` command plus the provided setup command (`~/projects/seams/bin/seams.sh setup`) and the repo's `scripts/*.sh`. The default is a
**zero-input setup**: infer the work from the current branch/worktree when possible, reuse a clear
plan/PRD already added on this branch, and otherwise intentionally leave `seams.plan` unset so
`./seams run` starts with the source-plan + adversarial review phase. Ask only when ambiguity changes
what you would set up.

**You do the setup. The user runs `./seams run`.** Never launch `./seams run` yourself — it is an
interactive, terminal-owning coordinator loop and must run in the user's own new tab (like a dev
server). Your job ends at "setup complete; here's the command to run."

**Minimize questions.** `/seams` with no arguments should usually proceed without an up-front
interview. Infer and use safe defaults from the current checkout, branch, recent branch diff, existing
worktrees, and local dumps. Ask the user only when there are multiple credible choices or a risky
resource decision (notably database isolation) needs confirmation. If an AskUserQuestion tool exists,
use it for those decisions with a clear recommendation.

Tailored for the **ai-barometer** repo (it has `scripts/worktree-dev.sh`, `docs/seams_config/`,
`scripts/cargo-agent.sh`, `scripts/restore-db-dump.sh`) but degrades gracefully elsewhere — detect
those files and fall back.

---

## Invocation modes

This skill takes an optional argument:

- **no argument**, or an issue/plan reference → **setup mode**: provision a session (Steps 0–5).
- **`cleanup`** (the user typed `/seams cleanup`) → **cleanup mode**: tear down the `.seams/`
  scaffolding in the current checkout and remove its root symlinks. Skip Steps 0–5 and follow the
  **Cleanup mode** section near the bottom.

---

## Step 0 — Preflight

1. Confirm the seams template exists: `~/projects/seams/bin/seams.sh` and `~/projects/seams/template/`.
   If missing, tell the user and stop.
2. Required CLIs (the broker + agents): `dispatch`, `claude`, `codex`. Check with
   `command -v dispatch claude codex`. If any is missing, report which and stop — `seams.sh`
   cannot run without them.
3. E2E-only CLIs (note if missing, don't block): `ultraman`, `bugatti`, `psql`, `watchexec`,
   `temporal`, `rustfs`. SEAMS verification can run bugatti E2E; without these, only unit/integration
   verification will work.
4. Confirm you're inside the target git repo (`git rev-parse --show-toplevel`).

Resolve and remember these for later:
```bash
ROOT="$(git rev-parse --show-toplevel)"
# main checkout root = parent of the shared git common dir
MAIN="$(cd "$(git rev-parse --git-common-dir)/.." && pwd -P)"
# in a *linked worktree*, git-dir != git-common-dir
IS_WORKTREE=$([ "$(git rev-parse --git-dir)" != "$(git rev-parse --git-common-dir)" ] && echo 1 || echo 0)
```

---

## Step 1 — Gather the work (ticket + plan/PRD)

Settle these first — they name the branch/worktree and let you match an existing worktree in Step 2.
For `/seams` with no input, **inspect first and ask last**.

### 1A. Inspect the current branch/worktree

Collect evidence before asking:
```bash
BRANCH="$(git branch --show-current)"
git status --short
BASE="$(git merge-base HEAD origin/main 2>/dev/null || git merge-base HEAD main 2>/dev/null || true)"
[ -n "$BASE" ] && git diff --name-status "$BASE"...HEAD -- 'docs/**' '*plan*' '*prd*'
find docs -maxdepth 4 -type f \( -iname '*plan*.md' -o -iname '*prd*.md' \) 2>/dev/null | sort
```
Also inspect existing SEAMS state if present:
```bash
[ -f .seams/seams.toml ] && yq -p toml . .seams/seams.toml
[ -x .seams/reconstruct-state.sh ] && bash .seams/reconstruct-state.sh
```

### 1B. Choose `plan`

- If `.seams/seams.toml` already names a valid `seams.plan`, reuse it.
- Else, if the user supplied an argument that is a repo-relative file path, use it after verifying it
  exists.
- Else, look for a **clear branch-added or branch-modified plan/PRD**. Prefer files added/modified on
  this branch under `docs/plans/`, `docs/prds/`, `docs/`, or filenames containing `plan`/`prd`.
  A plan/PRD is "clear" when exactly one candidate is strongly tied to the branch/work (branch slug,
  issue number, PRD/plan title, or only candidate added since `origin/main`). Use the repo-relative
  path.
- If multiple credible candidates exist, ask which one to use.
- If no clear plan/PRD exists, **do not block for one**. Leave `seams.plan` unset/empty; this is the
  intended signal for `./seams.sh` to enter `needs_source_plan`, where the coordinator runs
  `source_planner` and `source_plan_reviewer` to create and adversarially review a PRD-grade source
  plan before carving seams.

Never invent a `seams.plan` path and never point at a missing file just to skip source planning.

### 1C. Choose `issue`

Accept `582`, `#582`, `GH-582`, or a `github.com/.../issues|pull/582` URL; normalize to `GH-582`.
If there is no ticket, use a short non-numeric slug key (e.g. `skills-scatterplot`). Choose without
asking when the branch or plan makes it obvious:

1. Existing `.seams/seams.toml` `seams.issue`.
2. Explicit issue/PR argument.
3. Issue number in branch name, plan filename, plan title, or plan front matter.
4. A concise slug from the branch name (strip common prefixes like `feat/`, `fix/`, `chore/`,
   `wt/`; keep lowercase letters/numbers/dashes).

Only list/search GitHub issues (`gh issue list --limit 15`, or `gh issue list --search "<keywords>" --state all`)
when local evidence is insufficient. Warn if the key matches the issue of an **active** session (main
or another worktree) — `cell_id` and the monitor port derive from it, so concurrent sessions must use
distinct keys.

### 1D. Choose `branch_prefix`

Default from the issue key or branch:

- numeric `GH-582` → `feat/gh582-`
- slug key `skills-scatterplot` → `feat/skills-scatterplot-`
- existing work branch `feat/skills-usage-scatterplot` → `feat/skills-usage-scatterplot-`

Ask only if the inferred prefix would conflict with the user's branch naming or an existing active
session.

Hold these values for Step 4 (they become `.seams/seams.toml`; include `plan` only when a real
plan/PRD file exists). If the user supplied free-form instructions with `/seams` (for example
"/seams focus the plan on Pi adapter support"), preserve them as `instructions` so the source-plan
phase receives them.

---

## Step 2 — Ensure a worktree

SEAMS creates many small branches/PRs and runs destructive E2E; keep it off the main checkout.

**First, check whether the work already lives in a worktree.** This skill may be invoked from a
different folder/branch/worktree than the one that holds the plan — so don't assume `cwd` is where
the work is. Enumerate every worktree and look for one that already owns this work *before* creating
anything:
```bash
git worktree list                          # all worktrees + their branches
ls -d "$MAIN"/.claude/worktrees/*/ 2>/dev/null
```
Match a candidate by any of: branch name containing the issue key or plan slug; the configured
`seams.plan` doc present under that worktree; or an existing `.seams/<issue>/` there. If one matches, **reuse it**
— set `ROOT` to that worktree's absolute path and continue (switch the session in with the
**EnterWorktree** tool's `path` argument if available; otherwise just operate on its absolute paths).
Only create a new worktree when none matches.

- **If already in a linked worktree** (`IS_WORKTREE=1`) that owns the work: continue.
- **If no worktree owns the work yet** and you're in the main checkout (`IS_WORKTREE=0`): ask the
  user whether to create one. On yes, prefer the **EnterWorktree** tool (it branches off
  `origin/main` and switches the session into the worktree). If that tool isn't available, do it by
  hand:
  ```bash
  git fetch origin main
  git worktree add "$ROOT/.claude/worktrees/<name>" -b <branch> origin/main
  ```
  Then treat the new worktree as `ROOT` for the rest of this skill. Recompute `ROOT`.

Always operate on the worktree's **absolute paths** from here on; never edit the main checkout.

---

## Step 3 — Provision the database

A fresh worktree has no `.env` (it's gitignored). The seam **verifier** runs
`./scripts/cargo-agent.sh`, which sources **`.env.worktree` first, then `.env`** (and honors an
already-exported `DATABASE_URL`). So whichever file you create becomes the DB the agents test
against. bugatti E2E (in this repo's verification policy) runs a **`reset-db`** that empties whatever
DB the env points at — which is why isolation matters.

**Discover local dumps first** (so the third option below is concrete), then ask the user which DB
the session should use:
```bash
ls -lt "$MAIN"/.backups/*.dump "$MAIN"/temp/db-dumps/*.dump 2>/dev/null   # prod/db dumps, newest first
# (broaden if needed: find "$MAIN" -maxdepth 3 -iname '*.dump' -type f)
```

Ask via **AskUserQuestion** (recommend **B** by default; recommend **C** when the feature needs
realistic data to build/verify — dashboards, charts, aggregates, anything data-shaped):

- **A — Share the dev DB.** `cp "$MAIN/.env" "$ROOT/.env"` → the verifier uses `ai_barometer_dev`.
  Zero setup, fastest. ⚠️ bugatti's `reset-db` will **wipe your dev data** and collide with a running
  dev server / other worktrees. Only sane for a single session running unit/integration tests, no
  E2E, no concurrency.
- **B — New worktree-specific DB (clone of dev).** Isolated DB `ai_barometer_wt_<slug>_<hash>` +
  isolated ports, via `scripts/worktree-dev.sh`. bugatti resets the clone, never dev. The default.
- **C — New worktree-specific DB seeded from a local dump.** Same isolation as **B**, but the data
  comes from a discovered dump (real/prod data to build against) instead of a dev clone. Best when
  the work needs realistic data.

### A — Shared (or fallback when `worktree-dev.sh` is absent)
```bash
cp "$MAIN/.env" "$ROOT/.env"     # uses the shared ai_barometer_dev DB
```
If neither `$MAIN/.env` nor any base `.env` exists, tell the user to create one (see
`AGENTS.md` → Environment Setup) and stop.

### B — Worktree-specific clone (if `scripts/worktree-dev.sh` exists)
1. Sync any migrations the worktree branch is missing relative to main (the clone is a snapshot of
   the main DB; see AGENTS.md):
   ```bash
   diff <(ls "$MAIN/migrations" | sort) <(ls "$ROOT/migrations" | sort)
   # copy any files present in $MAIN/migrations but absent in $ROOT/migrations
   ```
2. `cd "$ROOT" && scripts/worktree-dev.sh prepare` (generates `.env.worktree` + `Procfile.worktree`
   + clones `ai_barometer_wt_<slug>_<hash>`; does **not** start services).
3. **If it fails with "active session(s)"** on the source DB (the user's dev server is up), the
   template clone can't proceed. Offer:
   - `scripts/worktree-dev.sh prepare --dump-copy` (pg_dump/psql clone; works with live sessions,
     slower), or
   - `scripts/worktree-dev.sh prepare --parent-db` (reuse the shared dev DB — **no isolation**; only
     if the user accepts shared-DB risk).
4. Do **not** run `worktree-dev.sh start` (that execs ultraman for long-running services). bugatti
   starts its own services during E2E; if the user wants live services for manual testing they can
   run `start` in a separate tab.

### C — Worktree-specific DB restored from a local dump
Pick a dump (newest by default; let the user choose if several), restore it into the worktree's
**computed** isolated DB, then wire `.env.worktree` at it **without cloning over it**:
```bash
DUMP="$(ls -t "$MAIN"/.backups/*.dump "$MAIN"/temp/db-dumps/*.dump 2>/dev/null | head -1)"
WT_DB="$(cd "$ROOT" && scripts/worktree-dev.sh info | sed -n 's/^DB name: *//p')"   # e.g. ai_barometer_wt_<slug>_<hash>

# Restore + migrate. Run from $ROOT so `--source migrations` matches the branch. --force skips the
# interactive "type RESTORE" prompt. This DROPs+recreates ONLY $WT_DB; dev is untouched. SLOW on a
# multi-GB dump — run it in the background.
cd "$ROOT" && scripts/restore-db-dump.sh --force --db-name "$WT_DB" "$DUMP"

# Wire .env.worktree (isolated ports) at the restored DB. --parent-db reuses the URL directly (no
# clone), so it will NOT clobber the restored data.
WORKTREE_SOURCE_DB="postgres://localhost:5432/$WT_DB" scripts/worktree-dev.sh prepare --parent-db
```
Notes:
- `restore-db-dump.sh` restores `--no-owner --no-privileges` then runs `cargo sqlx migrate run`, so a
  dump whose schema predates the branch gets **migrated up** to the branch version automatically. The
  data is a point-in-time snapshot — tell the user the dump's date.
- A dump can hold large/real data. Org-scoped DB tests still pass (they create their own org and
  assert org-scoped), but heed it for non-scoped assertions.
- **Cleanup caveat:** in `--parent-db` (source) mode, `worktree-dev.sh cleanup` will **not** drop the
  restored DB — reclaim the space later with `dropdb "$WT_DB"`.

---

## Step 4 — Bootstrap `.seams/`

Setup here is non-interactive, so **pre-seed `seams.toml` first** (from Step 1's values), then run
`seams setup` (it skips its prompts when values already exist, and a valid `seams.plan` lets SEAMS skip
its source-plan phase and go straight to carving seams).

1. **Write** `"$ROOT/.seams/seams.toml"` (create `.seams/` first). Include `plan` only if set:
   ```toml
   [seams]
   issue = "GH-582"
   branch_prefix = "feat/gh582-"
   plan = "docs/plans/<the-plan>.md"
   # instructions = "optional user-supplied source-plan guidance"
   ```
2. **Resolve the project config dir** (`docs/seams_config/` holds ai-barometer's dispatch config +
   gating rules `_tiers`/`_review`/`_verification`/…). It's often **untracked → present only in the
   main checkout**, so prefer an absolute main path:
   - if `"$ROOT/docs/seams_config"` exists → `CFG="docs/seams_config"`
   - elif `"$MAIN/docs/seams_config"` exists → `CFG="$MAIN/docs/seams_config"`
   - else → no `--config` (template defaults)
3. **Run setup** from the worktree root:
   ```bash
   cd "$ROOT" && bash ~/projects/seams/bin/seams.sh setup ${CFG:+--config "$CFG"}
   ```
   It symlinks the shared template layer (`prompts`, `seams.sh`, `reconstruct-state.sh`,
   `cleanup.sh`, `README`, `config/*`), renders `.seams/dispatch.config.toml` with `cwd = $ROOT`, symlinks `./seams.sh`, and
   adds `/seams.sh` to `.git/info/exclude`.
4. **Verify** it produced: `.seams/dispatch.config.toml` (real file, `cwd` = this worktree),
   `.seams/seams.sh` → template, `.seams/cleanup.sh` → template, `./seams.sh` → `.seams/seams.sh`, and `.seams/<issue>/`. Run
   `bash .seams/reconstruct-state.sh` — `phase: seams_in_progress` means the plan is in hand and
   SEAMS is ready to carve seams.
5. **Keep `git status` clean:** if `.seams/` isn't already ignored
   (`git check-ignore -q "$ROOT/.seams" || ...`), append `/.seams/` to `.git/info/exclude`.

---

## Step 5 — Verify ready, then hand off

The end state is a **ready-to-go worktree** — worktree + reachable, migrated DB + wired env +
bootstrapped `.seams/`, all produced by the scripts above — so `./seams.sh` and the seam verifier
(`scripts/cargo-agent.sh`, bugatti) run with no further setup. **Verify before handing off:**
```bash
cd "$ROOT"
DBURL="$([ -f .env.worktree ] && sed -n 's/^DATABASE_URL=//p' .env.worktree || sed -n 's/^DATABASE_URL=//p' .env)"
psql "$DBURL" -tAc "select max(version) from _sqlx_migrations"   # DB reachable; compare to: ls migrations/*.up.sql | tail -1
bash .seams/reconstruct-state.sh | grep -i '^phase'              # seams_in_progress (or needs_source_plan)
```
If anything's off, fix it with the relevant script (`worktree-dev.sh`, `restore-db-dump.sh`) before
handing off.

**Optional — pre-warm the cold build.** A fresh worktree has empty compile caches, so the first
seam's verification (`cargo-agent.sh` + bugatti) eats a cold `cargo`/`pnpm` build. **Offer** this to
the user; it's slow, so run it in the **background** and let them launch `./seams.sh` in the meantime
(neither needs the other — the build doesn't touch the DB, and SEAMS self-builds on first verify
anyway):
```bash
cd "$ROOT"
cargo build --workspace --tests                                 # warms the cargo + test compile cache
( cd web && pnpm install --frozen-lockfile && pnpm run build )  # warms pnpm install + vite/tsc
```
Report when it finishes (or if it surfaces compile errors — those are worth flagging before the seam
agents hit them). Skip it entirely if the user would rather just launch.

Print a concise summary and the launch command. Do **not** run it.

- Summary: worktree path + branch, DB choice (A shared / B clone — DB name + ports / C dump-restored
  — dump file + date + DB name + ports), `issue`, `plan` (or "none → SEAMS will
  source-plan"), `branch_prefix`.
- Next action (the user, in a **new terminal tab**, from the worktree root):
  ```bash
  ./seams.sh          # loop to completion
  ./seams.sh --once   # advance exactly one stage, then stop
  ```
  `seams.sh` patches a per-issue `cell_id`, starts the dispatch broker, and prints the monitor URL
  (`http://localhost:<port>` derived from the issue). The coordinator is the only agent the user
  talks to.
- Cleanup note (when the session is done): `scripts/worktree-dev.sh cleanup` drops a **cloned** DB
  (option B) and removes the generated env/Procfile (add `--rollback-parent-db` only if `--parent-db`
  was used; a dump-restored DB from option C must be dropped manually with `dropdb`). To remove the
  SEAMS scaffolding itself, use **`/seams cleanup`** (below).

---

## Cleanup mode (`/seams cleanup`)

Tear down the SEAMS scaffolding for the checkout you're invoked in. Idempotent and safe to re-run.
**Only ever touches the current checkout's `.seams/`** — never another worktree's, and never a live
session's data without stopping its broker first.

1. **Resolve the target.** `ROOT="$(git rev-parse --show-toplevel)"`; target is `$ROOT/.seams`. If it
   doesn't exist, report "nothing to clean up" and stop.
2. **Read what's there** for the report and safety check:
   ```bash
   yq -p toml . "$ROOT/.seams/seams.toml" 2>/dev/null              # issue, plan, branch_prefix, done
   grep -n '^cell_id' "$ROOT/.seams/dispatch.config.toml" 2>/dev/null
   bash "$ROOT/.seams/reconstruct-state.sh" 2>/dev/null | grep -i '^phase'
   ```
3. **Confirm before deleting an unfinished session.** If `done = true` isn't set and `phase` isn't
   `finished`, there may be in-flight work — confirm with the user first. A finished session can be
   removed without asking.
4. **Run the cleanup script from the checkout root.** It stops only `dispatch serve` brokers whose
   cwd is this checkout's `.seams`, removes root symlinks pointing into `.seams` (canonically
   `./seams.sh`), and removes `.seams/`. For unfinished sessions, pass `--force` only after the
   confirmation above:
   ```bash
   cd "$ROOT" && bash .seams/cleanup.sh          # finished sessions
   cd "$ROOT" && bash .seams/cleanup.sh --force  # unfinished, after confirmation
   ```
5. **Optional — drop the isolated DB/env.** If this checkout used an isolated DB,
   `scripts/worktree-dev.sh cleanup` removes `.env.worktree`/`Procfile.worktree` and drops a **cloned**
   DB (option B). A **dump-restored** DB (option C) is a reused parent — drop it with
   `dropdb <ai_barometer_wt_…>`. Don't do this automatically — mention it.
6. **Report** what was stopped and removed, and confirm `git status` is still clean. The cleanup
   script intentionally leaves local git exclude entries in place so future SEAMS sessions remain
   ignored.

---

## Idempotency & guardrails

- **Re-running is safe.** `seams setup` relinks the shared layer and preserves your `seams.toml`
  and config overrides; `worktree-dev.sh` reuses an existing clone.
- **One issue key per concurrent session.** `cell_id` and the monitor port are derived from
  `seams.issue`; concurrent main + worktree sessions must use distinct keys.
- **Setup never touches the main checkout's** `.env`, `.seams/`, or database. (Cleanup mode is the
  exception: `/seams cleanup` removes the `.seams/` of whatever checkout it's invoked in — including
  the main checkout — but never another worktree's.)
- **Isolated clone needs zero active sessions** on the source DB — fall back to `--dump-copy`.
- **Worktree migrations can lag main** — sync before cloning so the DB matches the branch.
- **A restored dump's schema can lag the branch** — `restore-db-dump.sh` runs migrations to catch it
  up; the *data* stays a point-in-time snapshot.
- **Prefer the provided scripts.** Build the worktree with `~/projects/seams/bin/seams.sh setup` and the repo's
  `scripts/*.sh` (`worktree-dev.sh`, `restore-db-dump.sh`, `cargo-agent.sh`) rather than hand-rolled
  git/psql/sqlx steps — they encode the repo's conventions and leave the worktree ready to go.
- Everything under `.seams/` is local tooling (gitignored); don't commit it.

## Quick reference

| Thing | Path / command |
|------|----------------|
| Seams template + setup | `~/projects/seams/bin/seams.sh setup`, `~/projects/seams/template/` |
| Bootstrap (non-interactive) | pre-seed `.seams/seams.toml`, then `bin/seams.sh setup [--config <dir>]` |
| Launch (user, new tab) | `./seams.sh` / `./seams.sh --once` |
| State / phase | `.seams/reconstruct-state.sh` → `phase: bootstrap_incomplete\|needs_source_plan\|seams_in_progress\|finished` |
| DB A — share dev | `cp "$MAIN/.env" "$ROOT/.env"` |
| DB B — worktree clone | `scripts/worktree-dev.sh prepare [--dump-copy\|--parent-db]` → `.env.worktree` |
| DB C — worktree from dump | `restore-db-dump.sh --force --db-name <wt_db> <dump>` then `WORKTREE_SOURCE_DB=…<wt_db> worktree-dev.sh prepare --parent-db` |
| Discover local dumps | `ls -lt "$MAIN"/.backups/*.dump "$MAIN"/temp/db-dumps/*.dump 2>/dev/null` |
| Worktree computed DB/ports | `scripts/worktree-dev.sh info` |
| Project gating config | `docs/seams_config/` (dispatch.config.toml + `_*.md`) |
| Verification policy | `docs/seams_config/_verification.md` (cargo-agent + bugatti from `agent-tests/`) |
| Pre-warm build (optional) | `cargo build --workspace --tests` · `cd web && pnpm install --frozen-lockfile && pnpm run build` |
| Cleanup (DB/env) | `scripts/worktree-dev.sh cleanup [--rollback-parent-db]` · dump DB: `dropdb <wt_db>` |
| Cleanup (SEAMS scaffolding) | `/seams cleanup` → `bash .seams/cleanup.sh [--force]` stops this checkout's broker, removes root `.seams` symlinks, removes `.seams/` |
| Existing worktree check | `git worktree list` + `ls .claude/worktrees/*/` before creating a new one |
