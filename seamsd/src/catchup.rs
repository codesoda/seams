//! One-shot command-log recovery for known projects.
//!
//! Publishes remain the only registration/trigger mechanism. On restart we
//! inspect a bounded tail of each already-registered checkout's command log so
//! commands completed while the daemon was down are not lost. This is never a
//! watcher and never invokes SEAMS or any project code.

use std::{
    collections::{BTreeMap, BTreeSet, VecDeque},
    fs::{self, File, OpenOptions},
    io::BufRead,
    io::BufReader,
    path::{Path, PathBuf},
};

use anyhow::Result;
use chrono::{DateTime, Utc};
use fs2::FileExt;
use serde::Deserialize;
use serde_json::Value;

use crate::{
    config::Paths,
    model::{LifecycleStatus, PublishEvent, Registry},
    persistence,
};

const COMMAND_TAIL_LINES: usize = 200;

#[derive(Debug, Clone, Deserialize)]
struct CommandRow {
    ts: DateTime<Utc>,
    #[serde(default)]
    agent: Option<String>,
    cmd: String,
    #[serde(default)]
    args: String,
    cwd: String,
    #[serde(default)]
    version: Option<String>,
    #[serde(flatten)]
    extra: serde_json::Map<String, Value>,
}

#[derive(Debug)]
pub struct OutboxBatch {
    pub processing: PathBuf,
    pub events: Vec<PublishEvent>,
}

/// Atomically claim one batch. Publishers racing the rename append to a fresh
/// outbox and are picked up by the next startup/worker pass.
pub fn claim_outbox(paths: &Paths) -> Result<Option<OutboxBatch>> {
    let lock = OpenOptions::new()
        .create(true)
        .truncate(false)
        .read(true)
        .write(true)
        .open(&paths.outbox_lock)?;
    FileExt::lock_exclusive(&lock)?;
    let processing = paths.outbox.with_extension("jsonl.processing");
    let claimed = if processing.exists() {
        true
    } else if paths.outbox.exists() {
        fs::rename(&paths.outbox, &processing)?;
        true
    } else {
        false
    };
    FileExt::unlock(&lock)?;
    if !claimed {
        return Ok(None);
    }
    let events = read_tail_unbounded(&processing)
        .into_iter()
        .filter_map(|line| serde_json::from_str::<PublishEvent>(&line).ok())
        .collect();
    Ok(Some(OutboxBatch { processing, events }))
}

pub fn apply_outbox_events(registry: &mut Registry, events: Vec<PublishEvent>) -> usize {
    let mut recovered = 0;
    for event in events {
        if already_seen_publish(registry, &event) {
            continue;
        }
        registry.apply(event);
        recovered += 1;
    }
    recovered
}

/// Recover the durable per-user outbox before serving. The snapshot is synced
/// before a claimed batch is removed, making replay crash-safe.
pub fn recover_outbox(paths: &Paths, registry: &mut Registry) -> Result<usize> {
    let mut recovered = 0;
    while let Some(batch) = claim_outbox(paths)? {
        recovered += apply_outbox_events(registry, batch.events);
        persistence::save_snapshot(&paths.state, registry)?;
        fs::remove_file(batch.processing)?;
    }
    Ok(recovered)
}

/// Give seams recorded before start times were tracked the earliest start the
/// durable event log still proves, and return how many were filled.
///
/// The log is size-capped, so a recovered start is a lower bound rather than
/// the true one; a seam whose opening events have already been evicted stays
/// unset and is reported as unknown instead of as zero. A start is never
/// placed before the session that owns the seam, so a reused seam id cannot
/// inherit a previous session's runtime.
pub fn backfill_seam_starts(events: &Path, registry: &mut Registry) -> usize {
    let missing: BTreeSet<(&str, &str)> = registry
        .projects
        .iter()
        .flat_map(|(lane, project)| {
            project
                .seams
                .iter()
                .filter(|seam| seam.first_seen.is_none())
                .map(move |seam| (lane.as_str(), seam.id.as_str()))
        })
        .collect();
    if missing.is_empty() {
        return 0;
    }
    let Ok(file) = File::open(events) else {
        return 0;
    };

    let mut earliest: BTreeMap<(String, String), DateTime<Utc>> = BTreeMap::new();
    for line in BufReader::new(file).lines().map_while(Result::ok) {
        let Ok(event) = serde_json::from_str::<PublishEvent>(&line) else {
            continue;
        };
        // Only an explicit seam attribution is trustworthy here; inferring one
        // from free-form detail could credit a seam with another's start.
        let (Some(seam), Some(ts)) = (event.seam.as_deref(), event.ts) else {
            continue;
        };
        // Lane identity is the worktree; see Registry::apply_with_change.
        let lane = &event.project_root;
        if !missing.contains(&(lane.as_str(), seam)) {
            continue;
        }
        earliest
            .entry((lane.clone(), seam.to_owned()))
            .and_modify(|current| *current = (*current).min(ts))
            .or_insert(ts);
    }

    let mut filled = 0;
    for (lane, project) in &mut registry.projects {
        for seam in &mut project.seams {
            if seam.first_seen.is_some() {
                continue;
            }
            if let Some(start) = earliest.get(&(lane.clone(), seam.id.clone())) {
                seam.first_seen = Some((*start).max(project.session_started));
                filled += 1;
            }
        }
    }
    filled
}

/// Apply unseen rows from known project command logs and return their count.
pub fn recover(registry: &mut Registry) -> usize {
    let known: Vec<_> = registry
        .projects
        .iter()
        .filter(|(_, project)| project.status != LifecycleStatus::Evicted)
        .map(|(lane, project)| {
            (
                lane.clone(),
                project.project_root.clone(),
                project.last_activity,
                project.session_started,
            )
        })
        .collect();
    let mut recovered = 0;

    for (lane, project_root, last_activity, session_started) in known {
        let path = Path::new(&project_root).join(".seams/commands.jsonl");
        for row in read_tail(&path) {
            let Ok(row) = serde_json::from_str::<CommandRow>(&row) else {
                continue;
            };
            let terminal = is_done_command(&row.cmd, &row.args);
            let too_old = if terminal {
                row.ts < session_started || row.ts + chrono::Duration::seconds(1) < last_activity
            } else {
                row.ts < last_activity
            };
            if too_old || already_seen(registry, &lane, &row) {
                continue;
            }
            let seam = seam_from_args(&row.args);
            let mut detail = row.extra;
            detail.insert("ts".into(), Value::String(row.ts.to_rfc3339()));
            detail.insert("args".into(), Value::String(row.args));
            detail.insert("catch_up".into(), Value::Bool(true));
            if terminal {
                detail.insert("event".into(), Value::String("session_done".into()));
            }
            let timestamp = if terminal && row.ts < last_activity {
                last_activity + chrono::Duration::nanoseconds(1)
            } else {
                row.ts
            };
            registry.apply(PublishEvent {
                project_root: row.cwd,
                main_root: Some(lane.clone()),
                project_name: None,
                // Replayed command-log rows carry no lane metadata; a live
                // publish supplies the title and must not be blanked by catch-up.
                plan_title: None,
                seams_version: row.version,
                ts: Some(timestamp),
                kind: if terminal { "terminal" } else { "command" }.into(),
                command: Some(row.cmd),
                agent: row.agent,
                seam,
                detail: Value::Object(detail),
            });
            recovered += 1;
        }
    }
    recovered
}

fn already_seen_publish(registry: &Registry, event: &PublishEvent) -> bool {
    let lane = event.project_root.as_str();
    registry.projects.get(lane).is_some_and(|project| {
        project.recent_events.iter().any(|record| {
            record.ts == event.timestamp()
                && record.kind == event.kind
                && record.command == event.command
                && record.seam == event.seam
                && record.detail == event.detail
        })
    })
}

fn already_seen(registry: &Registry, lane: &str, row: &CommandRow) -> bool {
    registry.projects.get(lane).is_some_and(|project| {
        project.recent_events.iter().any(|event| {
            event.ts == row.ts
                && event.command.as_deref() == Some(row.cmd.as_str())
                && event.detail.get("args").and_then(Value::as_str) == Some(row.args.as_str())
        })
    })
}

fn read_tail_unbounded(path: &Path) -> Vec<String> {
    let Ok(file) = File::open(path) else {
        return Vec::new();
    };
    BufReader::new(file)
        .lines()
        .map_while(std::result::Result::ok)
        .collect()
}

fn read_tail(path: &Path) -> Vec<String> {
    let Ok(file) = File::open(path) else {
        return Vec::new();
    };
    let mut lines = VecDeque::with_capacity(COMMAND_TAIL_LINES);
    for line in BufReader::new(file).lines().map_while(Result::ok) {
        if lines.len() == COMMAND_TAIL_LINES {
            lines.pop_front();
        }
        lines.push_back(line);
    }
    lines.into()
}

fn is_done_command(command: &str, args: &str) -> bool {
    if command != "set" {
        return false;
    }
    let mut words = args.split_whitespace();
    if words.next() != Some("done") {
        return false;
    }
    words.next().is_some_and(|value| {
        matches!(
            value.to_ascii_lowercase().as_str(),
            "true" | "1" | "yes" | "done"
        )
    })
}

fn seam_from_args(args: &str) -> Option<String> {
    let mut words = args.split_whitespace();
    while let Some(word) = words.next() {
        if word == "--seam" {
            return words.next().map(str::to_owned);
        }
        if let Some(value) = word.strip_prefix("--seam=") {
            return Some(value.to_owned());
        }
    }
    None
}

#[cfg(test)]
mod tests {
    use std::fs;

    use chrono::TimeZone;
    use tempfile::tempdir;

    use super::*;

    fn initial(root: &Path) -> Registry {
        let mut registry = Registry::default();
        registry.apply(PublishEvent {
            project_root: root.to_string_lossy().into_owned(),
            main_root: Some("lane".into()),
            project_name: Some("demo".into()),
            plan_title: None,
            seams_version: None,
            ts: Some(Utc.timestamp_opt(10, 0).unwrap()),
            kind: "command".into(),
            command: Some("plan".into()),
            agent: None,
            seam: None,
            detail: serde_json::json!({"args":""}),
        });
        registry
    }

    #[test]
    fn recovers_only_unseen_new_rows() {
        let directory = tempdir().unwrap();
        fs::create_dir_all(directory.path().join(".seams")).unwrap();
        let root = directory.path().to_string_lossy();
        fs::write(
            directory.path().join(".seams/commands.jsonl"),
            format!(
                "{{\"ts\":\"1970-01-01T00:00:10Z\",\"cmd\":\"plan\",\"args\":\"\",\"cwd\":{root:?}}}\n\
                 {{\"ts\":\"1970-01-01T00:00:11Z\",\"cmd\":\"verify\",\"args\":\"--seam 3\",\"cwd\":{root:?}}}\n\
                 not-json\n"
            ),
        )
        .unwrap();
        let mut registry = initial(directory.path());
        assert_eq!(recover(&mut registry), 1);
        let project = &registry.projects[root.as_ref()];
        assert_eq!(project.stage, "verifying");
        assert_eq!(project.current_seam.as_ref().unwrap().id, "3");
        assert_eq!(recover(&mut registry), 0);
    }

    #[test]
    fn second_precision_terminal_row_advances_fractional_snapshot() {
        let directory = tempdir().unwrap();
        fs::create_dir_all(directory.path().join(".seams")).unwrap();
        let root = directory.path().to_string_lossy();
        fs::write(
            directory.path().join(".seams/commands.jsonl"),
            format!(
                "{{\"ts\":\"1970-01-01T00:00:10Z\",\"cmd\":\"set\",\"args\":\"done TRUE\",\"cwd\":{root:?}}}\n"
            ),
        )
        .unwrap();
        let mut registry = initial(directory.path());
        registry
            .projects
            .get_mut(root.as_ref())
            .unwrap()
            .last_activity = Utc.timestamp_opt(10, 500_000_000).unwrap();
        assert_eq!(recover(&mut registry), 1);
        assert_eq!(
            registry.projects[root.as_ref()].status,
            LifecycleStatus::Done
        );
    }

    #[test]
    fn old_terminal_row_cannot_reclose_new_same_second_session() {
        let directory = tempdir().unwrap();
        fs::create_dir_all(directory.path().join(".seams")).unwrap();
        let root = directory.path().to_string_lossy();
        fs::write(
            directory.path().join(".seams/commands.jsonl"),
            format!(
                "{{\"ts\":\"1970-01-01T00:00:10Z\",\"cmd\":\"set\",\"args\":\"done TRUE\",\"cwd\":{root:?}}}\n"
            ),
        )
        .unwrap();
        let mut registry = initial(directory.path());
        let project = registry.projects.get_mut(root.as_ref()).unwrap();
        project.session_started = Utc.timestamp_opt(10, 800_000_000).unwrap();
        project.last_activity = project.session_started;
        assert_eq!(recover(&mut registry), 0);
        assert_eq!(
            registry.projects[root.as_ref()].status,
            LifecycleStatus::Active
        );
    }

    #[test]
    fn durable_outbox_is_applied_and_removed_after_snapshot() {
        let directory = tempdir().unwrap();
        let paths = Paths::from_root(directory.path().join("daemon"));
        paths.ensure().unwrap();
        let terminal = PublishEvent {
            project_root: "/gone/worktree".into(),
            main_root: Some("/repo".into()),
            project_name: Some("repo".into()),
            plan_title: None,
            seams_version: None,
            ts: Some(Utc.timestamp_opt(20, 0).unwrap()),
            kind: "terminal".into(),
            command: None,
            agent: None,
            seam: None,
            detail: serde_json::json!({"event":"cleanup", "summary":"final"}),
        };
        persistence::append_outbox(&paths.outbox, &paths.outbox_lock, &terminal, 1024 * 1024)
            .unwrap();
        let mut registry = Registry::default();
        assert_eq!(recover_outbox(&paths, &mut registry).unwrap(), 1);
        assert_eq!(
            registry.projects["/gone/worktree"].status,
            LifecycleStatus::Done
        );
        assert!(!paths.outbox.exists());
        assert!(paths.state.exists());
        assert_eq!(recover_outbox(&paths, &mut registry).unwrap(), 0);
    }

    #[test]
    fn backfills_seam_starts_from_the_event_log_only_where_provable() {
        let directory = tempdir().unwrap();
        let log = directory.path().join("events.jsonl");
        let event = |seam: &str, ts: i64, lane: &str| {
            format!(
                "{}\n",
                serde_json::to_string(&PublishEvent {
                    project_root: lane.into(),
                    main_root: Some(lane.into()),
                    project_name: None,
                    plan_title: None,
                    seams_version: None,
                    ts: Some(Utc.timestamp_opt(ts, 0).unwrap()),
                    kind: "command".into(),
                    command: Some("plan".into()),
                    agent: None,
                    seam: Some(seam.into()),
                    detail: serde_json::json!({}),
                })
                .unwrap()
            )
        };
        fs::write(
            &log,
            format!(
                "{}{}{}{}not json\n",
                event("0001", 4_000, "lane"),
                event("0001", 9_000, "lane"),
                // Same seam id in another lane must not leak across projects.
                event("0002", 1_000, "other"),
                // Predates the session that owns the seam.
                event("0003", 100, "lane"),
            ),
        )
        .unwrap();

        let mut registry = Registry::default();
        let mut project = initial(Path::new("/repo"))
            .projects
            .remove("/repo")
            .unwrap();
        project.session_started = Utc.timestamp_opt(3_000, 0).unwrap();
        let seam = |id: &str| crate::model::Seam {
            id: id.to_owned(),
            title: None,
            stage: "planning".into(),
            state: "in_flight".into(),
            display_status: None,
            tier: None,
            kind: None,
            commit: None,
            checklist: None,
            plan: None,
            report: None,
            first_seen: None,
            last_activity: Utc.timestamp_opt(9_000, 0).unwrap(),
        };
        let mut known = seam("0004");
        known.first_seen = Some(Utc.timestamp_opt(8_000, 0).unwrap());
        project.seams = vec![
            seam("0001"),
            seam("0002"),
            seam("0003"),
            known,
            seam("0005"),
        ];
        registry.projects.insert("lane".into(), project);

        // Only 0001 and 0003 are provable in this lane.
        assert_eq!(backfill_seam_starts(&log, &mut registry), 2);
        let seams = &registry.projects["lane"].seams;
        // Earliest, not latest, of the seam's own events.
        assert_eq!(
            seams[0].first_seen,
            Some(Utc.timestamp_opt(4_000, 0).unwrap())
        );
        // Another lane's event cannot supply this seam's start.
        assert_eq!(seams[1].first_seen, None);
        // Clamped forward to the owning session.
        assert_eq!(
            seams[2].first_seen,
            Some(Utc.timestamp_opt(3_000, 0).unwrap())
        );
        // An already-known start is never rewritten.
        assert_eq!(
            seams[3].first_seen,
            Some(Utc.timestamp_opt(8_000, 0).unwrap())
        );
        // No evidence left in the capped log: unknown, not zero.
        assert_eq!(seams[4].first_seen, None);
        // A second pass neither re-fills nor invents starts.
        assert_eq!(backfill_seam_starts(&log, &mut registry), 0);
    }

    #[test]
    fn parses_both_seam_argument_forms() {
        assert_eq!(seam_from_args("--seam 0002 -- x"), Some("0002".into()));
        assert_eq!(seam_from_args("--seam=7"), Some("7".into()));
        assert_eq!(seam_from_args("--slot c1"), None);
    }

    #[test]
    fn recognizes_terminal_set_spellings() {
        assert!(is_done_command("set", "done TRUE"));
        assert!(is_done_command("set", "done yes"));
        assert!(!is_done_command("set", "done false"));
        assert!(!is_done_command("get", "done true"));
    }
}
