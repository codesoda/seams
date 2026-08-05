use std::{
    fs::{self, File, OpenOptions},
    io::Write,
    net::{Ipv4Addr, SocketAddrV4},
    time::Duration,
};

use anyhow::{Context, Result};
use fs2::FileExt;
use tokio::sync::mpsc;

use crate::{
    api::{self, AppState},
    config::{Config, Paths},
    persistence, retention,
};

pub async fn run_foreground(paths: Paths, requested_port: u16, open_ui: bool) -> Result<()> {
    paths.ensure()?;
    let Some(_lock) = acquire_lock(&paths)? else {
        return Ok(());
    };

    let listener =
        tokio::net::TcpListener::bind(SocketAddrV4::new(Ipv4Addr::LOCALHOST, requested_port))
            .await
            .with_context(|| format!("bind 127.0.0.1:{requested_port}"))?;
    let port = listener.local_addr()?.port();
    let config = Config::load(&paths)?;
    let mut registry = persistence::load_snapshot(&paths.state)?;
    let recovered_outbox = crate::catchup::recover_outbox(&paths, &mut registry)?;
    let recovered_commands = crate::catchup::recover(&mut registry);
    let backfilled_seams = crate::catchup::backfill_seam_starts(&paths.events, &mut registry);
    retention::refresh(&mut registry, &config.retention, chrono::Utc::now());
    if recovered_outbox + recovered_commands + backfilled_seams > 0 {
        persistence::save_snapshot(&paths.state, &registry)?;
    }
    fs::write(&paths.pid, format!("{}\n", std::process::id()))?;
    fs::write(&paths.port, format!("{port}\n"))?;
    let (persist_tx, persist_rx) = mpsc::channel(32);
    let state = AppState::new(registry, config.clone(), paths.clone(), port, persist_tx);
    let persistence_task = tokio::spawn(persistence_worker(state.clone(), persist_rx));
    let retention_task = tokio::spawn(retention_worker(state.clone()));
    let outbox_task = tokio::spawn(outbox_worker(state.clone()));

    log_line(
        &paths,
        &format!(
            "started pid={} port={port} recovered_outbox={recovered_outbox} recovered_commands={recovered_commands} backfilled_seams={backfilled_seams}",
            std::process::id()
        ),
    );
    if open_ui && let Err(error) = crate::browser::open_ui(port) {
        let message = format!(
            "could not open web UI at {}: {error:#}",
            crate::browser::ui_url(port)
        );
        log_line(&paths, &message);
        eprintln!("seamsd: warning: {message}");
    }
    let application = api::router(state.clone());
    let shutdown_state = state.clone();
    let result = axum::serve(listener, application)
        .with_graceful_shutdown(async move {
            shutdown_signal().await;
            // Long-lived SSE responses must be told to finish before Axum can
            // complete graceful shutdown.
            shutdown_state.shutdown();
        })
        .await;

    retention_task.abort();
    let _ = retention_task.await;
    outbox_task.abort();
    let _ = outbox_task.await;
    persistence_task.abort();
    let _ = persistence_task.await;
    let save_result = {
        let registry = state.registry.read().await;
        persistence::save_snapshot(&paths.state, &registry)
    };
    cleanup_discovery(&paths);
    log_line(&paths, "stopped");
    save_result?;
    result.context("HTTP server")
}

async fn persistence_worker(state: AppState, mut receiver: mpsc::Receiver<()>) {
    let debounce = Duration::from_millis(state.config.retention.snapshot_debounce_ms);
    while receiver.recv().await.is_some() {
        loop {
            match tokio::time::timeout(debounce, receiver.recv()).await {
                Ok(Some(())) => continue,
                Ok(None) => return,
                Err(_) => break,
            }
        }
        let registry = state.registry.read().await;
        if let Err(error) = persistence::save_snapshot(&state.paths.state, &registry) {
            log_line(&state.paths, &format!("snapshot error: {error:#}"));
        }
    }
}

async fn outbox_worker(state: AppState) {
    let mut interval = tokio::time::interval(Duration::from_millis(250));
    interval.tick().await;
    loop {
        interval.tick().await;
        let paths = state.paths.clone();
        let claimed =
            tokio::task::spawn_blocking(move || crate::catchup::claim_outbox(&paths)).await;
        let batch = match claimed {
            Ok(Ok(Some(batch))) => batch,
            Ok(Ok(None)) => continue,
            Ok(Err(error)) => {
                log_line(&state.paths, &format!("outbox claim error: {error:#}"));
                continue;
            }
            Err(error) => {
                log_line(&state.paths, &format!("outbox task error: {error}"));
                continue;
            }
        };
        let (recovered, snapshot) = {
            let mut registry = state.registry.write().await;
            let recovered = crate::catchup::apply_outbox_events(&mut registry, batch.events);
            (recovered, registry.clone())
        };
        let state_path = state.paths.state.clone();
        let processing = batch.processing;
        let saved = tokio::task::spawn_blocking(move || {
            persistence::save_snapshot(&state_path, &snapshot)?;
            fs::remove_file(processing)?;
            Ok::<(), anyhow::Error>(())
        })
        .await;
        match saved {
            Ok(Ok(())) if recovered > 0 => state.changed("*"),
            Ok(Ok(())) => {}
            Ok(Err(error)) => log_line(&state.paths, &format!("outbox save error: {error:#}")),
            Err(error) => log_line(&state.paths, &format!("outbox save task error: {error}")),
        }
    }
}

async fn retention_worker(state: AppState) {
    let mut interval = tokio::time::interval(Duration::from_secs(30));
    interval.tick().await;
    loop {
        interval.tick().await;
        let mut registry = state.registry.write().await;
        if retention::refresh(&mut registry, &state.config.retention, chrono::Utc::now()) {
            drop(registry);
            state.changed("*");
        }
    }
}

fn acquire_lock(paths: &Paths) -> Result<Option<File>> {
    let file = OpenOptions::new()
        .create(true)
        .truncate(false)
        .read(true)
        .write(true)
        .open(&paths.lock)?;
    match FileExt::try_lock_exclusive(&file) {
        Ok(()) => Ok(Some(file)),
        Err(error) if error.kind() == std::io::ErrorKind::WouldBlock => Ok(None),
        Err(error) => Err(error).context("lock daemon lock file"),
    }
}

pub fn is_running(paths: &Paths) -> Result<bool> {
    paths.ensure()?;
    let file = OpenOptions::new()
        .create(true)
        .truncate(false)
        .read(true)
        .write(true)
        .open(&paths.lock)?;
    match FileExt::try_lock_exclusive(&file) {
        Ok(()) => {
            FileExt::unlock(&file)?;
            Ok(false)
        }
        Err(error) if error.kind() == std::io::ErrorKind::WouldBlock => Ok(true),
        Err(error) => Err(error).context("inspect daemon lock file"),
    }
}

pub fn cleanup_discovery(paths: &Paths) {
    let _ = fs::remove_file(&paths.pid);
    let _ = fs::remove_file(&paths.port);
}

pub fn log_line(paths: &Paths, message: &str) {
    if let Ok(mut log) = OpenOptions::new()
        .create(true)
        .append(true)
        .open(&paths.log)
    {
        let _ = writeln!(log, "{} {message}", chrono::Utc::now().to_rfc3339());
    }
}

async fn shutdown_signal() {
    #[cfg(unix)]
    {
        let mut terminate =
            tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())
                .expect("install SIGTERM handler");
        tokio::select! {
            _ = tokio::signal::ctrl_c() => {},
            _ = terminate.recv() => {},
        }
    }
    #[cfg(not(unix))]
    {
        let _ = tokio::signal::ctrl_c().await;
    }
}
