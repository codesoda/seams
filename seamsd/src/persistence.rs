use std::{
    fs::{self, File, OpenOptions},
    io::{BufRead, BufReader, Write},
    path::Path,
};

use anyhow::{Context, Result};
use fs2::FileExt;

use crate::model::{PublishEvent, Registry};

pub fn load_snapshot(path: &Path) -> Result<Registry> {
    match fs::read(path) {
        Ok(bytes) => serde_json::from_slice(&bytes)
            .with_context(|| format!("parse snapshot {}", path.display())),
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => Ok(Registry::default()),
        Err(error) => Err(error).with_context(|| format!("read snapshot {}", path.display())),
    }
}

pub fn save_snapshot(path: &Path, registry: &Registry) -> Result<()> {
    let parent = path.parent().context("snapshot path has no parent")?;
    fs::create_dir_all(parent).with_context(|| format!("create {}", parent.display()))?;
    let temp = path.with_extension("json.tmp");
    let bytes = serde_json::to_vec_pretty(registry).context("serialize registry")?;
    {
        let mut file = OpenOptions::new()
            .create(true)
            .truncate(true)
            .write(true)
            .open(&temp)
            .with_context(|| format!("open {}", temp.display()))?;
        file.write_all(&bytes)?;
        file.write_all(b"\n")?;
        file.sync_all()?;
    }
    fs::rename(&temp, path)
        .with_context(|| format!("rename {} to {}", temp.display(), path.display()))?;
    sync_parent(parent);
    Ok(())
}

pub fn append_outbox(
    path: &Path,
    lock_path: &Path,
    event: &PublishEvent,
    max_bytes: u64,
) -> Result<()> {
    let lock = OpenOptions::new()
        .create(true)
        .truncate(false)
        .read(true)
        .write(true)
        .open(lock_path)?;
    FileExt::lock_exclusive(&lock)?;
    let result = append_event(path, event, max_bytes);
    let unlock_result = FileExt::unlock(&lock);
    result?;
    unlock_result?;
    Ok(())
}

pub fn append_event(path: &Path, event: &PublishEvent, max_bytes: u64) -> Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let mut file = OpenOptions::new().create(true).append(true).open(path)?;
    serde_json::to_writer(&mut file, event)?;
    file.write_all(b"\n")?;
    file.flush()?;
    drop(file);
    cap_jsonl(path, max_bytes)
}

fn cap_jsonl(path: &Path, max_bytes: u64) -> Result<()> {
    let size = fs::metadata(path)?.len();
    if size <= max_bytes {
        return Ok(());
    }
    if max_bytes == 0 {
        File::create(path)?;
        return Ok(());
    }

    let file = File::open(path)?;
    let mut lines = Vec::new();
    let mut kept_bytes = 0_u64;
    for line in BufReader::new(file).lines() {
        let line = line?;
        kept_bytes = kept_bytes.saturating_add(line.len() as u64 + 1);
        lines.push(line);
    }
    while kept_bytes > max_bytes && !lines.is_empty() {
        kept_bytes = kept_bytes.saturating_sub(lines[0].len() as u64 + 1);
        lines.remove(0);
    }

    let temp = path.with_extension("jsonl.tmp");
    {
        let mut output = File::create(&temp)?;
        for line in lines {
            writeln!(output, "{line}")?;
        }
        output.sync_all()?;
    }
    fs::rename(temp, path)?;
    Ok(())
}

#[cfg(unix)]
fn sync_parent(parent: &Path) {
    if let Ok(directory) = File::open(parent) {
        let _ = directory.sync_all();
    }
}

#[cfg(not(unix))]
fn sync_parent(_parent: &Path) {}

#[cfg(test)]
mod tests {
    use chrono::Utc;
    use tempfile::tempdir;

    use super::*;

    fn event(command: &str) -> PublishEvent {
        PublishEvent {
            project_root: "/repo".into(),
            main_root: Some("/repo".into()),
            project_name: None,
            plan_title: None,
            seams_version: None,
            ts: Some(Utc::now()),
            kind: "command".into(),
            command: Some(command.into()),
            agent: None,
            seam: None,
            detail: serde_json::json!({}),
        }
    }

    #[test]
    fn snapshot_round_trip() {
        let directory = tempdir().unwrap();
        let path = directory.path().join("state.json");
        let mut registry = Registry::default();
        registry.apply(event("plan"));
        save_snapshot(&path, &registry).unwrap();
        let loaded = load_snapshot(&path).unwrap();
        assert_eq!(loaded.projects.len(), 1);
        assert!(!path.with_extension("json.tmp").exists());
    }

    #[test]
    fn missing_snapshot_is_empty() {
        let directory = tempdir().unwrap();
        let loaded = load_snapshot(&directory.path().join("missing.json")).unwrap();
        assert!(loaded.projects.is_empty());
    }

    #[test]
    fn event_log_keeps_newest_complete_lines() {
        let directory = tempdir().unwrap();
        let path = directory.path().join("events.jsonl");
        for command in ["one", "two", "three", "four"] {
            append_event(&path, &event(command), 350).unwrap();
        }
        let content = fs::read_to_string(path).unwrap();
        for line in content.lines() {
            serde_json::from_str::<PublishEvent>(line).unwrap();
        }
        assert!(content.len() <= 350);
        assert!(content.contains("four"));
        assert!(!content.contains("one"));
    }
}
