use std::{collections::BTreeMap, path::Path};

use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::{
    inference::{infer_stage, normalize_stage},
    stages,
};

pub const RECENT_EVENTS_LIMIT: usize = 50;
pub const COMPLETED_SESSIONS_LIMIT: usize = 10;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PublishEvent {
    pub project_root: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub main_root: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub plan_title: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub project_name: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub seams_version: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub ts: Option<DateTime<Utc>>,
    pub kind: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub command: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub agent: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub seam: Option<String>,
    #[serde(default = "empty_object")]
    pub detail: Value,
}

fn empty_object() -> Value {
    Value::Object(serde_json::Map::new())
}

impl PublishEvent {
    pub fn validate(&self) -> Result<(), &'static str> {
        if self.project_root.trim().is_empty() {
            return Err("project_root must not be empty");
        }
        if self.kind.trim().is_empty() {
            return Err("kind must not be empty");
        }
        if !self.detail.is_object() {
            return Err("detail must be a JSON object");
        }
        Ok(())
    }

    pub fn timestamp(&self) -> DateTime<Utc> {
        self.ts.unwrap_or_else(Utc::now)
    }
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "lowercase")]
pub enum LifecycleStatus {
    Active,
    Idle,
    Cold,
    Done,
    Evicted,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct Registry {
    #[serde(default)]
    pub projects: BTreeMap<String, Project>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ApplyOutcome {
    pub lane: String,
    pub change: ProjectChange,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ProjectChange {
    Stale,
    NewProject {
        stage: String,
    },
    Stage {
        from: String,
        to: String,
    },
    Status {
        from: LifecycleStatus,
        to: LifecycleStatus,
    },
    Event {
        stage: String,
    },
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Project {
    pub id: String,
    pub name: String,
    pub first_seen: DateTime<Utc>,
    pub last_activity: DateTime<Utc>,
    pub session_started: DateTime<Utc>,
    pub status: LifecycleStatus,
    pub stage: String,
    pub column: String,
    pub worktree: String,
    pub project_root: String,
    /// The master plan's front-matter title: what this session is *for*, as
    /// opposed to which checkout it runs in. Absent until a master plan is
    /// configured, so a lane must still render without it.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub plan_title: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub seams_version: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub current_seam: Option<CurrentSeam>,
    #[serde(default)]
    pub seams: Vec<Seam>,
    #[serde(default)]
    pub recent_events: Vec<EventRecord>,
    #[serde(default)]
    pub counters: Counters,
    #[serde(default)]
    pub review_rounds: u64,
    pub stage_started: DateTime<Utc>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub git: Option<GitDetail>,
    #[serde(default)]
    pub completed_sessions: Vec<CompletedSession>,
    #[serde(default)]
    pub pulse: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CurrentSeam {
    pub id: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub title: Option<String>,
    pub stage: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Seam {
    pub id: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub title: Option<String>,
    pub stage: String,
    #[serde(default)]
    pub state: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub display_status: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub tier: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub kind: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub commit: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub checklist: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub plan: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub report: Option<String>,
    /// First time this daemon observed the seam. Optional because snapshots
    /// written before the field existed have none; `catchup::backfill_seam_starts`
    /// recovers what the event log still holds.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub first_seen: Option<DateTime<Utc>>,
    pub last_activity: DateTime<Utc>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EventRecord {
    pub ts: DateTime<Utc>,
    pub kind: String,
    pub summary: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub stage: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub command: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub agent: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub seam: Option<String>,
    #[serde(default)]
    pub detail: Value,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct Counters {
    #[serde(default)]
    pub events: u64,
    #[serde(default)]
    pub verifies: u64,
    #[serde(default)]
    pub records: u64,
    #[serde(default)]
    pub terminal: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CompletedSession {
    pub started: DateTime<Utc>,
    pub completed: DateTime<Utc>,
    pub final_stage: String,
    pub counters: Counters,
    pub seams: Vec<Seam>,
    #[serde(default)]
    pub summary: Value,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default, PartialEq, Eq)]
pub struct GitDetail {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub branch: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub upstream: Option<String>,
    #[serde(default)]
    pub ahead: u64,
    #[serde(default)]
    pub behind: u64,
    #[serde(default)]
    pub added: u64,
    #[serde(default)]
    pub removed: u64,
    #[serde(default)]
    pub files: Vec<GitFile>,
    pub refreshed_at: DateTime<Utc>,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default, PartialEq, Eq)]
pub struct GitFile {
    pub path: String,
    #[serde(default)]
    pub staged: bool,
    #[serde(default)]
    pub unstaged: bool,
    #[serde(default)]
    pub untracked: bool,
    #[serde(default)]
    pub added: u64,
    #[serde(default)]
    pub removed: u64,
}

impl Registry {
    pub fn apply(&mut self, event: PublishEvent) -> String {
        self.apply_with_change(event).lane
    }

    pub fn apply_with_change(&mut self, event: PublishEvent) -> ApplyOutcome {
        let now = event.timestamp();
        // One lane per checkout, keyed by the worktree, not the shared repo.
        // Keying by main_root collapsed every worktree of a repo into a single
        // lane: two concurrent SEAMS sessions (say .worktrees/gh-1146 and
        // .worktrees/gh-1223) alternated as last-writer-wins over one lane's
        // project_root/worktree/stage, and — worse — shared one `seams` vector
        // in which seam ids collide across issues, so each session's 0002
        // silently overwrote the other's. main_root still groups the lanes for
        // display; it must not identify them.
        let lane_id = event.project_root.clone();
        let group_root = event.main_root.as_deref().unwrap_or(&lane_id).to_owned();
        let previous = self
            .projects
            .get(&lane_id)
            .map(|project| (project.stage.clone(), project.status));
        let stage = infer_stage(&event).map(str::to_owned);
        if let Some(project) = self.projects.get_mut(&lane_id) {
            let stale = now < project.last_activity
                || (project.status == LifecycleStatus::Done
                    && event.kind != "terminal"
                    && now <= project.last_activity);
            if stale {
                let mut record = EventRecord::from_event(&event, None);
                if let Some(detail) = record.detail.as_object_mut() {
                    detail.insert("stale".into(), Value::Bool(true));
                }
                project.push_event(record);
                return ApplyOutcome {
                    lane: lane_id,
                    change: ProjectChange::Stale,
                };
            }
        }
        let project = self.projects.entry(lane_id.clone()).or_insert_with(|| {
            let initial_stage = stage.clone().unwrap_or_else(|| "scoping".to_owned());
            Project {
                id: lane_id.clone(),
                name: project_name(&event, &lane_id),
                first_seen: now,
                last_activity: now,
                session_started: now,
                status: LifecycleStatus::Active,
                column: stages::column_for(&initial_stage)
                    .unwrap_or("Planning")
                    .to_owned(),
                stage: initial_stage,
                worktree: worktree_label(&event.project_root, &group_root),
                project_root: event.project_root.clone(),
                plan_title: None,
                seams_version: event.seams_version.clone(),
                current_seam: None,
                seams: Vec::new(),
                recent_events: Vec::new(),
                counters: Counters::default(),
                review_rounds: 0,
                stage_started: now,
                git: None,
                completed_sessions: Vec::new(),
                pulse: true,
            }
        });

        // Only explicit terminal publishes finish the whole session. A
        // seam_end hook also infers stage=done, but it closes one seam card
        // while the project lane remains active for the next seam.
        let is_terminal = event.kind == "terminal";
        if project.status == LifecycleStatus::Done && !is_terminal {
            project.complete_and_restart(now);
        }

        project.name = event
            .project_name
            .clone()
            .unwrap_or_else(|| project.name.clone());
        if project.project_root != event.project_root {
            project.git = None;
        }
        project.project_root.clone_from(&event.project_root);
        project.worktree = worktree_label(&event.project_root, &group_root);
        // Only overwrite when this publish carries a title: most events are not
        // state snapshots, and a heartbeat must not blank the lane's subject.
        if let Some(title) = event
            .plan_title
            .as_deref()
            .map(str::trim)
            .filter(|title| !title.is_empty())
            .map(str::to_owned)
            .or_else(|| text_field(&event.detail, "plan_title"))
        {
            project.plan_title = Some(title);
        }
        if event.seams_version.is_some() {
            project.seams_version.clone_from(&event.seams_version);
        }
        project.last_activity = now;
        project.pulse = true;
        project.status = if is_terminal {
            LifecycleStatus::Done
        } else {
            LifecycleStatus::Active
        };

        if let Some(next_stage) = stage.as_deref() {
            if project.stage != next_stage {
                project.stage_started = now;
                if matches!(next_stage, "plan-review" | "report-reviewing") {
                    project.review_rounds = project.review_rounds.saturating_add(1);
                }
            }
            project.stage = next_stage.to_owned();
            project.column = stages::column_for(next_stage)
                .unwrap_or("Planning")
                .to_owned();
        }

        project.update_rich_detail(&event, now);
        project.update_seam(&event, stage.as_deref(), now);
        project.update_counters(&event, is_terminal);
        project.push_event(EventRecord::from_event(&event, stage));
        let change = match previous {
            None => ProjectChange::NewProject {
                stage: project.stage.clone(),
            },
            Some((from, _)) if from != project.stage => ProjectChange::Stage {
                from,
                to: project.stage.clone(),
            },
            Some((_, from)) if from != project.status => ProjectChange::Status {
                from,
                to: project.status,
            },
            Some(_) => ProjectChange::Event {
                stage: project.stage.clone(),
            },
        };
        ApplyOutcome {
            lane: lane_id,
            change,
        }
    }
}

#[derive(Default)]
struct SeamPatch {
    title: Option<String>,
    display_status: Option<String>,
    tier: Option<String>,
    kind: Option<String>,
    commit: Option<String>,
    checklist: Option<String>,
    plan: Option<String>,
    report: Option<String>,
}

impl Project {
    fn complete_and_restart(&mut self, now: DateTime<Utc>) {
        let summary = self
            .recent_events
            .iter()
            .filter(|event| {
                event.kind == "terminal"
                    && event.detail.get("stale").and_then(Value::as_bool) != Some(true)
            })
            .max_by_key(|event| event.ts)
            .or_else(|| self.recent_events.last())
            .map(|event| event.detail.clone())
            .unwrap_or_else(empty_object);
        self.completed_sessions.push(CompletedSession {
            started: self.session_started,
            completed: self.last_activity,
            final_stage: self.stage.clone(),
            counters: self.counters.clone(),
            seams: self.seams.clone(),
            summary,
        });
        if self.completed_sessions.len() > COMPLETED_SESSIONS_LIMIT {
            let excess = self.completed_sessions.len() - COMPLETED_SESSIONS_LIMIT;
            self.completed_sessions.drain(..excess);
        }
        self.session_started = now;
        self.counters = Counters::default();
        self.review_rounds = 0;
        self.seams.clear();
        self.current_seam = None;
        self.recent_events.clear();
        self.stage = "scoping".to_owned();
        self.column = "Planning".to_owned();
        self.stage_started = now;
        self.git = None;
    }

    fn update_rich_detail(&mut self, event: &PublishEvent, now: DateTime<Utc>) {
        if let Some(seams) = event.detail.get("seams").and_then(Value::as_array) {
            for value in seams {
                let Some(id) = value.get("id").and_then(Value::as_str) else {
                    continue;
                };
                let stage = value
                    .get("stage")
                    .and_then(Value::as_str)
                    .and_then(normalize_stage)
                    .unwrap_or("planning");
                let state = value.get("state").and_then(Value::as_str).unwrap_or(stage);
                let patch = SeamPatch {
                    title: text_field(value, "title"),
                    display_status: text_field(value, "display_status"),
                    tier: text_field(value, "tier"),
                    kind: text_field(value, "kind"),
                    commit: text_field(value, "commit"),
                    checklist: text_field(value, "checklist"),
                    plan: artifact_field(value, "plan"),
                    report: artifact_field(value, "report"),
                };
                let touch = event.seam.as_deref() == Some(id);
                upsert_seam(&mut self.seams, id, patch, stage, state, now, touch);
            }
        }
    }

    fn update_seam(&mut self, event: &PublishEvent, stage: Option<&str>, now: DateTime<Utc>) {
        let seam_id = event
            .seam
            .as_deref()
            .or_else(|| {
                event
                    .detail
                    .get("seam")
                    .and_then(|value| value.as_str().or_else(|| value.get("id")?.as_str()))
            })
            .or_else(|| {
                event
                    .detail
                    .get("current_seam")
                    .and_then(|value| value.get("id"))
                    .and_then(Value::as_str)
            });
        let Some(id) = seam_id else {
            return;
        };
        let seam_stage = stage.unwrap_or(&self.stage);
        let title = event
            .detail
            .get("title")
            .and_then(Value::as_str)
            .or_else(|| {
                event
                    .detail
                    .get("current_seam")
                    .and_then(|value| value.get("title"))
                    .and_then(Value::as_str)
            })
            .map(str::to_owned);
        let seam_state = if seam_stage == "done" {
            "shipped"
        } else {
            seam_stage
        };
        upsert_seam(
            &mut self.seams,
            id,
            SeamPatch {
                title: title.clone(),
                ..SeamPatch::default()
            },
            seam_stage,
            seam_state,
            now,
            true,
        );
        self.current_seam = Some(CurrentSeam {
            id: id.to_owned(),
            title,
            stage: seam_stage.to_owned(),
        });
    }

    fn update_counters(&mut self, event: &PublishEvent, terminal: bool) {
        self.counters.events = self.counters.events.saturating_add(1);
        // Rich state publishes and the eventual command-log publish describe
        // the same operation. The rich event arrives first; its older command
        // row is then rejected as stale. Command-only/catch-up publishers still
        // count when no rich event was available.
        let action = if event.kind == "state" {
            event.detail.get("event").and_then(Value::as_str)
        } else if event.kind == "command" {
            event.command.as_deref()
        } else {
            None
        };
        match action {
            Some("verify") => self.counters.verifies = self.counters.verifies.saturating_add(1),
            Some("record") => self.counters.records = self.counters.records.saturating_add(1),
            _ => {}
        }
        if terminal {
            self.counters.terminal = self.counters.terminal.saturating_add(1);
        }
    }

    fn push_event(&mut self, event: EventRecord) {
        self.recent_events.push(event);
        if self.recent_events.len() > RECENT_EVENTS_LIMIT {
            let excess = self.recent_events.len() - RECENT_EVENTS_LIMIT;
            self.recent_events.drain(..excess);
        }
    }
}

impl EventRecord {
    fn from_event(event: &PublishEvent, stage: Option<String>) -> Self {
        Self {
            ts: event.timestamp(),
            kind: event.kind.clone(),
            summary: event_summary(event),
            stage,
            command: event.command.clone(),
            agent: event.agent.clone(),
            seam: event.seam.clone(),
            detail: event.detail.clone(),
        }
    }
}

fn upsert_seam(
    seams: &mut Vec<Seam>,
    id: &str,
    patch: SeamPatch,
    stage: &str,
    state: &str,
    now: DateTime<Utc>,
    touch: bool,
) {
    if let Some(seam) = seams.iter_mut().find(|seam| seam.id == id) {
        apply_seam_patch(seam, patch);
        seam.stage = stage.to_owned();
        seam.state = state.to_owned();
        if touch {
            seam.last_activity = now;
        }
    } else {
        let mut seam = Seam {
            id: id.to_owned(),
            title: None,
            stage: stage.to_owned(),
            state: state.to_owned(),
            display_status: None,
            tier: None,
            kind: None,
            commit: None,
            checklist: None,
            plan: None,
            report: None,
            first_seen: Some(now),
            last_activity: now,
        };
        apply_seam_patch(&mut seam, patch);
        seams.push(seam);
    }
}

fn apply_seam_patch(seam: &mut Seam, patch: SeamPatch) {
    if patch.title.is_some() {
        seam.title = patch.title;
    }
    if patch.display_status.is_some() {
        seam.display_status = patch.display_status;
    }
    if patch.tier.is_some() {
        seam.tier = patch.tier;
    }
    if patch.kind.is_some() {
        seam.kind = patch.kind;
    }
    if patch.commit.is_some() {
        seam.commit = patch.commit;
    }
    if patch.checklist.is_some() {
        seam.checklist = patch.checklist;
    }
    if patch.plan.is_some() {
        seam.plan = patch.plan;
    }
    if patch.report.is_some() {
        seam.report = patch.report;
    }
}

fn text_field(value: &Value, key: &str) -> Option<String> {
    value
        .get(key)
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|value| !value.is_empty())
        .map(str::to_owned)
}

fn artifact_field(value: &Value, key: &str) -> Option<String> {
    text_field(value, key).filter(|value| value != "(none)" && value != "none")
}

fn event_summary(event: &PublishEvent) -> String {
    if let Some(summary) = event.detail.get("summary").and_then(Value::as_str) {
        return summary.to_owned();
    }
    if let Some(command) = &event.command {
        return format!("seams {command}");
    }
    if let Some(hook) = event.detail.get("event").and_then(Value::as_str) {
        return hook.replace('_', " ");
    }
    event.kind.clone()
}

fn project_name(event: &PublishEvent, lane_id: &str) -> String {
    event.project_name.clone().unwrap_or_else(|| {
        Path::new(lane_id)
            .file_name()
            .and_then(|name| name.to_str())
            .filter(|name| !name.is_empty())
            .unwrap_or(lane_id)
            .to_owned()
    })
}

fn worktree_label(project_root: &str, lane_id: &str) -> String {
    let project = Path::new(project_root);
    project
        .strip_prefix(Path::new(lane_id))
        .ok()
        .filter(|relative| !relative.as_os_str().is_empty())
        .map(|relative| relative.to_string_lossy().into_owned())
        .unwrap_or_else(|| project_root.to_owned())
}

#[cfg(test)]
mod tests {
    use chrono::TimeZone;
    use serde_json::json;

    use super::*;

    /// Lane identity is the worktree, so fixtures look up by project_root.
    const LANE: &str = "/repo/.worktrees/one";

    fn event(kind: &str, command: Option<&str>, ts: i64) -> PublishEvent {
        PublishEvent {
            project_root: "/repo/.worktrees/one".into(),
            main_root: Some("/repo".into()),
            project_name: Some("repo".into()),
            plan_title: None,
            seams_version: Some("1.2.3".into()),
            ts: Some(Utc.timestamp_opt(ts, 0).unwrap()),
            kind: kind.into(),
            command: command.map(str::to_owned),
            agent: None,
            seam: Some("s1".into()),
            detail: json!({}),
        }
    }

    /// Two SEAMS sessions in two worktrees of one repo are two lanes.
    ///
    /// Regression: the lane was keyed by main_root, so concurrent worktrees
    /// (.worktrees/gh-1146 and .worktrees/gh-1223 of the same checkout)
    /// collapsed into a single lane. Only one worktree was visible, its
    /// project_root/worktree/stage flipped on every publish, and both sessions
    /// shared one `seams` vector where ids collide across issues — so each
    /// session's seam 0002 silently overwrote the other's.
    /// The lane's subject comes from publish-level metadata, so it survives the
    /// ordinary traffic that carries no state snapshot (command heartbeats) and
    /// is not blanked by catch-up rows, which have no title to offer.
    #[test]
    fn plan_title_is_set_once_and_survives_untitled_publishes() {
        let mut registry = Registry::default();
        let mut titled = event("command", Some("state"), 10);
        titled.plan_title = Some("PII redaction v1".into());
        registry.apply(titled);
        assert_eq!(
            registry.projects[LANE].plan_title.as_deref(),
            Some("PII redaction v1")
        );

        // A later publish without a title must not clear it.
        registry.apply(event("command", Some("verify"), 11));
        assert_eq!(
            registry.projects[LANE].plan_title.as_deref(),
            Some("PII redaction v1"),
            "an untitled publish must not blank the lane's subject"
        );

        // A blank title is treated as absent rather than overwriting.
        let mut blank = event("command", Some("verify"), 12);
        blank.plan_title = Some("   ".into());
        registry.apply(blank);
        assert_eq!(
            registry.projects[LANE].plan_title.as_deref(),
            Some("PII redaction v1")
        );

        // A retitled plan wins.
        let mut retitled = event("command", Some("state"), 13);
        retitled.plan_title = Some("PII redaction v2".into());
        registry.apply(retitled);
        assert_eq!(
            registry.projects[LANE].plan_title.as_deref(),
            Some("PII redaction v2")
        );
    }

    #[test]
    fn concurrent_worktrees_of_one_repo_are_separate_lanes() {
        fn worktree_event(worktree: &str, seam: &str, ts: i64) -> PublishEvent {
            PublishEvent {
                project_root: format!("/repo/.worktrees/{worktree}"),
                main_root: Some("/repo".into()),
                project_name: Some("repo".into()),
                plan_title: None,
                seams_version: Some("1.2.3".into()),
                ts: Some(Utc.timestamp_opt(ts, 0).unwrap()),
                kind: "seam_start".into(),
                command: None,
                agent: None,
                seam: Some(seam.into()),
                detail: json!({}),
            }
        }

        let mut registry = Registry::default();
        // Both sessions publish a seam "0002" — the collision that used to lose data.
        registry.apply(worktree_event("gh-1146", "0002", 10));
        registry.apply(worktree_event("gh-1223", "0002", 11));
        registry.apply(worktree_event("gh-1146", "0003", 12));

        assert_eq!(registry.projects.len(), 2, "one lane per worktree");
        let one = &registry.projects["/repo/.worktrees/gh-1146"];
        let two = &registry.projects["/repo/.worktrees/gh-1223"];

        // Each lane keeps its own worktree identity instead of last-writer-wins.
        assert_eq!(one.worktree, ".worktrees/gh-1146");
        assert_eq!(two.worktree, ".worktrees/gh-1223");
        assert_eq!(one.project_root, "/repo/.worktrees/gh-1146");
        assert_eq!(two.project_root, "/repo/.worktrees/gh-1223");
        // main_root still groups them for display: same repo, same name.
        assert_eq!(one.name, "repo");
        assert_eq!(two.name, "repo");

        // The colliding id lives in both lanes rather than overwriting.
        assert_eq!(one.seams.len(), 2, "gh-1146 keeps 0002 and 0003");
        assert_eq!(two.seams.len(), 1, "gh-1223 keeps its own 0002");
        assert!(one.seams.iter().any(|seam| seam.id == "0002"));
        assert!(two.seams.iter().any(|seam| seam.id == "0002"));
    }

    #[test]
    fn applies_events_and_caps_recent_history() {
        let mut registry = Registry::default();
        for index in 0..60 {
            registry.apply(event("command", Some("verify"), index));
        }
        let project = &registry.projects[LANE];
        assert_eq!(project.stage, "verifying");
        assert_eq!(project.column, "Verifying");
        assert_eq!(project.counters.verifies, 60);
        assert_eq!(project.recent_events.len(), RECENT_EVENTS_LIMIT);
        assert_eq!(project.worktree, ".worktrees/one");
    }

    #[test]
    fn apply_reports_new_stage_event_and_stale_changes() {
        let mut registry = Registry::default();
        let first = registry.apply_with_change(event("command", Some("plan"), 1));
        assert_eq!(
            first.change,
            ProjectChange::NewProject {
                stage: "planning".into()
            }
        );

        let transition = registry.apply_with_change(event("command", Some("verify"), 2));
        assert_eq!(
            transition.change,
            ProjectChange::Stage {
                from: "planning".into(),
                to: "verifying".into()
            }
        );

        let same_stage = registry.apply_with_change(event("command", Some("verify"), 3));
        assert_eq!(
            same_stage.change,
            ProjectChange::Event {
                stage: "verifying".into()
            }
        );

        let stale = registry.apply_with_change(event("command", Some("plan"), 2));
        assert_eq!(stale.change, ProjectChange::Stale);
    }

    #[test]
    fn apply_reports_status_only_changes() {
        let mut registry = Registry::default();
        let mut seam_end = event("hook", None, 1);
        seam_end.detail = json!({"event":"seam_end"});
        registry.apply(seam_end);
        let terminal = registry.apply_with_change(event("terminal", Some("done"), 2));
        assert_eq!(
            terminal.change,
            ProjectChange::Status {
                from: LifecycleStatus::Active,
                to: LifecycleStatus::Done
            }
        );
    }

    #[test]
    fn nonterminal_after_done_starts_new_session() {
        let mut registry = Registry::default();
        registry.apply(event("command", Some("plan"), 1));
        registry.apply(event("terminal", Some("cleanup"), 2));
        registry.apply(event("command", Some("plan"), 3));
        let project = &registry.projects[LANE];
        assert_eq!(project.status, LifecycleStatus::Active);
        assert_eq!(project.completed_sessions.len(), 1);
        assert_eq!(project.completed_sessions[0].counters.events, 2);
        assert_eq!(project.counters.events, 1);
        assert_eq!(project.recent_events.len(), 1);
    }

    #[test]
    fn stale_command_cannot_reopen_terminal_session() {
        let mut registry = Registry::default();
        registry.apply(event("terminal", Some("done"), 10));
        registry.apply(event("command", Some("plan"), 9));
        registry.apply(event("command", Some("plan"), 10));
        let project = &registry.projects[LANE];
        assert_eq!(project.status, LifecycleStatus::Done);
        assert!(project.completed_sessions.is_empty());
        assert_eq!(project.recent_events.len(), 3);
        assert_eq!(project.recent_events[1].detail["stale"], true);
    }

    #[test]
    fn heartbeat_restarts_done_lane_in_planning() {
        let mut registry = Registry::default();
        registry.apply(event("terminal", Some("done"), 1));
        let mut heartbeat = event("heartbeat", None, 2);
        heartbeat.seam = None;
        registry.apply(heartbeat);
        let project = &registry.projects[LANE];
        assert_eq!(project.status, LifecycleStatus::Active);
        assert_eq!(project.stage, "scoping");
        assert_eq!(project.column, "Planning");
    }

    #[test]
    fn rich_and_stale_command_events_count_one_operation() {
        let mut registry = Registry::default();
        let mut rich = event("state", None, 2);
        rich.detail = json!({"event":"verify", "stage":"verifying"});
        registry.apply(rich);
        registry.apply(event("command", Some("verify"), 1));
        assert_eq!(registry.projects[LANE].counters.verifies, 1);
    }

    #[test]
    fn stale_event_does_not_replace_terminal_summary() {
        let mut registry = Registry::default();
        let mut terminal = event("terminal", Some("done"), 10);
        terminal.detail = json!({"summary":"FINAL"});
        registry.apply(terminal);
        let mut stale = event("terminal", Some("done"), 9);
        stale.detail = json!({"summary":"OLD"});
        registry.apply(stale);
        let mut heartbeat = event("heartbeat", None, 11);
        heartbeat.seam = None;
        registry.apply(heartbeat);
        assert_eq!(
            registry.projects[LANE].completed_sessions[0].summary["summary"],
            "FINAL"
        );
    }

    #[test]
    fn completed_sessions_are_bounded() {
        let mut registry = Registry::default();
        for index in 0..15 {
            registry.apply(event("terminal", Some("done"), index * 2));
            registry.apply(event("command", Some("plan"), index * 2 + 1));
        }
        assert_eq!(
            registry.projects[LANE].completed_sessions.len(),
            COMPLETED_SESSIONS_LIMIT
        );
    }

    #[test]
    fn repeated_terminal_does_not_start_session() {
        let mut registry = Registry::default();
        registry.apply(event("terminal", Some("done"), 1));
        registry.apply(event("terminal", Some("cleanup"), 2));
        let project = &registry.projects[LANE];
        assert!(project.completed_sessions.is_empty());
        assert_eq!(project.counters.terminal, 2);
    }

    #[test]
    fn seam_end_closes_card_without_finishing_session() {
        let mut value = event("hook", None, 1);
        value.detail = json!({"event":"seam_end", "stage":"fresh_seam"});
        let mut registry = Registry::default();
        registry.apply(value);
        let project = &registry.projects[LANE];
        assert_eq!(project.status, LifecycleStatus::Active);
        assert_eq!(project.stage, "done");
        assert_eq!(project.seams[0].state, "shipped");
        assert!(project.completed_sessions.is_empty());
    }

    #[test]
    fn rich_seam_data_is_merged() {
        let mut value = event("state", None, 1);
        value.detail = json!({
            "seams": [{
                "id": "s2",
                "title": "API",
                "stage": "implementing",
                "state": "active",
                "display_status": "implementation active",
                "tier": "2",
                "kind": "implementation",
                "commit": "abc123",
                "checklist": "CH-002",
                "plan": ".seams/demo/2-api-plan.md",
                "report": ".seams/demo/2-api-report.md"
            }]
        });
        value.seam = None;
        let mut registry = Registry::default();
        registry.apply(value);
        let seam = &registry.projects[LANE].seams[0];
        assert_eq!(seam.title.as_deref(), Some("API"));
        assert_eq!(
            seam.display_status.as_deref(),
            Some("implementation active")
        );
        assert_eq!(seam.tier.as_deref(), Some("2"));
        assert_eq!(seam.kind.as_deref(), Some("implementation"));
        assert_eq!(seam.commit.as_deref(), Some("abc123"));
        assert_eq!(seam.checklist.as_deref(), Some("CH-002"));
        assert_eq!(seam.plan.as_deref(), Some(".seams/demo/2-api-plan.md"));
        assert_eq!(seam.report.as_deref(), Some(".seams/demo/2-api-report.md"));
    }
}
