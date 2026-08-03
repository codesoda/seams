# seamsd — SEAMS daemon and live web UI (design outline)

Status: implemented 2026-08-03. Reviewed 2026-08-02 (discuss session);
resolved decisions are recorded in §10 and implementation notes in §11.

## Motivation

A `seamsd` daemon that observes every SEAMS project on the machine and serves a
live web UI: swimlanes per running project, columns for the SEAMS process flow,
each lane showing where that project is in the pipeline and the latest info from
the running agents (derived from the artifacts they already spin off — `state`,
`progress`, `verify`, `record`, etc.). Finished/cold projects are retained for a
period and shown greyed on startup.

## Existing facts that shape the design

- **Every top-level `seams` invocation is already logged** to
  `.seams/commands.jsonl` (with agent tag, seams version, timestamp) via a
  single chokepoint in `bin/seams.sh` (~line 224–248). That's a ready-made
  event stream.
- **The lifecycle hooks system** (`.seams/hooks.toml`: `setup_start`,
  `setup_complete`, `session_start`, `seam_start`, `seam_end`, `pre_verify`,
  `session_done`) gives semantic milestones for free.
- `seams state` / `seams progress` already compute the durable stage + rollup —
  the daemon should not reinvent stage derivation.
- `router/` is a standalone Rust crate, so `seamsd` slots in beside it
  (or both under a cargo workspace).

## 1. Architecture decision: push (publish) over file-watching

**Publish-based, not watcher-based.** Reasons:

- Watchers need to know *which* projects to watch, when to start/stop, and must
  survive `.seams/` dirs on network mounts / worktrees. Publishes are
  self-registering: the first event from a project creates its lane.
- The bash CLI already funnels everything through the `commands.jsonl` logging
  chokepoint. Adding a **fire-and-forget publish right there** means zero new
  instrumentation anywhere else: every `seams state/verify/record/progress/...`
  call becomes a heartbeat automatically.
- "Project went cold" is just *no publishes for N minutes* — trivial with push,
  awkward with watchers.

**Hybrid kept in the back pocket:** on daemon startup, for known-recent
projects, do a one-shot *catch-up read* of their `.seams/commands.jsonl` tail
(path recorded in the registry) to backfill anything missed while the daemon
was down. Read-once, not watch.

**Amendment (review): pull-on-push git reads.** Publishes remain the sole
*trigger and registration* mechanism, but on receipt of an event the daemon
may run cheap **read-only** git commands against the worktree it was told
about (`git diff --numstat`, `git status --porcelain`) to enrich the card with
+/- line counts and staged/unstaged files (see §7.1). This is pull-on-push,
not a watcher — the no-file-watching rationale survives. It does mean
`project_root` must be a readable path on the daemon host, which is accepted:
v1 is same-host by design (§10.7).

## 2. Components

```
seamsd (rust binary, new crate beside router/)
├── daemon core        single instance, pid+lock file, event ingest, TTL/GC
├── HTTP server        localhost only: /api/publish, /api/projects, /api/events (SSE), web UI
├── state store        in-memory registry + periodic JSON snapshot (~/.seams/daemon/state.json)
└── CLI surface        seamsd start|stop|status|publish|logs

seams (bash) changes — minimal
├── in the commands.jsonl logger: best-effort publish (non-blocking, ~100ms cap, silent failure)
└── optional: `seams daemon <args>` passthrough → exec seamsd
```

### CLI surface

| Command | Behavior |
|---|---|
| `seamsd start [--foreground] [--port N] [--no-open]` | idempotent ensure-running: acquire lock, daemonize, write pid file, and open the embedded UI for a new start unless `--no-open`; cheap no-op if already running. No project payload — registration happens via publishes only |
| `seamsd stop` | signal via pid file, wait, clean up |
| `seamsd status` | running? pid, port, uptime, #active projects |
| `seamsd publish --project <root> --event <kind> [--json <payload>]` | POST to local daemon; exit 0 even if daemon absent (this is what seams.sh calls) |
| `seamsd logs [-f]` | tail daemon log |

`seams daemon ...` in the bash script just delegates to `seamsd` if installed
(keeps the bash script the single UX entry point).

## 3. Single-instance enforcement

Pid files alone are racy/stale-prone. Standard robust recipe:

- **Lock file with `flock()`** at `~/.seams/daemon/seamsd.lock` (not `/tmp` —
  survives tmp-cleaners, per-user by construction). Hold the lock for the life
  of the process; the OS releases it on any death, so no stale-lock problem.
- Write `seamsd.pid` + `seamsd.port` beside it *for discovery* (stop/status/
  publish read these), but the **lock is the authority**, the pid file is
  advisory.
- Belt-and-braces: bind the HTTP port before forking the daemon child; failure
  to bind = someone's already serving.
- `seamsd publish` when no daemon: exits 0 silently.

**Auto-start (decided):** `seams run` calls `seamsd start` (backgrounded,
best-effort, never blocks or fails the run) followed by a `session_start`
publish. Start and register are separate acts: `start` takes no project
payload; the daemon learns project/worktree paths *only* from publishes, so
every project registers the same way regardless of which one booted the
daemon. The daemon stays resident until `seamsd stop` (self-exit on
all-cold + no UI clients is a possible later refinement). Opt-out:
`daemon = false` in seams.toml or `SEAMS_NO_DAEMON=1` (required for CI/tests —
the test suite must not spawn daemons).

## 4. Transport & protocol

- **HTTP over `127.0.0.1:<port>`** (the OS assigns a free port by default;
  `start --port N` fixes it; actual port is written to `seamsd.port`). Unix
  socket is cleaner for publish but TCP is
  needed for the web UI anyway — one listener is simpler.
- `POST /api/publish` — body:

```json
{
  "project_root": "/Users/x/projects/foo/.worktrees/gh-42",  // this checkout (worktree)
  "main_root": "/Users/x/projects/foo",   // main repo — the lane identity (§10.6)
  "project_name": "foo",
  "seams_version": "0.4.2",
  "ts": "2026-02-10T03:12:44Z",
  "kind": "command",            // command | hook | state | terminal | heartbeat
  "command": "verify",           // the seams subcommand, if kind=command
  "agent": "seam-implementer",   // from --agent / SEAMS_AGENT
  "seam": "s3",                  // when derivable
  "detail": { }                  // freeform, kind-specific
}
```

- `GET /api/projects` — registry snapshot for UI boot.
- `GET /api/artifact?project=…&seam=…&path=…` — bounded text content for a
  plan, report, record artifact, or verification evidence path already linked
  to that seam. The requested relative path must be on the seam allowlist and
  canonicalize inside the registered checkout; symlink escapes are rejected.
- `GET /api/events` — **SSE stream** for live UI updates (SSE over WebSockets:
  trivial in Rust, trivial in the browser, auto-reconnect free).
- Security (decided): **loopback-only, no token.** Bind `127.0.0.1`
  explicitly (not `localhost` — avoids surprise `::1`/dual-stack binds); the
  UI URL printed by `seamsd status` must match. Trust boundary documented as:
  any local process able to reach the loopback port can publish, and that's
  accepted — the daemon is an observability surface, not a control plane.
  Runtime files are private to the user. It never executes publish-supplied
  commands; Git enrichment uses fixed argument vectors with external helpers,
  optional locks, and unbounded execution disabled.

## 5. Data model & persistence

In-memory registry, snapshotted to `~/.seams/daemon/state.json` (atomic write
via temp+rename) on change (debounced) and on shutdown:

```json
{
  "projects": {
    "/Users/x/projects/foo": {
      "name": "foo",
      "first_seen": "...", "last_activity": "...",
      "status": "active | idle | cold | done",
      "stage": "seam-implementation",   // fine-grained state (§7 taxonomy)
      "worktree": ".worktrees/gh-42",   // session checkout, relative to main_root
      "current_seam": {"id": "s3", "title": "...", "stage": "verify"},
      "seams": [ {"id": "s1", "state": "shipped"} ],
      "recent_events": [ "ring buffer, last ~50" ],
      "counters": {"verifies": 12, "records": 4}
    }
  }
}
```

- **Event log** optionally appended to `~/.seams/daemon/events.jsonl`
  (rotating / capped) so the UI can show history beyond the ring buffer. Keep
  the snapshot small; the jsonl is the archive.
- **Lifecycle states:** `active` → `idle` → `cold` (retained but greyed) →
  evicted from UI after the retention window, still in the JSON for `--all`
  views. `done` is a terminal state entered immediately on a terminal publish
  (§ below); done lanes skip the idle/cold demotion path and follow the same
  eviction clock.
- **Retention config (decided):** all thresholds live daemon-side in
  `~/.seams/daemon/config.toml` — never per-project; the publisher stays dumb.
  Defaults:

```toml
[retention]
active_secs = 1800     # pulse window — generous, because implementers have
                       # legitimately long quiet stretches mid-seam
idle_hours = 4         # active → idle
cold_days = 2          # idle → cold (greyed, collapsed)
evict_days = 14        # cold/done → dropped from UI (kept in state.json)
events_max_mb = 20     # events.jsonl cap, oldest-first rotation
snapshot_debounce_ms = 2000
```

- **Terminal events (decided).** Both `seams set done true` (fires the
  `session_done` hook) and `seams cleanup` publish `kind: "terminal"`; the
  event records which one fired, and a second terminal publish just updates
  the timestamp. `cleanup` must publish **before** archiving/removing
  scaffolding — it's the last publish that project will ever send, so it
  carries a final summary payload (seams shipped, issue id, duration) for the
  drawer. No reopening: a later publish on a done lane starts a *new session*
  on the same lane rather than un-finishing the old one.

## 6. Where the stage/progress data comes from

Three tiers, cheapest first — tier 1 alone is already useful:

1. **Command-stream inference (free).** The publish hook in the logger reports
   *which subcommand ran with which `--agent` tag*. `seams plan --agent
   seam-planner` → project is in planning column; `seams verify --seam s3` →
   s3 is in verification. A small kind→column mapping table in the daemon gets
   ~80% of the swimlane view with **zero extra work in the projects**.
2. **Hook-driven milestones (near-free).** Ship a default `hooks.toml` stanza
   (or bake into the template) that calls `seamsd publish --event hook --json
   '{"event":"seam_start","seam":"..."}'` on `seam_start`/`seam_end`/
   `session_start`/`session_done`. These are the authoritative column
   *transitions*.
3. **State snapshots (richest).** Periodically — e.g. on `seam_start`/
   `seam_end`, or when the daemon notices staleness — the publish helper
   attaches the output of `seams state` / `seams progress` as `detail`. This
   gives the UI the full per-seam board (shipped / in-flight / next) rather
   than inference. Needs `--json` on `state`/`progress` (decided — see
   §10.3): both already compute structured variables before formatting
   (`run_state` seams.sh:3709, `cmd_progress` :3981), so this is a cheap
   serialization branch, and it's an agent-facing feature in its own right.
   Caution: `seams state` has a side effect — with `rebuild = true` it re-bakes
   agent prompts — so the daemon must never poll it on a timer; tier-3
   snapshots fire on hook events only.

## 7. Web UI

- Served by seamsd itself; **static assets embedded in the binary**
  (`include_dir!`/`rust-embed`) so the daemon is a single file — no node build
  in the deploy path. Vanilla JS/htmx-ish + SSE is enough for v1; a bundled
  Preact/Svelte build later if it grows.
- Visual reference: the fabro.sh runs board (Working/Pending/Verify/Merge
  columns, run-as-card) — adapted to SEAMS below.
- Layout (decided — two zoom levels, see §10.1/§10.2):
  - **Cards = seams** (fabro-style: the unit of work is the card, not the
    lane), grouped/colored by project lane (`main_root`), sorted by last
    activity; cold lanes collapsed at the bottom.
  - **Board columns = coarse**: `Planning → Review → Implementing → Verifying
    → Shipping → Done` (5–6 max — columns earn their place by being states a
    card *dwells* in, and coarse columns keep the daemon/UI contract stable if
    the SEAMS process gains/loses a step).
  - **Card badges = fine-grained state**, the canonical taxonomy the events
    publish: scoping, planning, plan-review, implementing, verifying,
    e2e-verifying, reporting, report-reviewing, merging, ci-watching. The
    board column is a many-to-one mapping over these (e.g. verifying +
    e2e-verifying + ci-watching → Verifying; reporting + report-reviewing +
    merging → Shipping). That mapping table is the single shared artifact
    daemon + UI both consume. Backwards moves (plan rejected → back a fine
    state) often won't change column at all — which is how it should feel.
  - Each card: pulse indicator when active, latest agent + latest event
    summary, per-stage elapsed timings (computable from the event stream),
    review-round badge.
  - Project swimlanes are individually collapsible, retain a compact stage /
    current seam / latest event / Git summary, and persist their state in
    browser-local storage; cold lanes default collapsed.
  - Click a card/lane → drawer with an explicitly seam-specific top context
    (metadata, plan/report/verification artifacts, verification output, seam
    events) followed by a visually separated project/worktree context (all
    seams, Git, project events, completed sessions). The seam list shows the
    most recent seam-message timestamp at left and sorts reverse-chronologically.
  - Clicking a seam artifact widens the full-height drawer and loads a bounded,
    scrollable exact-text rendering; a back action restores the seam context.
- Live updates via `/api/events` SSE; full reload from `/api/projects` on
  (re)connect.

### 7.1 Git-derived worktree detail (pull-on-push)

On each publish for a lane (debounced), the daemon runs read-only git against
the `project_root` worktree it was told about:

- `git diff --numstat` (and `--cached`) → +/- line counts per file
- `git status --porcelain` → staged/unstaged/untracked file lists
- branch name / ahead-behind vs the seam's base

Shown on the card (lines added/removed, files touched) and in the drawer
(file-level detail). Never triggered by a timer — only by publishes. If the
path isn't readable, degrade gracefully: the card simply lacks git detail.

## 8. Rust crate specifics

- New crate `seamsd/` beside `router/`; consider converting the repo to a
  **cargo workspace** (`[workspace] members = ["router", "seamsd"]`) — shared
  lockfile, one `cargo build`.
- Dependencies: `axum` + `tokio` (server + SSE), `serde/serde_json`, `clap`,
  `fd-lock` or `rustix` flock, `rust-embed`, `daemonize` (or hand-rolled
  double-fork; or **skip true daemonization** and just `setsid`+detach —
  simpler, and `--foreground` under launchd/systemd is arguably the better
  long-term shape).
- Distribution: this is the first *required-ish* binary beside the optional
  router — `install.sh`/`manifest.txt` need a story for prebuilt binaries per
  platform vs. `cargo install` vs. "daemon is optional". Strong
  recommendation: **daemon strictly optional**, seams.sh publishes are always
  best-effort no-ops when it's absent.

## 9. seams.sh integration (the full diff is tiny)

1. In the command-logging function (~line 224): after writing the jsonl line,
   `command -v seamsd >/dev/null && seamsd publish ... &` (backgrounded, output
   discarded, `--max-time` internally). Must never slow down or fail a seams
   command.
2. `seams daemon ...` dispatch case → `exec seamsd "$@"`.
3. Optional `--json` on `state`/`progress` for tier-3 snapshots.
4. Template `hooks.toml` gains commented-out (or default-on?) daemon publish
   entries.

## 10. Decisions (from the 2026-08-02 review)

1. **Column model / granularity — DECIDED: both, as zoom levels.** Cards are
   *seams* (fabro-style), lanes are projects. Board columns are coarse
   (`Planning → Review → Implementing → Verifying → Shipping → Done`); the
   fine-grained per-seam states are the canonical event taxonomy, shown as
   card badges. See §7.
2. **Stage taxonomy — DECIDED shape.** Fine states are what events publish;
   coarse columns are derived via a single fine→coarse mapping table shared by
   daemon + UI. Backwards moves change the fine state and may not change
   column. Remaining work: write the actual table (fine states listed in §7).
3. **Machine-readable state — DECIDED: yes**, `--json` on both `state` and
   `progress`, motivated as an agent-facing feature (agents consume it), not
   just daemon plumbing. Implementation notes: both commands already compute
   structured variables before formatting (`run_state` seams.sh:3709,
   `cmd_progress` :3981) — render text and JSON from the *same* variables and
   add a fixture test asserting the JSON keys; once agents rely on it, key
   names are API. Beware `run_state`'s rebuild side effect (`rebuild = true`
   re-bakes prompts): the daemon never polls it; snapshots fire on hook events
   only.
4. **Auto-start — DECIDED: yes.** `seams run` calls idempotent `seamsd start`
   + a `session_start` publish; start and register are separate acts (start
   carries no payload; paths arrive only via publishes). Daemon stays resident
   until `seamsd stop`. Opt-out via seams.toml `daemon = false` /
   `SEAMS_NO_DAEMON=1` (mandatory for the test suite). See §3.
5. **Retention policy — DECIDED:** daemon-side `[retention]` block in
   `~/.seams/daemon/config.toml` with the defaults in §5; generous
   `active_secs` (~30 min) because implementers have long legitimate quiet
   stretches — a 5-minute pulse window would flicker lanes mid-work. A
   heartbeat hook is a possible later refinement, not v1.
6. **Identity of a project — DECIDED: lane = `main_root`, card tagged by
   worktree.** Do *not* derive the main root by walking up from
   `<x>/.worktrees/<wt>` — `.worktrees` is only the default
   (`seams setup --worktree-dir` can put worktrees anywhere; seams.sh:570,
   :789). The publisher (which knows its own setup) resolves and sends both
   `project_root` (worktree) and `main_root` in every publish; the daemon
   verifies/falls back via `git -C <worktree> rev-parse --git-common-dir` when
   `main_root` is absent (older publishers). Having both paths also lets the
   daemon read main-checkout state (docs/plans master plan, merged branches)
   while the worktree provides the live diff.
7. **Multi-machine / remote — DECIDED: out of scope.** v1 is same-host *by
   design* (the pull-on-push git reads depend on it). The one cheap courtesy
   kept: `main_root` is treated as an opaque lane ID string in the registry,
   so a future remote publisher works with git-read features degrading
   gracefully when the path isn't readable.
8. **Crash-recovery semantics — open (acceptable as sketched).** Registry
   snapshot restores lanes on restart; "active" pulses are wrong until the
   next publish; the catch-up-tail-read of `commands.jsonl` (§1) fixes most of
   it.
9. **Port collisions & discovery — DECIDED: ephemeral by default.** `--port N`
   allows a fixed development port; otherwise the OS selects one and
   `seamsd.port` makes discovery deterministic. Web UI URL
   printed by `seamsd status`.
10. **Security posture — DECIDED: loopback-only, no token.** Bind `127.0.0.1`
    explicitly (not `localhost`). Documented trust boundary: any local process
    able to reach loopback can publish; acceptable because the daemon is an
    observability surface, not a control plane. Runtime files remain private
    to the user. See §4.
11. **Done/cleanup interplay — DECIDED: terminal publishes.** Both
    `session_done` and `seams cleanup` publish `kind: "terminal"` (recording
    which fired); `cleanup` publishes *before* archiving, with a final summary
    payload; done lanes are retained until eviction; a later publish on a done
    lane opens a new session rather than reopening. See §5.

## 11. Implementation notes

The implementation lives in the standalone `seamsd/` crate (kept separate
from the ML-heavy `router/` crate), with small modules for the CLI/process
boundary, HTTP/SSE API, model/reducer, stage inference, retention, persistence,
Git enrichment, startup catch-up/durable offline outbox, configuration, and
embedded assets.
`bin/seams.sh` provides intrinsic best-effort command/lifecycle/terminal
publishing, daemon auto-start, `seams daemon` delegation, project opt-out, and
stable `seams.state.v1` / `seams.progress.v1` JSON surfaces. Installation is
optional and best-effort. New daemon starts open the embedded board in the
host's default browser; `--no-open` is available for CI/headless operation.
An opt-in `[sound]` / `[sound.transitions]` daemon configuration maps accepted
live model changes to audio files using exact transition, destination-stage,
change, and default fallbacks; playback is bounded, serialized, non-blocking,
and failure-isolated in its own module. Startup replay and stale duplicates are
silent. `.github/workflows/ci.yml` runs the complete scenario suite and Rust
checks and emits `aarch64-apple-darwin` binaries.

The fine-to-coarse table is exposed by `/api/stages`; the UI fetches it rather
than carrying a second mapping. `ci-watching` maps to `Verifying` with the other
verification dwell states. Swimlane collapse preferences survive SSE reloads
in browser-local storage, while compact summaries keep current stage/activity
visible. Drawer seams use their newest seam-specific event timestamp (falling
back to the seam snapshot time) and sort newest-first. Rich snapshots retain
seam plan/report and lifecycle metadata; seam-linked verification events feed
an inline run list. Artifact reads live in a separate bounded, allowlisted
module and reject traversal and symlink escapes.

## Overall take

Good idea, and unusually cheap to bootstrap because the command log + hooks
already exist — tier 1 (command-stream inference) delivers a live swimlane
board with maybe a 5-line change to seams.sh. With the lane/column model and
stage-taxonomy shape now decided (§10.1/§10.2), the remaining pre-build paper
work is small: write the fine→coarse mapping table, pin the `--json` schemas
for `state`/`progress`, and pick the port strategy (§10.9).
