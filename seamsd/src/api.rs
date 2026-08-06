use std::{
    collections::{BTreeMap, HashMap},
    convert::Infallible,
    sync::{Arc, Mutex},
    time::{Duration, Instant},
};

use async_stream::stream;
use axum::{
    Json, Router,
    extract::{DefaultBodyLimit, Query, State},
    http::{StatusCode, header},
    response::{
        IntoResponse, Response, Sse,
        sse::{Event, KeepAlive},
    },
    routing::{get, post},
};
use chrono::Utc;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use tokio::sync::{Mutex as AsyncMutex, RwLock, Semaphore, broadcast, mpsc, watch};

use crate::{
    artifacts,
    config::{Config, Paths},
    git,
    model::{LifecycleStatus, Project, PublishEvent, Registry},
    persistence, retention, sound, stages,
};

const GIT_DEBOUNCE: Duration = Duration::from_millis(500);

#[derive(Clone)]
pub struct AppState {
    pub registry: Arc<RwLock<Registry>>,
    pub config: Config,
    pub paths: Paths,
    pub started: Instant,
    pub port: u16,
    updates: broadcast::Sender<String>,
    persist: mpsc::Sender<()>,
    git_last_requested: Arc<Mutex<HashMap<String, Instant>>>,
    git_limit: Arc<Semaphore>,
    event_archive: Arc<AsyncMutex<()>>,
    sound: sound::SoundPlayer,
    shutdown: watch::Sender<bool>,
}

impl AppState {
    pub fn new(
        registry: Registry,
        config: Config,
        paths: Paths,
        port: u16,
        persist: mpsc::Sender<()>,
    ) -> Self {
        let (updates, _) = broadcast::channel(128);
        let (shutdown, _) = watch::channel(false);
        let sound = sound::SoundPlayer::new(config.sound.clone(), paths.clone());
        Self {
            registry: Arc::new(RwLock::new(registry)),
            config,
            paths,
            started: Instant::now(),
            port,
            updates,
            persist,
            git_last_requested: Arc::new(Mutex::new(HashMap::new())),
            git_limit: Arc::new(Semaphore::new(4)),
            event_archive: Arc::new(AsyncMutex::new(())),
            sound,
            shutdown,
        }
    }

    fn request_git_refresh(&self, lane: &str, worktree: &str) -> bool {
        let mut requests = self
            .git_last_requested
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner);
        let now = Instant::now();
        let key = format!("{lane}\0{worktree}");
        if requests
            .get(&key)
            .is_some_and(|last| now.duration_since(*last) < GIT_DEBOUNCE)
        {
            return false;
        }
        requests.insert(key, now);
        true
    }

    pub(crate) fn changed(&self, lane: &str) {
        let payload = serde_json::json!({"type": "reload", "project": lane}).to_string();
        let _ = self.updates.send(payload);
        let _ = self.persist.try_send(());
    }

    pub(crate) fn shutdown(&self) {
        let _ = self.shutdown.send(true);
    }
}

pub fn router(state: AppState) -> Router {
    Router::new()
        .route("/", get(index))
        .route("/app.css", get(css))
        .route("/app.js", get(javascript))
        .route("/api/publish", post(publish))
        .route("/api/projects", get(projects))
        .route("/api/artifact", get(artifact))
        .route("/api/events", get(events))
        .route("/api/stages", get(stage_table))
        .route("/api/status", get(status))
        .layer(DefaultBodyLimit::max(256 * 1024))
        .with_state(state)
}

async fn index() -> Response {
    asset(
        "text/html; charset=utf-8",
        include_str!("assets/index.html"),
    )
}

async fn css() -> Response {
    asset("text/css; charset=utf-8", include_str!("assets/app.css"))
}

async fn javascript() -> Response {
    asset(
        "text/javascript; charset=utf-8",
        include_str!("assets/app.js"),
    )
}

fn asset(content_type: &'static str, body: &'static str) -> Response {
    (
        [
            (header::CONTENT_TYPE, content_type),
            (header::CACHE_CONTROL, "no-store"),
        ],
        body,
    )
        .into_response()
}

async fn publish(
    State(state): State<AppState>,
    Json(mut event): Json<PublishEvent>,
) -> Result<impl IntoResponse, (StatusCode, String)> {
    event
        .validate()
        .map_err(|message| (StatusCode::BAD_REQUEST, message.to_owned()))?;
    let received_at = Utc::now();
    if event
        .ts
        .is_some_and(|published| published > received_at + chrono::Duration::minutes(5))
    {
        if let Some(detail) = event.detail.as_object_mut() {
            detail.insert(
                "publisher_ts".into(),
                Value::String(event.ts.expect("timestamp was Some").to_rfc3339()),
            );
            detail.insert("timestamp_clamped".into(), Value::Bool(true));
        }
        event.ts = Some(received_at);
    }
    if event.main_root.is_none() {
        let worktree = event.project_root.clone();
        event.main_root = Some(
            tokio::task::spawn_blocking(move || git::resolve_main_root(&worktree))
                .await
                .map_err(internal_error)?,
        );
    }

    // Archive writes and cap/rename are one serialized operation. The archive
    // is diagnostic: a disk error is logged but must not drop the live event.
    let archived = event.clone();
    let event_path = state.paths.events.clone();
    let max_bytes = state.config.retention.events_max_bytes();
    let archive_guard = state.event_archive.lock().await;
    let archive_result = tokio::task::spawn_blocking(move || {
        persistence::append_event(&event_path, &archived, max_bytes)
    })
    .await;
    drop(archive_guard);
    match archive_result {
        Ok(Ok(())) => {}
        Ok(Err(error)) => {
            crate::daemon::log_line(&state.paths, &format!("event archive error: {error:#}"))
        }
        Err(error) => {
            crate::daemon::log_line(&state.paths, &format!("event archive task error: {error}"))
        }
    }

    let (lane, change, should_read_git, worktree) = {
        let mut registry = state.registry.write().await;
        let outcome = registry.apply_with_change(event);
        let project = &registry.projects[&outcome.lane];
        let worktree = project.project_root.clone();
        let should_read_git = state.request_git_refresh(&outcome.lane, &worktree);
        (outcome.lane, outcome.change, should_read_git, worktree)
    };
    state.sound.notify(&change);
    state.changed(&lane);

    if should_read_git {
        let git_state = state.clone();
        let git_lane = lane.clone();
        tokio::spawn(async move {
            let Ok(_permit) = git_state.git_limit.clone().acquire_owned().await else {
                return;
            };
            let read_worktree = worktree.clone();
            let detail = tokio::task::spawn_blocking(move || git::read_detail(&read_worktree))
                .await
                .ok()
                .flatten();
            if let Some(detail) = detail {
                let mut registry = git_state.registry.write().await;
                if let Some(project) = registry.projects.get_mut(&git_lane)
                    && project.project_root == worktree
                {
                    project.git = Some(detail);
                    drop(registry);
                    git_state.changed(&git_lane);
                }
            }
        });
    }

    Ok((StatusCode::ACCEPTED, Json(serde_json::json!({"ok": true}))))
}

#[derive(Debug, Deserialize)]
struct ArtifactQuery {
    project: String,
    seam: String,
    path: String,
}

async fn artifact(
    State(state): State<AppState>,
    Query(query): Query<ArtifactQuery>,
) -> Result<Json<artifacts::ArtifactContent>, (StatusCode, String)> {
    let project = state
        .registry
        .read()
        .await
        .projects
        .get(&query.project)
        .cloned()
        .ok_or((StatusCode::NOT_FOUND, "unknown project".to_owned()))?;
    let seam = query.seam;
    let path = query.path;
    let result = tokio::task::spawn_blocking(move || artifacts::read(&project, &seam, &path))
        .await
        .map_err(internal_error)?;
    result.map(Json).map_err(|error| match error {
        artifacts::ArtifactError::UnknownProjectOrSeam | artifacts::ArtifactError::NotFound => {
            (StatusCode::NOT_FOUND, "artifact not found".to_owned())
        }
        artifacts::ArtifactError::NotAllowed | artifacts::ArtifactError::InvalidPath => (
            StatusCode::FORBIDDEN,
            "artifact path is not allowed".to_owned(),
        ),
        artifacts::ArtifactError::ReadFailed => (
            StatusCode::INTERNAL_SERVER_ERROR,
            "artifact could not be read".to_owned(),
        ),
    })
}

#[derive(Debug, Deserialize, Default)]
struct ProjectsQuery {
    #[serde(default)]
    all: bool,
}

#[derive(Debug, Serialize)]
struct ProjectsResponse {
    generated_at: chrono::DateTime<Utc>,
    projects: BTreeMap<String, Project>,
}

async fn projects(
    State(state): State<AppState>,
    Query(query): Query<ProjectsQuery>,
) -> Json<ProjectsResponse> {
    let mut registry = state.registry.write().await;
    if retention::refresh(&mut registry, &state.config.retention, Utc::now()) {
        let _ = state.persist.try_send(());
    }
    let projects = registry
        .projects
        .iter()
        .filter(|(_, project)| query.all || project.status != LifecycleStatus::Evicted)
        .map(|(id, project)| (id.clone(), project.clone()))
        .collect();
    Json(ProjectsResponse {
        generated_at: Utc::now(),
        projects,
    })
}

async fn stage_table() -> Json<stages::StageTable> {
    Json(stages::table())
}

#[derive(Debug, Serialize, Deserialize)]
pub struct StatusResponse {
    pub running: bool,
    pub pid: u32,
    pub port: u16,
    pub uptime_secs: u64,
    pub active_projects: usize,
    pub url: String,
}

async fn status(State(state): State<AppState>) -> Json<StatusResponse> {
    let registry = state.registry.read().await;
    let active_projects = registry
        .projects
        .values()
        .filter(|project| project.status == LifecycleStatus::Active)
        .count();
    Json(StatusResponse {
        running: true,
        pid: std::process::id(),
        port: state.port,
        uptime_secs: state.started.elapsed().as_secs(),
        active_projects,
        url: format!("http://127.0.0.1:{}", state.port),
    })
}

async fn events(
    State(state): State<AppState>,
) -> Sse<impl futures_core::Stream<Item = Result<Event, Infallible>>> {
    let mut receiver = state.updates.subscribe();
    let mut shutdown = state.shutdown.subscribe();
    let output = stream! {
        yield Ok(Event::default().event("ready").data("reload"));
        loop {
            if *shutdown.borrow() {
                break;
            }
            tokio::select! {
                result = shutdown.changed() => {
                    if result.is_err() || *shutdown.borrow() {
                        break;
                    }
                }
                result = receiver.recv() => match result {
                    Ok(message) => yield Ok(Event::default().event("reload").data(message)),
                    Err(broadcast::error::RecvError::Lagged(_)) => {
                        yield Ok(Event::default().event("reload").data("reload"));
                    }
                    Err(broadcast::error::RecvError::Closed) => break,
                }
            }
        }
    };
    Sse::new(output).keep_alive(KeepAlive::new().interval(Duration::from_secs(15)))
}

fn internal_error(error: impl std::fmt::Display) -> (StatusCode, String) {
    (StatusCode::INTERNAL_SERVER_ERROR, error.to_string())
}

#[cfg(test)]
mod tests {
    use axum::{
        body::{Body, to_bytes},
        http::Request,
    };
    use serde_json::Value;
    use tempfile::tempdir;
    use tower::ServiceExt;

    use super::*;

    fn test_app() -> (Router, AppState) {
        let directory = tempdir().unwrap().keep();
        let paths = Paths::from_root(directory);
        paths.ensure().unwrap();
        let (persist, _receiver) = mpsc::channel(4);
        let state = AppState::new(Registry::default(), Config::default(), paths, 1234, persist);
        (router(state.clone()), state)
    }

    #[tokio::test]
    async fn embedded_assets_are_not_cached_across_daemon_upgrades() {
        let (app, _) = test_app();
        let response = app
            .oneshot(Request::get("/app.js").body(Body::empty()).unwrap())
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::OK);
        assert_eq!(response.headers()[header::CACHE_CONTROL], "no-store");
    }

    #[tokio::test]
    async fn publish_and_fetch_project() {
        let (app, _) = test_app();
        let request = Request::builder()
            .method("POST")
            .uri("/api/publish")
            .header("content-type", "application/json")
            .body(Body::from(
                serde_json::json!({
                    "project_root": "/missing/worktree",
                    "main_root": "/repo",
                    "kind": "command",
                    "command": "verify",
                    "seam": "s1"
                })
                .to_string(),
            ))
            .unwrap();
        let response = app.clone().oneshot(request).await.unwrap();
        assert_eq!(response.status(), StatusCode::ACCEPTED);

        let response = app
            .oneshot(Request::get("/api/projects").body(Body::empty()).unwrap())
            .await
            .unwrap();
        let body = to_bytes(response.into_body(), 1024 * 1024).await.unwrap();
        let value: Value = serde_json::from_slice(&body).unwrap();
        assert_eq!(value["projects"]["/missing/worktree"]["stage"], "verifying");
    }

    #[tokio::test]
    async fn artifact_endpoint_reads_only_seam_linked_files() {
        let (app, state) = test_app();
        let checkout = tempdir().unwrap();
        std::fs::write(checkout.path().join("plan.md"), "# Inspectable plan\n").unwrap();
        std::fs::write(checkout.path().join("secret.md"), "secret\n").unwrap();
        state.registry.write().await.apply(PublishEvent {
            project_root: checkout.path().to_string_lossy().into_owned(),
            main_root: Some(checkout.path().to_string_lossy().into_owned()),
            project_name: Some("inspectable".into()),
            plan_title: None,
            seams_version: None,
            ts: Some(Utc::now()),
            kind: "state".into(),
            command: None,
            agent: None,
            seam: Some("s1".into()),
            detail: serde_json::json!({
                "stage": "planning",
                "seams": [{
                    "id": "s1",
                    "stage": "planning",
                    "state": "in_flight",
                    "plan": "plan.md",
                    "report": "(none)"
                }]
            }),
        });
        let project = checkout.path().to_string_lossy();
        let allowed = app
            .clone()
            .oneshot(
                Request::get(format!(
                    "/api/artifact?project={project}&seam=s1&path=plan.md"
                ))
                .body(Body::empty())
                .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(allowed.status(), StatusCode::OK);
        let body = to_bytes(allowed.into_body(), 1024 * 1024).await.unwrap();
        let value: Value = serde_json::from_slice(&body).unwrap();
        assert_eq!(value["content"], "# Inspectable plan\n");

        let denied = app
            .oneshot(
                Request::get(format!(
                    "/api/artifact?project={project}&seam=s1&path=secret.md"
                ))
                .body(Body::empty())
                .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(denied.status(), StatusCode::FORBIDDEN);
    }

    #[tokio::test]
    async fn concurrent_publishes_keep_archive_valid_and_live() {
        let (app, state) = test_app();
        let mut tasks = tokio::task::JoinSet::new();
        for index in 0..32 {
            let app = app.clone();
            tasks.spawn(async move {
                let body = serde_json::json!({
                    "project_root": "/missing/worktree",
                    "main_root": "/repo",
                    "kind": "command",
                    "command": "verify",
                    "seam": format!("s{index}")
                });
                app.oneshot(
                    Request::post("/api/publish")
                        .header("content-type", "application/json")
                        .body(Body::from(body.to_string()))
                        .unwrap(),
                )
                .await
                .unwrap()
                .status()
            });
        }
        while let Some(status) = tasks.join_next().await {
            assert_eq!(status.unwrap(), StatusCode::ACCEPTED);
        }
        let archive = std::fs::read_to_string(&state.paths.events).unwrap();
        assert_eq!(archive.lines().count(), 32);
        for line in archive.lines() {
            serde_json::from_str::<PublishEvent>(line).unwrap();
        }
        assert_eq!(
            state.registry.read().await.projects["/missing/worktree"]
                .counters
                .events,
            32
        );
    }

    #[tokio::test]
    async fn stages_endpoint_is_the_rust_mapping_table() {
        let (app, _) = test_app();
        let response = app
            .oneshot(Request::get("/api/stages").body(Body::empty()).unwrap())
            .await
            .unwrap();
        let body = to_bytes(response.into_body(), 1024 * 1024).await.unwrap();
        let value: Value = serde_json::from_slice(&body).unwrap();
        assert_eq!(value["columns"].as_array().unwrap().len(), 6);
        assert_eq!(
            value["stages"].as_array().unwrap().len(),
            stages::STAGE_MAPPING.len()
        );
    }

    #[tokio::test]
    async fn default_projects_omits_evicted_but_all_includes_it() {
        let (app, state) = test_app();
        let mut registry = state.registry.write().await;
        registry.apply(PublishEvent {
            project_root: "/repo".into(),
            main_root: Some("/repo".into()),
            project_name: None,
            plan_title: None,
            seams_version: None,
            ts: Some(Utc::now()),
            kind: "command".into(),
            command: Some("plan".into()),
            agent: None,
            seam: None,
            detail: serde_json::json!({}),
        });
        registry.projects.get_mut("/repo").unwrap().status = LifecycleStatus::Evicted;
        drop(registry);

        let regular = app
            .clone()
            .oneshot(Request::get("/api/projects").body(Body::empty()).unwrap())
            .await
            .unwrap();
        let regular: Value =
            serde_json::from_slice(&to_bytes(regular.into_body(), 1024 * 1024).await.unwrap())
                .unwrap();
        assert_eq!(regular["projects"].as_object().unwrap().len(), 0);

        let all = app
            .oneshot(
                Request::get("/api/projects?all=true")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        let all: Value =
            serde_json::from_slice(&to_bytes(all.into_body(), 1024 * 1024).await.unwrap()).unwrap();
        assert_eq!(all["projects"].as_object().unwrap().len(), 1);
    }
}
