use std::{
    fs::File,
    io::{Read, Take},
    path::{Component, Path, PathBuf},
};

use serde::Serialize;

use crate::model::Project;

pub const MAX_ARTIFACT_BYTES: u64 = 2 * 1024 * 1024;

#[derive(Debug, Serialize)]
pub struct ArtifactContent {
    pub path: String,
    pub content: String,
    pub bytes: usize,
    pub truncated: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ArtifactError {
    UnknownProjectOrSeam,
    NotAllowed,
    InvalidPath,
    NotFound,
    ReadFailed,
}

/// Read only paths already associated with this seam by trusted SEAMS
/// snapshots/events. Canonicalization additionally keeps symlinks inside the
/// registered checkout. No request-controlled path is ever passed to a shell.
pub fn read(
    project: &Project,
    seam_id: &str,
    requested: &str,
) -> Result<ArtifactContent, ArtifactError> {
    let seam = project
        .seams
        .iter()
        .find(|seam| seam.id == seam_id)
        .ok_or(ArtifactError::UnknownProjectOrSeam)?;
    if requested.trim().is_empty() || !safe_relative_path(Path::new(requested)) {
        return Err(ArtifactError::InvalidPath);
    }

    let mut allowed = Vec::new();
    allowed.extend(seam.plan.iter().map(String::as_str));
    allowed.extend(seam.report.iter().map(String::as_str));
    for event in project
        .recent_events
        .iter()
        .filter(|event| event.seam.as_deref() == Some(seam_id))
    {
        for key in ["artifact", "evidence"] {
            if let Some(path) = event.detail.get(key).and_then(serde_json::Value::as_str) {
                allowed.push(path);
            }
        }
    }
    if !allowed.contains(&requested) {
        return Err(ArtifactError::NotAllowed);
    }

    let root = std::fs::canonicalize(&project.project_root).map_err(map_io_error)?;
    let candidate = std::fs::canonicalize(root.join(requested)).map_err(map_io_error)?;
    if !candidate.starts_with(&root) || !candidate.is_file() {
        return Err(ArtifactError::InvalidPath);
    }
    read_bounded(candidate, requested)
}

fn safe_relative_path(path: &Path) -> bool {
    !path.is_absolute()
        && path
            .components()
            .all(|component| matches!(component, Component::Normal(_) | Component::CurDir))
}

fn read_bounded(path: PathBuf, display_path: &str) -> Result<ArtifactContent, ArtifactError> {
    let file = File::open(path).map_err(map_io_error)?;
    let mut reader: Take<File> = file.take(MAX_ARTIFACT_BYTES + 1);
    let mut bytes = Vec::new();
    reader
        .read_to_end(&mut bytes)
        .map_err(|_| ArtifactError::ReadFailed)?;
    let truncated = bytes.len() as u64 > MAX_ARTIFACT_BYTES;
    if truncated {
        bytes.truncate(MAX_ARTIFACT_BYTES as usize);
    }
    let content = String::from_utf8_lossy(&bytes).into_owned();
    Ok(ArtifactContent {
        path: display_path.to_owned(),
        bytes: bytes.len(),
        content,
        truncated,
    })
}

fn map_io_error(error: std::io::Error) -> ArtifactError {
    if error.kind() == std::io::ErrorKind::NotFound {
        ArtifactError::NotFound
    } else {
        ArtifactError::ReadFailed
    }
}

#[cfg(test)]
mod tests {
    use chrono::Utc;
    use serde_json::json;
    use tempfile::tempdir;

    use super::*;
    use crate::model::{PublishEvent, Registry};

    fn project(root: &Path, plan: &str) -> Project {
        let mut registry = Registry::default();
        registry.apply(PublishEvent {
            project_root: root.to_string_lossy().into_owned(),
            main_root: Some(root.to_string_lossy().into_owned()),
            project_name: Some("demo".into()),
            plan_title: None,
            seams_version: None,
            ts: Some(Utc::now()),
            kind: "state".into(),
            command: None,
            agent: None,
            seam: Some("s1".into()),
            detail: json!({
                "stage": "planning",
                "seams": [{
                    "id": "s1",
                    "title": "Safe artifact",
                    "stage": "planning",
                    "state": "in_flight",
                    "plan": plan,
                    "report": "(none)"
                }]
            }),
        });
        registry.projects.into_values().next().unwrap()
    }

    #[test]
    fn reads_an_allowed_seam_artifact() {
        let directory = tempdir().unwrap();
        std::fs::create_dir(directory.path().join("docs")).unwrap();
        std::fs::write(directory.path().join("docs/plan.md"), "# Safe plan\n").unwrap();
        let project = project(directory.path(), "docs/plan.md");
        let content = read(&project, "s1", "docs/plan.md").unwrap();
        assert_eq!(content.content, "# Safe plan\n");
        assert!(!content.truncated);
    }

    #[test]
    fn rejects_unlisted_and_traversal_paths() {
        let directory = tempdir().unwrap();
        std::fs::write(directory.path().join("plan.md"), "safe").unwrap();
        std::fs::write(directory.path().join("secret.md"), "secret").unwrap();
        let project = project(directory.path(), "plan.md");
        assert_eq!(
            read(&project, "s1", "secret.md").unwrap_err(),
            ArtifactError::NotAllowed
        );
        assert_eq!(
            read(&project, "s1", "../secret.md").unwrap_err(),
            ArtifactError::InvalidPath
        );
    }

    #[cfg(unix)]
    #[test]
    fn rejects_allowed_symlinks_that_escape_the_checkout() {
        use std::os::unix::fs::symlink;

        let checkout = tempdir().unwrap();
        let outside = tempdir().unwrap();
        std::fs::write(outside.path().join("outside.md"), "outside").unwrap();
        symlink(
            outside.path().join("outside.md"),
            checkout.path().join("plan.md"),
        )
        .unwrap();
        let project = project(checkout.path(), "plan.md");
        assert_eq!(
            read(&project, "s1", "plan.md").unwrap_err(),
            ArtifactError::InvalidPath
        );
    }
}
