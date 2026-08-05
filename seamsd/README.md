# seamsd

`seamsd` is the optional, same-host observability daemon for SEAMS. It accepts
best-effort events from `seams`, enriches them with read-only Git state, keeps a
bounded local history, and serves a live board over loopback HTTP.

```sh
cargo build --release
./target/release/seamsd start
./target/release/seamsd open
./target/release/seamsd status
./target/release/seamsd publish --project "$PWD" --event heartbeat
./target/release/seamsd stop
```

On a new start, `seamsd` opens the embedded web UI in the default browser. Use
`start --no-open` for CI/headless use. Because `start` is a cheap no-op when the
daemon is already running, it will not reopen a closed tab; `seamsd open` does
that against the running daemon, starting one first only if none is running
(`--no-start` refuses instead, exiting 1 like `status`). `seamsd open --print`
emits the URL and launches no browser. The selected loopback URL is also printed
by `seamsd status`. The default port is chosen by the OS, so it can change after
a restart; pass `start --port N` for a fixed development port.

The board updates automatically over `/api/events` server-sent events and
reloads its snapshot on reconnect. Each seam card and seam drawer carries a
runtime counter (`MM:SS`, `H:MM:SS`, `Dd H:MM:SS`) that ticks once a second
without re-rendering the board; it counts from the first time the daemon
observed the seam and freezes at the total once the seam is shipped,
superseded, or research-done. Seams recorded before start times were tracked
get one recovered from the event log at startup, clamped to their own session;
where the capped log no longer proves a start, the counter reads `--:--` rather
than a false zero. Project swimlanes can be collapsed while
retaining compact stage, seam, runtime, event, and Git details; collapse preferences are
stored in the browser. Drawer seams show their latest seam-message timestamp
and are sorted newest-first. Opening a seam card puts seam metadata, plan/report
artifacts, verification runs/output, and seam events in a clearly labeled top
context; project/worktree, Git, all-seam, and project-event detail follows
below. Artifact buttons widen the drawer into a full-height scrollable exact-
text viewer.

Artifact reads are capped at 2 MiB and limited to paths already linked to the
selected seam by SEAMS snapshots/events. Paths must be relative and canonicalize
inside the registered checkout; traversal, arbitrary paths, and symlink escapes
are rejected.

## Files and configuration

Runtime data defaults to `~/.seams/daemon/` and can be redirected with
`SEAMSD_HOME` (used by tests). On first start, the daemon creates a documented,
sound-disabled `config.toml` template. It supports:

```toml
[retention]
active_secs = 1800
idle_hours = 4
cold_days = 2
evict_days = 14
events_max_mb = 20
snapshot_debounce_ms = 2000

[sound]
enabled = true
# Fallback for every accepted live change that has no more specific match.
default = "/Users/me/Sounds/change.wav"

[sound.transitions]
# Special and same-stage changes.
new-project = "/Users/me/Sounds/new-project.wav"
change = "/Users/me/Sounds/change.wav"
"status:active->done" = "/Users/me/Sounds/done.wav"

# Destination-stage sounds (used whenever a stage is entered).
scoping = "/Users/me/Sounds/scoping.wav"
planning = "/Users/me/Sounds/planning.wav"
plan-review = "/Users/me/Sounds/review.wav"
implementing = "/Users/me/Sounds/implementing.wav"
verifying = "/Users/me/Sounds/verifying.wav"
e2e-verifying = "/Users/me/Sounds/e2e.wav"
reporting = "/Users/me/Sounds/reporting.wav"
report-reviewing = "/Users/me/Sounds/report-review.wav"
merging = "/Users/me/Sounds/merging.wav"
ci-watching = "/Users/me/Sounds/ci.wav"
done = "/Users/me/Sounds/done.wav"

# An exact from->to key overrides the destination-stage sound.
"planning->plan-review" = "/Users/me/Sounds/ready-for-review.wav"
```

Sound is disabled by default. Paths may be absolute or relative to
`~/.seams/daemon/`. Lookup order is exact `from->to`, destination stage,
`change`, then `sound.default`; `new-project` and lifecycle keys are also
supported. Playback is queued, serialized, non-blocking, and uses the native
player (`afplay` on macOS). Missing files/player failures are logged without
interrupting SEAMS. Restart the daemon after editing `config.toml`. Startup
catch-up and stale duplicate events intentionally remain silent.

When the daemon is absent, `publish` durably spools events to `outbox.jsonl`;
the next daemon start (and a running recovery worker) atomically claims and
replays them. This preserves terminal cleanup summaries after the worktree is
removed.

The daemon binds only `127.0.0.1` and has no token. Any local process able to
reach that loopback port can publish; runtime files are kept in a mode-0700
per-user directory. This is intentional: seamsd is an observability surface,
not a control plane. It never executes instructions from an event; Git
commands are fixed argument vectors with fsmonitor/external programs disabled,
optional locks off, bounded concurrency, and process timeouts.

## Development

```sh
cargo fmt --check
cargo clippy --locked --all-targets -- -D warnings
cargo test --locked
cargo build --locked --release --target aarch64-apple-darwin
```
